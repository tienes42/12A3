import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'compose.dart';
import 'core.dart';
import 'design.dart';
import 'posts.dart';
import 'queries.dart';

Future<void> showExam(BuildContext context) async {
  final s = read(context);
  var day = s.exam ?? vnDay(DateTime.now());
  var tentative = s.provisional;
  final ok = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) => AlertDialog(
        title: const Text('Thi tốt nghiệp THPT'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              countdownLabel(daysTo(day, DateTime.now())),
              style: ts(26, w: 800, color: blue),
            ),
            gap(12),
            if (s.admin) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  final next = await pickDay(ctx, day);
                  if (ctx.mounted && next != null) refresh(() => day = next);
                },
                icon: const Icon(LucideIcons.calendar_days, size: 19),
                label: Text(dayLabel(day)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text('Lịch dự kiến', style: ts(14, w: 700)),
                value: tentative,
                onChanged: (v) => refresh(() => tentative = v),
              ),
              Text(
                'Thay đổi sẽ hiển thị ngay cho cả lớp. Chỉ tắt nhãn dự kiến khi đã có lịch chính thức.',
                style: ts(13, color: muted, h: 1.55),
              ),
            ] else ...[
              Text(
                '${tentative ? 'Dự kiến' : 'Ngày thi'} · ${dayLabel(day)}',
                style: ts(16, w: 700),
              ),
              gap(12),
              Text(
                tentative
                    ? 'Ngày thi có thể thay đổi. Quản trị lớp sẽ cập nhật khi có lịch chính thức.'
                    : 'Chúc bạn ôn tập thật tốt và tự tin bước vào kỳ thi!',
                style: ts(14, color: muted, h: 1.55),
              ),
            ],
            gap(12),
            Text(
              'Tính theo giờ Việt Nam (UTC+7).',
              style: ts(12, color: muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.admin ? 'Hủy' : 'Đóng'),
          ),
          if (s.admin)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Lưu'),
            ),
        ],
      ),
    ),
  );
  if (ok == true && context.mounted && s.admin) {
    await handle(
      context,
      () => s.settings.update({'exam': isoDay(day), 'provisional': tentative}),
      success: 'Đã cập nhật ngày thi cho cả lớp.',
    );
  }
}

