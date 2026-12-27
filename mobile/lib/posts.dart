import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'queries.dart';
import 'clips.dart';
import 'profile.dart';
import 'reactions.dart';
import 'stickers.dart';

Future<void> pickReaction(BuildContext context, Post post) async {
  final result = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 22),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final r in reactions.entries)
              Expanded(
                child: InkWell(
                  borderRadius: radius(),
                  onTap: () => Navigator.pop(ctx, r.key),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ReactionIcon(r.key, size: 36),
                        gap(6),
                        Text(
                          r.value,
                          style: ts(11, w: 600),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
  if (context.mounted && result != null) {
    await handle(context, () => read(context).react(post, result));
  }
}

void showHearts(BuildContext context, Post p) {
  final s = read(context);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * .68,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Section('Cảm xúc'),
            for (final r in p.hearts.entries)
              ListTile(
                leading: Face(s.person(r.key)),
                title: Text(s.person(r.key).name, style: ts(14, w: 700)),
                trailing: ReactionIcon(r.value, size: 25),
                onTap: () {
                  Navigator.pop(ctx);
                  push(context, Profile(id: r.key));
                },
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> postOptions(
  BuildContext context,
  Post p, {
  VoidCallback? removed,
}) async {
  final s = read(context);
  final mine = p.author == s.uid;
  final isPinned = s.pin == p.id;
  await choices(context, p.label, [
    (
      LucideIcons.bookmark,
      s.saved.contains(p.id) ? 'Bỏ lưu' : 'Lưu bài viết',
      () => handle(context, () => s.save(p.id)),
    ),
    if (mine)
      (
        LucideIcons.pencil,
        'Sửa nội dung',
        () async {
          final v = await editText(
            context,
            title: 'Sửa nội dung',
            value: p.text,
            max: 3000,
            optional: p.files > 0 && p.kind != 'notice',
          );
          if (context.mounted && v != null) {
            await handle(context, () => p.ref.update({'text': v}));
          }
        },
      ),
    if (s.admin && p.kind == 'notice')
      (
        isPinned ? LucideIcons.pin_off : LucideIcons.pin,
        isPinned ? 'Bỏ ghim' : 'Ghim đầu bảng tin',
        () => handle(
          context,
          () => s.settings.update({'pin': isPinned ? '' : p.id}),
        ),
      ),
    if (!mine)
      (
        LucideIcons.flag,
        'Báo cáo với quản trị lớp',
        () async {
          final v = await editText(
            context,
            title: 'Báo cáo bài viết',
            hint: 'Điều gì khiến bạn lo ngại?',
            action: 'Gửi',
          );
          if (context.mounted && v != null) {
            await handle(context, () async {
              await db.collection('reports').add({
                'by': s.uid,
                'at': nowStamp,
                'text': v,
                'post': p.id,
              });
            }, success: 'Đã gửi báo cáo cho quản trị lớp.');
          }
        },
      ),
    if (mine || s.admin)
      (
        LucideIcons.trash,
        'Xóa bài viết',
        () async {
          if (await confirm(
                context,
                'Xóa bài viết?',
                'Bài viết, bình luận và tệp đính kèm sẽ bị xóa cho cả lớp.',
              ) &&
              context.mounted) {
            final ok = await handle(
              context,
              () => s.remove(p),
              success: 'Đã gỡ bài viết.',
            );
            if (ok) removed?.call();
          }
        },
      ),
  ]);
}

class PostImage extends StatefulWidget {
  final Post post;
  final int index;
  final BoxFit fit;
  final bool preview;
  const PostImage(
    this.post, {
    super.key,
    this.index = 0,
    this.fit = BoxFit.cover,
    this.preview = false,
  });
  @override
  State<PostImage> createState() => _PostImageState();
}

class _PostImageState extends State<PostImage> {
  Future<Uint8List>? data;
  @override
  void didUpdateWidget(PostImage old) {
    super.didUpdateWidget(old);
    if (widget.post.id != old.post.id || widget.index != old.index) data = null;
  }

  @override
  Widget build(BuildContext context) {
    final thumb = widget.index == 0 ? widget.post.thumb : null;
    if (widget.preview && thumb != null) {
      return PhotoView(thumb, fit: widget.fit);
    }
    data ??= read(context).readPart(widget.post, widget.index);
    return FutureBuilder<Uint8List>(
      future: data,
      builder: (_, s) {
        if (s.hasError) {
          return Center(
            child: RoundButton(
              LucideIcons.refresh_cw,
              'Tải lại ảnh',
              () => setState(() => data = null),
            ),
          );
        }
        final bytes = s.data ?? thumb;
        return bytes == null ? const Busy() : PhotoView(bytes, fit: widget.fit);
      },
    );
  }
}

class PhotoGallery extends StatefulWidget {
  const PhotoGallery({
    super.key,
    required this.items,
    this.index = 0,
    this.title = 'Ảnh lớp mình',
  });
  final List<Widget> items;
  final int index;
  final String title;
  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  late int idx = widget.index;
  late final controller = PageController(initialPage: idx);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      titleSpacing: 0,
      title: Text(widget.title, style: ts(16, w: 700, color: Colors.white)),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 15),
          child: Text(
            '${idx + 1} / ${widget.items.length}',
            style: ts(13, color: Colors.white70),
          ),
        ),
      ],
    ),
    body: SafeArea(
      child: PageView.builder(
        controller: controller,
        itemCount: widget.items.length,
        onPageChanged: (v) => setState(() => idx = v),
        itemBuilder: (_, i) =>
            InteractiveViewer(minScale: 1, maxScale: 5, child: widget.items[i]),
      ),
    ),
  );
}

