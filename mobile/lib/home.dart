import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'camera_page.dart';
import 'chat.dart';
import 'clips.dart';
import 'compose.dart';
import 'core.dart';
import 'design.dart';
import 'library.dart';
import 'notices.dart';
import 'posts.dart';
import 'profile.dart';
import 'queries.dart';

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final scroll = ScrollController();
  static const initialTab = 2;
  int tab = initialTab;
  final opened = <int>{initialTab};
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void select(int i) {
    if (i != initialTab && !read(context).ready) {
      toast(context, 'Đang tải danh sách lớp. Chờ một chút nhé.');
      return;
    }
    FocusScope.of(context).unfocus();
    if (i == tab && i == 0 && scroll.hasClients) {
      scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOut,
      );
      return;
    }
    setState(() {
      opened.add(i);
      tab = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = of(context);
    final dark = tab == 1 || tab == 2;
    final onTop = ModalRoute.isCurrentOf(context) ?? true;
    Widget item(int i, String label, IconData icon, {bool unread = false}) {
      final active = tab == i;
      final tint = active
          ? (dark ? yellow : blue)
          : dark
          ? Colors.white70
          : muted;
      return Expanded(
        child: Semantics(
          button: true,
          selected: active,
          label: label,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => select(i),
            radius: 29,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Badge(
                  isLabelVisible: unread,
                  smallSize: 9,
                  backgroundColor: const Color(0xfffe3953),
                  child: Icon(icon, size: 23.5, color: tint),
                ),
                gap(5),
                Text(
                  label,
                  style: ts(11.2, w: active ? 800 : 500, color: tint),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: tab == initialTab,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && tab != initialTab) select(initialTab);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: AnnotatedRegion<SystemUiOverlayStyle>(
          value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
          child: IndexedStack(
            index: tab,
            children: [
              if (opened.contains(0))
                Feed(scroll: scroll, openCamera: () => select(2))
              else
                const SizedBox(),
              if (opened.contains(1))
                Clips(active: tab == 1 && onTop)
              else
                const SizedBox(),
              CameraPage(active: tab == 2 && onTop),
              if (opened.contains(3)) const Chats() else const SizedBox(),
              if (opened.contains(4))
                Profile(id: store.uid, root: true)
              else
                const SizedBox(),
            ],
          ),
        ),
        bottomNavigationBar: AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle(
            systemNavigationBarColor: dark
                ? const Color(0xff070c18)
                : Colors.white,
            systemNavigationBarIconBrightness: dark
                ? Brightness.light
                : Brightness.dark,
          ),
          child: Material(
            color: dark ? const Color(0xff070c18) : Colors.white,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Divider(color: dark ? Colors.white12 : hair),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 9, 2, 8),
                    child: Row(
                      children: [
                        item(0, 'Bảng tin', LucideIcons.house),
                        item(1, 'Clip', LucideIcons.clapperboard),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: IconButton(
                            tooltip: 'Máy ảnh',
                            onPressed: () => select(2),
                            onLongPress: () => createMenu(context),
                            style: IconButton.styleFrom(
                              backgroundColor: tab == 2 ? yellow : blue,
                              foregroundColor: tab == 2 ? ink : Colors.white,
                              fixedSize: const Size(53, 45),
                              shape: shape(16),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(LucideIcons.camera, size: 26),
                          ),
                        ),
                        item(
                          3,
                          'Tin nhắn',
                          LucideIcons.messages_square,
                          unread: store.unreadCount > 0,
                        ),
                        item(4, 'Cá nhân', LucideIcons.user_round),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Feed extends StatelessWidget {
  const Feed({super.key, required this.scroll, required this.openCamera});
  final VoidCallback openCamera;
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) {
    final s = of(context);
    return Scaffold(
      backgroundColor: paper,
      body: SafeArea(
        bottom: false,
        child: LivePosts(
          builder: (context, all, more) {
            final posts = all
                .where((p) => p.kind != 'moment' && p.id != s.pin)
                .toList();
            return CustomScrollView(
              controller: scroll,
              slivers: [
                SliverAppBar(
                  floating: true,
                  snap: true,
                  toolbarHeight: 62,
                  title: Row(
                    children: [
                      const WordMark(),
                      gap(12),
                      Container(height: 24, width: 1, color: hair),
                      gap(12),
                      Text('12A3', style: ts(17, w: 800)),
                    ],
                  ),
                  actions: [
                    RoundButton(
                      LucideIcons.plus,
                      'Tạo mới',
                      () => createMenu(context),
                    ),
                    gap(9),
                    RoundButton(
                      LucideIcons.users_round,
                      'Thành viên lớp',
                      () => push(context, const DirectoryPage()),
                    ),
                    gap(9),
                    RoundButton(
                      LucideIcons.bell,
                      'Thông báo',
                      () => push(context, const NotificationsPage()),
                      dot: s.newAlerts,
                    ),
                    gap(16),
                  ],
                ),
                SliverToBoxAdapter(
                  child: Material(
                    color: Colors.white,
                    child: Column(
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 7, 16, 10),
                          child: ExamBanner(),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(13, 0, 13, 8),
                          child: Row(
                            children: [
                              _shortcut(
                                context,
                                'Ảnh chung',
                                LucideIcons.images,
                                blue,
                                () => push(context, const Album()),
                              ),
                              _shortcut(
                                context,
                                'Kỷ niệm',
                                LucideIcons.book_heart,
                                const Color(0xffc54a73),
                                () => push(context, const Memories()),
                              ),
                              _shortcut(
                                context,
                                'Tin lớp',
                                LucideIcons.megaphone,
                                const Color(0xffaf6307),
                                () => push(context, const Notices()),
                              ),
                            ],
                          ),
                        ),
                        const Divider(),
                        Moments(openCamera: openCamera),
                        if (s.pin.isNotEmpty)
                          OnePost(
                            s.pin,
                            (p) => ListTile(
                              contentPadding: const EdgeInsets.fromLTRB(
                                17,
                                3,
                                13,
                                4,
                              ),
                              tileColor: const Color(0xfffff8e6),
                              leading: const Icon(
                                LucideIcons.pin,
                                color: Color(0xffb7650b),
                                size: 21,
                              ),
                              title: Text(
                                'Đã ghim',
                                style: ts(
                                  12,
                                  w: 800,
                                  color: const Color(0xff90500d),
                                ),
                              ),
                              subtitle: Text(
                                p.text,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: ts(14, w: 600),
                              ),
                              trailing: const Icon(
                                LucideIcons.chevron_right,
                                size: 18,
                              ),
                              onTap: () => push(context, PostDetail(p.id)),
                            ),
                            missing: const SizedBox(),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Material(
                      color: Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                        child: Row(
                          children: [
                            Face(
                              s.me,
                              size: 40,
                              onTap: () => push(context, Profile(id: s.uid)),
                            ),
                            gap(10),
                            Expanded(
                              child: InkWell(
                                onTap: () => compose(context),
                                borderRadius: radius(23),
                                child: Ink(
                                  decoration: BoxDecoration(
                                    color: paper,
                                    borderRadius: radius(23),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 15,
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    '${s.me.short} đang nghĩ gì?',
                                    style: ts(13.5, color: muted, w: 500),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ),
                            gap(6),
                            IconButton(
                              onPressed: () =>
                                  compose(context, 'post', ImageSource.gallery),
                              tooltip: 'Đăng ảnh',
                              icon: const Icon(
                                LucideIcons.image_plus,
                                color: blue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (posts.isEmpty && more == null)
                  SliverToBoxAdapter(
                    child: Empty(
                      icon: LucideIcons.message_circle_heart,
                      title: 'Mở hàng bảng tin 12A3',
                      body: 'Kể chuyện hôm nay hoặc chia sẻ một tấm ảnh đầu tiên với cả lớp.',
                      action: FilledButton(
                        onPressed: () => compose(context),
                        child: const Text('Viết bài đầu tiên'),
                      ),
                    ),
                  ),
                SliverList.builder(
                  itemCount: posts.length,
                  itemBuilder: (_, i) => Padding(
                    key: ValueKey(posts[i].id),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: EntryCard(posts[i]),
                  ),
                ),
                SliverToBoxAdapter(child: More(more)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _shortcut(
    BuildContext context,
    String name,
    IconData icon,
    Color tint,
    VoidCallback tap,
  ) => Expanded(
    child: InkWell(
      onTap: tap,
      borderRadius: radius(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: tint, size: 18.5),
            gap(6),
            Flexible(
              child: Text(
                name,
                style: ts(12.5, w: 700),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ExamBanner extends StatefulWidget {
  const ExamBanner({super.key});
  @override
  State<ExamBanner> createState() => _ExamBannerState();
}

class _ExamBannerState extends State<ExamBanner> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context), exam = s.exam;
    final left = exam == null ? null : daysTo(exam, DateTime.now());
    return ClipRRect(
      borderRadius: radius(21),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'assets/campus.webp',
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.1),
            ),
          ),
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xff1247c9),
                    Color(0xf21250d2),
                    Color(0x001754d7),
                  ],
                  stops: [0, .36, .70],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(17, 14, 9, 15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      LucideIcons.graduation_cap,
                      size: 17,
                      color: Colors.white,
                    ),
                    gap(6),
                    Flexible(
                      child: Text(
                        'Thi tốt nghiệp THPT',
                        style: ts(12, w: 700, color: Colors.white),
                      ),
                    ),
                  ],
                ),
                gap(4),
                if (left != null && left > 0)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          '$left',
                          style: ts(
                            38,
                            w: 800,
                            color: yellow,
                            spacing: -1.8,
                            h: 1.16,
                          ),
                        ),
                      ),
                      gap(7),
                      Text(
                        'ngày nữa',
                        style: ts(17, w: 700, color: Colors.white),
                      ),
                    ],
                  )
                else
                  Text(
                    left == null ? 'Chờ lịch thi' : countdownLabel(left),
                    style: ts(21, w: 800, color: yellow),
                  ),
                if (exam != null) ...[
                  gap(5),
                  Text(
                    '${s.provisional ? 'Dự kiến · ' : ''}${dayLabel(exam)}',
                    style: ts(12, color: Colors.white, w: 600),
                  ),
                ],
              ],
            ),
          ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => showExam(context),
                child: const SemanticsExam(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SemanticsExam extends StatelessWidget {
  const SemanticsExam({super.key});
  @override
  Widget build(BuildContext context) =>
      Semantics(button: true, label: 'Xem lịch thi');
}