class Notices extends StatelessWidget {
  const Notices({super.key});
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        titleSpacing: 0,
        title: const Text('Tin lớp'),
        actions: [
          if (s.admin)
            IconButton(
              tooltip: 'Tạo thông báo',
              onPressed: () => compose(context, 'notice'),
              icon: const Icon(LucideIcons.square_pen, color: blue),
            ),
          gap(8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LivePosts(
          kind: 'notice',
          builder: (context, data, more) => ListView(
            children: [
              if (s.pin.isNotEmpty)
                OnePost(
                  s.pin,
                  (p) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: EntryCard(p),
                  ),
                  missing: const SizedBox(),
                ),
              if (data.isEmpty)
                Empty(
                  icon: LucideIcons.megaphone,
                  title: 'Chưa có tin lớp',
                  body: 'Các thông báo từ quản trị lớp sẽ hiện ở đây.',
                  action: s.admin
                      ? FilledButton(
                          onPressed: () => compose(context, 'notice'),
                          child: const Text('Tạo thông báo'),
                        )
                      : null,
                ),
              for (final p in data)
                if (p.id != s.pin)
                  Padding(
                    key: ValueKey(p.id),
                    padding: const EdgeInsets.only(bottom: 9),
                    child: EntryCard(p),
                  ),
              More(more),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsState();
}

class _NotificationsState extends State<NotificationsPage> {
  int? openedAt;
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    openedAt ??= s.alertTime;
    if (s.newAlerts && ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) s.markAlerts();
      });
    }
    final items =
        <({String who, String desc, String post, DateTime? date, Doc? doc})>[
          for (final p in s.notices)
            (
              who: p.author,
              desc: 'đã đăng thông báo',
              post: p.id,
              date: p.at,
              doc: null,
            ),
          for (final d in s.alerts)
            (
              who: d.get('by') as String,
              desc: d.get('target') == 'heart'
                  ? 'đã bày tỏ cảm xúc về bài viết của bạn'
                  : 'đã bình luận về bài viết của bạn',
              post: d.get('post') as String,
              date: dateOf(d.get('at')),
              doc: d,
            ),
        ]..sort(
          (a, b) => (b.date?.millisecondsSinceEpoch ?? 0).compareTo(
            a.date?.millisecondsSinceEpoch ?? 0,
          ),
        );
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: const Text('Thông báo'),
        actions: [
          IconButton(
            tooltip: 'Xem tất cả tin lớp',
            onPressed: () => push(context, const Notices()),
            icon: const Icon(LucideIcons.megaphone),
          ),
          gap(7),
        ],
      ),
      body: SafeArea(
        top: false,
        child: items.isEmpty
            ? const Empty(
                icon: LucideIcons.bell,
                title: 'Chưa có thông báo',
                body: 'Khi có tin lớp, bình luận hoặc cảm xúc mới, bạn sẽ thấy ở đây.',
              )
            : ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final a = items[i], m = s.person(a.who), doc = a.doc;
                  final fresh =
                      a.who != s.uid &&
                      (a.date?.millisecondsSinceEpoch ?? 0) > openedAt!;
                  return Material(
                    color: fresh ? pale : Colors.white,
                    child: ListTile(
                      contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                      onTap: () => push(context, PostDetail(a.post)),
                      leading: doc == null
                          ? const CircleAvatar(
                              radius: 23,
                              backgroundColor: blue,
                              child: Icon(
                                LucideIcons.megaphone,
                                color: Colors.white,
                                size: 21,
                              ),
                            )
                          : Face(m, size: 46),
                      title: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: m.name, style: ts(14, w: 700)),
                            TextSpan(text: ' ${a.desc}.', style: ts(14)),
                          ],
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          age(a.date),
                          style: ts(12, w: 600, color: fresh ? blue : muted),
                        ),
                      ),
                      trailing: doc == null
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: Icon(LucideIcons.chevron_right, size: 19),
                            )
                          : IconButton(
                              tooltip: 'Xóa thông báo',
                              icon: const Icon(
                                LucideIcons.x,
                                size: 18,
                                color: muted,
                              ),
                              onPressed: () =>
                                  handle(context, doc.reference.delete),
                            ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class Reports extends StatefulWidget {
  const Reports({super.key});
  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  late final reports = db
      .collection('reports')
      .orderBy('at', descending: true)
      .snapshots();
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    if (!s.admin) {
      return const Scaffold(
        body: Center(child: Text('Chỉ dành cho quản trị lớp.')),
      );
    }
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Báo cáo của lớp')),
      backgroundColor: paper,
      body: SafeArea(
        top: false,
        child: StreamBuilder<Result>(
          stream: reports,
          builder: (ctx, snap) {
            if (snap.hasError) {
              return Empty(
                icon: LucideIcons.cloud_off,
                title: explain(snap.error!),
              );
            }
            if (!snap.hasData) return const Busy();
            final docs = snap.requireData.docs;
            if (docs.isEmpty) {
              return const Empty(
                icon: LucideIcons.shield_check,
                title: 'Không có báo cáo chờ xử lý',
              );
            }
            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (ctx, i) {
                final doc = docs[i], d = doc.data(), m = s.person(d['by']);
                return Container(
                  margin: const EdgeInsets.only(top: 9),
                  padding: const EdgeInsets.all(16),
                  color: Colors.white,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Face(m, size: 37),
                          gap(9),
                          Expanded(child: Text(m.name, style: ts(14, w: 700))),
                          Text(
                            age(dateOf(d['at'])),
                            style: ts(12, color: muted),
                          ),
                        ],
                      ),
                      gap(14),
                      Text(d['text'], style: ts(15)),
                      gap(11),
                      Wrap(
                        spacing: 9,
                        children: [
                          FilledButton(
                            onPressed: () =>
                                push(context, PostDetail(d['post'])),
                            child: const Text('Xem bài viết'),
                          ),
                          TextButton(
                            onPressed: () async {
                              if (await confirm(
                                    ctx,
                                    'Đã xử lý xong?',
                                    'Gỡ báo cáo khỏi danh sách chờ. Bài viết vẫn giữ nguyên.',
                                    button: 'Xong',
                                    negative: false,
                                  ) &&
                                  ctx.mounted) {
                                await handle(ctx, doc.reference.delete);
                              }
                            },
                            child: const Text('Đã xử lý'),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