void gallery(BuildContext ctx, Post p, [int i = 0]) => push(
  ctx,
  PhotoGallery(
    items: [
      for (int j = 0; j < p.files; j++)
        PostImage(p, index: j, fit: BoxFit.contain),
    ],
    index: i,
    title: read(ctx).person(p.author).name,
  ),
);

class PhotoStrip extends StatefulWidget {
  const PhotoStrip(this.post, {super.key});
  final Post post;
  @override
  State<PhotoStrip> createState() => _PhotoStripState();
}

class _PhotoStripState extends State<PhotoStrip> {
  int current = 0;
  @override
  Widget build(BuildContext context) {
    final p = widget.post;
    return AspectRatio(
      aspectRatio: p.kind == 'moment' ? 1 : 1.18,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: paper,
            child: PageView.builder(
              key: PageStorageKey(p.id),
              itemCount: p.files,
              onPageChanged: (v) => setState(() => current = v),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => gallery(context, p, i),
                child: PostImage(p, index: i),
              ),
            ),
          ),
          if (p.files > 1)
            Positioned(
              top: 12,
              right: 14,
              child: Tag(
                '${current + 1}/${p.files}',
                bg: Colors.black54,
                color: Colors.white,
              ),
            ),
        ],
      ),
    );
  }
}

class EntryCard extends StatefulWidget {
  const EntryCard(
    this.post, {
    super.key,
    this.detail = false,
    this.openComment,
  });
  final Post post;
  final bool detail;
  final VoidCallback? openComment;
  @override
  State<EntryCard> createState() => _EntryCardState();
}

