import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'compose.dart';
import 'core.dart';
import 'design.dart';
import 'posts.dart';
import 'queries.dart';

class Moments extends StatefulWidget {
  const Moments({super.key, required this.openCamera});
  final VoidCallback openCamera;
  @override
  State<Moments> createState() => _MomentsState();
}

class _MomentsState extends State<Moments> {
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
    final s = of(context);
    void make() => widget.openCamera();
    return LivePosts(
      kind: 'moment',
      count: 16,
      builder: (context, data, more) {
        final now = DateTime.now();
        final items = data.where((p) => inLastDay(p.at, now)).toList();
        if (items.isEmpty) {
          return InkWell(
            onTap: make,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 47,
                    height: 47,
                    decoration: BoxDecoration(
                      color: const Color(0xffffefbf),
                      borderRadius: radius(15),
                    ),
                    child: const Icon(
                      LucideIcons.camera,
                      color: Color(0xff83530b),
                    ),
                  ),
                  gap(13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Khoảnh khắc hôm nay', style: ts(14.5, w: 800)),
                        gap(3),
                        Text(
                          'Hiện 24 giờ và lưu vào Ảnh chung',
                          style: ts(12.5, color: muted),
                        ),
                      ],
                    ),
                  ),
                  gap(5),
                  const Icon(LucideIcons.circle_plus, color: blue, size: 24),
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            const Section(
              'Khoảnh khắc',
              trailing: Tag('24 giờ', icon: LucideIcons.clock),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 6, 14),
              child: Row(
                children: [
                  _tile(
                    'Thêm ảnh',
                    make,
                    Container(
                      color: pale,
                      child: const Center(
                        child: Icon(LucideIcons.camera, color: blue, size: 25),
                      ),
                    ),
                    null,
                  ),
                  for (int i = 0; i < items.length; i++)
                    _tile(
                      s.person(items[i].author).short,
                      () => push(context, MomentPlayer(items: items, start: i)),
                      PostImage(items[i], preview: true),
                      s.person(items[i].author),
                    ),
                  if (more != null && data.length == items.length) More(more),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tile(String label, VoidCallback tap, Widget image, Member? author) =>
      Padding(
        padding: const EdgeInsets.only(right: 10),
        child: GestureDetector(
          onTap: tap,
          child: SizedBox(
            width: 79,
            child: Column(
              children: [
                Container(
                  width: 78,
                  height: 80,
                  padding: const EdgeInsets.all(2.4),
                  decoration: BoxDecoration(
                    borderRadius: radius(22),
                    border: Border.all(
                      color: author == null ? hair : blue,
                      width: 1.8,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: radius(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        image,
                        if (author != null)
                          Positioned(
                            bottom: 3,
                            left: 3,
                            child: Container(
                              padding: const EdgeInsets.all(1.4),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: Face(author, size: 19),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                gap(5),
                Text(
                  label,
                  style: ts(12, w: 600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
}

class MomentPlayer extends StatefulWidget {
  const MomentPlayer({super.key, required this.items, required this.start});
  final List<Post> items;
  final int start;
  @override
  State<MomentPlayer> createState() => _MomentPlayerState();
}

class _MomentPlayerState extends State<MomentPlayer>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late int index = widget.start;
  late final progress =
      AnimationController(vsync: this, duration: const Duration(seconds: 7))
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) step(1);
        });
  bool held = false, background = false;
  String? loaded;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    background = state != AppLifecycleState.resumed;
    sync();
  }

  void sync() {
    if (!held &&
        !background &&
        loaded == widget.items[index].id &&
        ModalRoute.of(context)?.isCurrent == true) {
      progress.forward();
    } else {
      progress.stop();
    }
  }

  void step(int by) {
    if (!mounted) return;
    if (index + by >= widget.items.length) {
      Navigator.pop(context);
      return;
    }
    progress.reset();
    setState(() {
      index = (index + by).clamp(0, widget.items.length - 1);
      loaded = null;
      held = false;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context), id = widget.items[index].id;
    final visible = ModalRoute.isCurrentOf(context) ?? true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) sync();
    });
    return Scaffold(
      backgroundColor: Colors.black,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: SafeArea(
          child: OnePost(
            id,
            key: ValueKey(id),
            (p) {
              final m = s.person(p.author);
              void open() {
                progress.stop();
                push(context, PostDetail(id));
              }

              if (loaded != id && visible) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && widget.items[index].id == id) {
                    loaded = id;
                    sync();
                  }
                });
              }
              return Stack(
                fit: StackFit.expand,
                children: [
                  GestureDetector(
                    onTapUp: (touch) => step(
                      touch.localPosition.dx < context.size!.width * .3
                          ? -1
                          : 1,
                    ),
                    onLongPressStart: (_) {
                      held = true;
                      sync();
                    },
                    onLongPressEnd: (_) {
                      held = false;
                      sync();
                    },
                    onLongPressCancel: () {
                      held = false;
                      sync();
                    },
                    behavior: HitTestBehavior.opaque,
                    child: PostImage(p, fit: BoxFit.contain),
                  ),
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black54,
                            Colors.transparent,
                            Colors.transparent,
                            Colors.black87,
                          ],
                          stops: [0, .2, .68, 1],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 13,
                    top: 12,
                    right: 13,
                    child: Column(
                      children: [
                        AnimatedBuilder(
                          animation: progress,
                          builder: (_, _) => Row(
                            children: [
                              for (int i = 0; i < widget.items.length; i++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 1.5,
                                    ),
                                    child: LinearProgressIndicator(
                                      value: i < index
                                          ? 1
                                          : i == index
                                          ? progress.value
                                          : 0,
                                      color: Colors.white,
                                      backgroundColor: Colors.white30,
                                      minHeight: 3,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        gap(10),
                        Row(
                          children: [
                            Face(m, size: 37),
                            gap(11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.name,
                                    style: ts(14, w: 700, color: Colors.white),
                                  ),
                                  Text(
                                    age(p.at),
                                    style: ts(12, color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                            RoundButton(
                              LucideIcons.x,
                              'Đóng',
                              () => Navigator.pop(context),
                              dark: true,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 17,
                    bottom: 19,
                    right: 12,
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: open,
                            child: Text(
                              p.text.isEmpty ? 'Viết bình luận…' : p.text,
                              style: ts(15, w: 600, color: Colors.white),
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        gap(8),
                        IconButton(
                          tooltip: 'Yêu thích',
                          icon: Icon(
                            p.hearts.containsKey(s.uid)
                                ? Icons.favorite_rounded
                                : LucideIcons.heart,
                            color: p.hearts.containsKey(s.uid)
                                ? Colors.redAccent
                                : Colors.white,
                          ),
                          onPressed: () => handle(
                            context,
                            () => s.react(p, p.hearts[s.uid] ?? 'heart'),
                          ),
                        ),
                        RoundButton(
                          LucideIcons.message_circle,
                          'Bình luận',
                          open,
                          dark: true,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
            missing: Empty(
              dark: true,
              icon: LucideIcons.image_off,
              title: 'Ảnh đã được gỡ',
              action: TextButton(
                onPressed: () => step(1),
                child: const Text('Tiếp tục'),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class Album extends StatelessWidget {
  const Album({super.key});
  @override
  Widget build(BuildContext context) {
    void add() => compose(context, 'post', ImageSource.gallery);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: const Text('Ảnh chung'),
        actions: [
          RoundButton(LucideIcons.image_plus, 'Thêm ảnh', add),
          gap(15),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LivePosts(
          photos: true,
          count: 21,
          builder: (ctx, posts, more) {
            if (posts.isEmpty) {
              return Empty(
                icon: LucideIcons.images,
                title: 'Album của 12A3',
                body: 'Ảnh trong bài viết, kỷ niệm và khoảnh khắc sẽ cùng nằm ở đây.',
                action: FilledButton(
                  onPressed: add,
                  child: const Text('Chọn ảnh'),
                ),
              );
            }
            final pics = [
              for (final p in posts)
                for (int i = 0; i < p.files; i++) (p, i),
            ];
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 3,
                          mainAxisSpacing: 3,
                        ),
                    itemCount: pics.length,
                    itemBuilder: (ctx, i) {
                      final (p, n) = pics[i];
                      return Semantics(
                        label:
                            'Ảnh ${i + 1} của ${read(ctx).person(p.author).name}',
                        button: true,
                        child: GestureDetector(
                          onTap: () => push(
                            ctx,
                            PhotoGallery(
                              items: [
                                for (final (post, part) in pics)
                                  PostImage(
                                    post,
                                    index: part,
                                    fit: BoxFit.contain,
                                  ),
                              ],
                              index: i,
                            ),
                          ),
                          onLongPress: () => push(ctx, PostDetail(p.id)),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const ColoredBox(color: paper),
                              PostImage(
                                p,
                                index: n,
                                preview: true,
                                key: ValueKey('${p.id}/$n'),
                              ),
                              Positioned(
                                bottom: 4,
                                right: 4,
                                child: RoundButton(
                                  LucideIcons.message_circle,
                                  'Mở bài viết',
                                  () => push(ctx, PostDetail(p.id)),
                                  dark: true,
                                  size: 32,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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
}

class Memories extends StatelessWidget {
  const Memories({super.key});
  @override
  Widget build(BuildContext context) {
    void add() => compose(context, 'memory');
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(
        titleSpacing: 0,
        title: const Text('Kỷ niệm'),
        actions: [
          RoundButton(LucideIcons.book_plus, 'Thêm kỷ niệm', add),
          gap(15),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LivePosts(
          kind: 'memory',
          builder: (ctx, posts, more) {
            if (posts.isEmpty) {
              return Empty(
                icon: LucideIcons.book_heart,
                title: 'Nhật ký của 12A3',
                body: 'Chọn một ngày thật đáng nhớ để bắt đầu dòng thời gian của lớp mình.',
                action: FilledButton(
                  onPressed: add,
                  child: const Text('Thêm kỷ niệm'),
                ),
              );
            }
            return ListView.builder(
              itemCount: posts.length + 1,
              itemBuilder: (_, i) {
                if (i == posts.length) return More(more);
                final p = posts[i], date = parseDay(p.when);
                final first =
                    i == 0 ||
                    posts[i - 1].when.substring(0, 7) != p.when.substring(0, 7);
                return Column(
                  key: ValueKey(p.id),
                  children: [
                    if (first && date != null)
                      Section('Tháng ${date.month} · ${date.year}'),
                    EntryCard(p),
                    gap(9),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class SavedPosts extends StatelessWidget {
  const SavedPosts({super.key});
  @override
  Widget build(BuildContext context) {
    final s = of(context), ids = s.saved.toList();
    return Scaffold(
      backgroundColor: paper,
      appBar: AppBar(titleSpacing: 0, title: const Text('Đã lưu')),
      body: SafeArea(
        top: false,
        child: ids.isEmpty
            ? const Empty(
                icon: LucideIcons.bookmark,
                title: 'Chưa có bài viết đã lưu',
                body: 'Nhấn biểu tượng đánh dấu trên bài viết hoặc clip để xem lại. Chỉ mình bạn thấy danh sách này.',
              )
            : ListView.builder(
                itemCount: ids.length,
                itemBuilder: (_, i) {
                  final id = ids[i];
                  return Padding(
                    key: ValueKey(id),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OnePost(
                      id,
                      (p) => EntryCard(p),
                      missing: ListTile(
                        title: const Text('Bài viết đã được gỡ'),
                        trailing: TextButton(
                          onPressed: () => handle(context, () => s.save(id)),
                          child: const Text('Bỏ lưu'),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