class _EntryCardState extends State<EntryCard> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final p = widget.post,
        s = of(context),
        author = s.person(p.author),
        chosen = p.hearts[s.uid];
    final day = parseDay(p.when);
    void profile() => push(context, Profile(id: p.author));
    void open() => push(context, PostDetail(p.id));
    final showFull =
        expanded ||
        widget.detail ||
        p.text.runes.length < 215 && '\n'.allMatches(p.text).length < 4;
    return Material(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 7, 11),
            child: Row(
              children: [
                Face(author, onTap: profile),
                gap(11),
                Expanded(
                  child: GestureDetector(
                    onTap: profile,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                author.name,
                                style: ts(14.5, w: 700),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (author.admin) ...[
                              gap(5),
                              const Icon(
                                LucideIcons.badge_check,
                                size: 16,
                                color: blue,
                              ),
                            ],
                          ],
                        ),
                        gap(3),
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.users_round,
                              size: 13,
                              color: muted,
                            ),
                            gap(4),
                            Flexible(
                              child: Text(
                                '12A3  ·  ${age(p.at)}${p.kind == 'post' ? '' : '  ·  ${p.label}'}',
                                style: ts(11.5, color: muted, w: 500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Tùy chọn bài viết',
                  onPressed: () => postOptions(context, p),
                  icon: const Icon(
                    LucideIcons.ellipsis,
                    size: 23,
                    color: muted,
                  ),
                ),
              ],
            ),
          ),
          if (day != null || p.kind == 'notice')
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 9),
              child: Align(
                alignment: Alignment.centerLeft,
                child: day != null
                    ? Tag(
                        'Ngày ${dayLabel(day)}',
                        icon: LucideIcons.calendar_heart,
                        bg: const Color(0xfffff1d7),
                        color: const Color(0xff86510c),
                      )
                    : Tag(
                        s.pin == p.id ? 'Thông báo đã ghim' : 'Thông báo lớp',
                        icon: LucideIcons.megaphone,
                      ),
              ),
            ),
          if (p.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.detail ? null : open,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.text,
                      style: ts(
                        p.files == 0 && p.text.length < 90 ? 18 : 15,
                        h: 1.52,
                      ),
                      maxLines: showFull ? null : 4,
                      overflow: showFull
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                    if (!showFull)
                      InkWell(
                        onTap: () => setState(() => expanded = true),
                        child: Text(
                          'Xem thêm',
                          style: ts(14, w: 700, color: blue),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (p.hasPhotos) PhotoStrip(p, key: ValueKey(p.id)),
          if (p.clip)
            GestureDetector(
              onTap: () => push(context, Clips(initial: p.id)),
              child: AspectRatio(
                aspectRatio: 1.23,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: ink),
                    if (p.thumb != null) PhotoView(p.thumb!),
                    const ColoredBox(color: Colors.black26),
                    const Center(
                      child: Icon(
                        Icons.play_circle_fill_rounded,
                        size: 68,
                        color: Colors.white,
                      ),
                    ),
                    const Positioned(
                      bottom: 13,
                      left: 15,
                      child: Tag(
                        'Xem clip',
                        icon: LucideIcons.clapperboard,
                        bg: Colors.black54,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 2, 5, 3),
            child: Row(
              children: [
                GestureDetector(
                  onLongPress: () => pickReaction(context, p),
                  child: IconButton(
                    tooltip: chosen == null ? 'Thả tim' : 'Bỏ cảm xúc',
                    onPressed: () =>
                        handle(context, () => s.react(p, chosen ?? 'heart')),
                    icon: chosen == null
                        ? const Icon(LucideIcons.heart, size: 23)
                        : ReactionIcon(chosen, size: 24),
                  ),
                ),
                if (p.hearts.isNotEmpty)
                  InkWell(
                    onTap: () => showHearts(context, p),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 9, 10, 9),
                      child: Text(
                        p.hearts.length.toString(),
                        style: ts(14, w: 700),
                      ),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: ink,
                    iconColor: ink,
                    minimumSize: const Size(0, 45),
                  ),
                  onPressed:
                      widget.openComment ??
                      () => push(context, PostDetail(p.id, focus: true)),
                  icon: const Icon(LucideIcons.message_circle, size: 21),
                  label: Text('Bình luận', style: ts(13.5, w: 600)),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Cảm xúc',
                  onPressed: () => pickReaction(context, p),
                  icon: const Icon(
                    LucideIcons.face_slightly_smiling_plus,
                    size: 20,
                    color: muted,
                  ),
                ),
                IconButton(
                  tooltip: s.saved.contains(p.id) ? 'Bỏ lưu' : 'Lưu bài',
                  onPressed: () => handle(context, () => s.save(p.id)),
                  icon: s.saved.contains(p.id)
                      ? const Icon(
                          Icons.bookmark_rounded,
                          color: blue,
                          size: 26,
                        )
                      : const Icon(LucideIcons.bookmark, size: 21),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PostDetail extends StatefulWidget {
  const PostDetail(
    this.id, {
    super.key,
    this.focus = false,
    this.commentsOnly = false,
  });
  final String id;
  final bool focus, commentsOnly;
  @override
  State<PostDetail> createState() => _PostDetailState();
}

class _PostDetailState extends State<PostDetail> {
  final input = TextEditingController();
  final focus = FocusNode();
  final scroll = ScrollController();
  bool sending = false;
  int limit = 40;
  late final collection = db
      .collection('posts')
      .doc(widget.id)
      .collection('comments');
  late Stream<Result> comments = query();
  Stream<Result> query() =>
      collection.orderBy('at', descending: true).limit(limit).snapshots();
  @override
  void dispose() {
    input.dispose();
    focus.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> send(Post p, {String sticker = ''}) async {
    if ((input.text.trim().isEmpty && sticker.isEmpty) || sending) return;
    setState(() => sending = true);
    final ok = await handle(
      context,
      () => read(context).comment(p, input.text, sticker: sticker),
    );
    if (!mounted) return;
    if (ok) {
      input.clear();
      focus.unfocus();
      if (scroll.hasClients) {
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 230),
          curve: Curves.easeOut,
        );
      }
    }
    setState(() => sending = false);
  }

  Future<void> pickSticker(Post p) async {
    if (sending) return;
    focus.unfocus();
    final code = await showStickerPicker(context);
    if (code != null && mounted) {
      await send(p, sticker: code);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(widget.commentsOnly ? 'Bình luận' : 'Bài viết'),
      ),
      body: SafeArea(
        top: false,
        child: OnePost(
          widget.id,
          (p) => Column(
            children: [
              Expanded(
                child: StreamBuilder<Result>(
                  stream: comments,
                  builder: (ctx, s) {
                    if (s.hasError) {
                      return Empty(
                        icon: LucideIcons.wifi_off,
                        title: explain(s.error!),
                      );
                    }
                    final docs = s.data?.docs ?? [];
                    return CustomScrollView(
                      controller: scroll,
                      slivers: [
                        if (!widget.commentsOnly)
                          SliverToBoxAdapter(
                            child: Column(
                              children: [
                                EntryCard(
                                  p,
                                  detail: true,
                                  openComment: focus.requestFocus,
                                ),
                                const Divider(),
                              ],
                            ),
                          ),
                        SliverToBoxAdapter(
                          child: Section(
                            'Bình luận',
                            trailing: Text(
                              'Mới nhất',
                              style: ts(12, color: muted),
                            ),
                          ),
                        ),
                        if (!s.hasData)
                          const SliverToBoxAdapter(child: Busy())
                        else if (docs.isEmpty)
                          const SliverToBoxAdapter(
                            child: Empty(
                              icon: LucideIcons.message_circle,
                              title: 'Mở đầu cuộc trò chuyện',
                              body: 'Chưa có bình luận nào.',
                            ),
                          ),
                        SliverList.builder(
                          itemCount: docs.length,
                          itemBuilder: (_, i) {
                            final doc = docs[i],
                                data = doc.data(),
                                person = store.person(data['author']);
                            return Padding(
                              padding: const EdgeInsets.fromLTRB(16, 4, 13, 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Face(
                                    person,
                                    size: 34,
                                    onTap: () =>
                                        push(context, Profile(id: person.id)),
                                  ),
                                  gap(10),
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: paper,
                                        borderRadius: radius(15),
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        13,
                                        10,
                                        10,
                                        10,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  person.name,
                                                  style: ts(13, w: 700),
                                                ),
                                              ),
                                              Text(
                                                age(dateOf(data['at'])),
                                                style: ts(11, color: muted),
                                              ),
                                            ],
                                          ),
                                          gap(4),
                                          if (((data['text'] as String?) ?? '')
                                              .isNotEmpty)
                                            Text(
                                              data['text'] as String,
                                              style: ts(14, h: 1.45),
                                            ),
                                          if (((data['sticker'] as String?) ??
                                                  '')
                                              .isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 6,
                                              ),
                                              child: StickerView(
                                                data['sticker'] as String,
                                                size: 118,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (store.admin ||
                                      store.uid == person.id ||
                                      store.uid == p.author)
                                    IconButton(
                                      tooltip: 'Xóa bình luận',
                                      icon: const Icon(
                                        LucideIcons.trash,
                                        color: muted,
                                        size: 16,
                                      ),
                                      onPressed: () async {
                                        if (await confirm(
                                              context,
                                              'Xóa bình luận?',
                                              'Nội dung này sẽ bị gỡ cho cả lớp.',
                                            ) &&
                                            ctx.mounted) {
                                          await handle(
                                            ctx,
                                            doc.reference.delete,
                                          );
                                        }
                                      },
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                        if (docs.length == limit)
                          SliverToBoxAdapter(
                            child: More(
                              () => setState(() {
                                limit += 40;
                                comments = query();
                              }),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 9, 10),
                child: Row(
                  children: [
                    Face(store.me, size: 32),
                    IconButton(
                      tooltip: 'Chọn nhãn dán',
                      onPressed: sending ? null : () => pickSticker(p),
                      icon: const Icon(
                        LucideIcons.sticker,
                        color: blue,
                        size: 22,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: input,
                        focusNode: focus,
                        autofocus: widget.focus,
                        minLines: 1,
                        maxLines: 4,
                        enabled: !sending,
                        maxLength: 800,
                        style: ts(14),
                        decoration: const InputDecoration(
                          hintText: 'Viết bình luận…',
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Gửi bình luận',
                      onPressed: sending ? null : () => send(p),
                      icon: sending
                          ? const Busy()
                          : const Icon(
                              LucideIcons.send_horizontal,
                              color: blue,
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
