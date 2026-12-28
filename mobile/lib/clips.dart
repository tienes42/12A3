import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:video_player/video_player.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'music_hub.dart';
import 'platform_media.dart';
import 'queries.dart';
import 'posts.dart';
import 'compose.dart';
import 'profile.dart';

class ClipPlayer extends StatefulWidget {
  const ClipPlayer({
    super.key,
    required this.load,
    required this.active,
    this.poster,
    this.muted = true,
    this.showListen = false,
    this.bottom = 14,
  });
  final Future<Uint8List> Function() load;
  final Uint8List? poster;
  final bool active, muted, showListen;
  final double bottom;
  @override
  State<ClipPlayer> createState() => _ClipPlayerState();
}

class _ClipPlayerState extends State<ClipPlayer> with WidgetsBindingObserver {
  VideoPlayerController? ctrl;
  Future<void> Function()? release;
  bool loading = false, broken = false, paused = false, visible = true;
  late bool silent = widget.muted;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) unawaited(play());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    visible = state == AppLifecycleState.resumed;
    unawaited(sync());
  }

  @override
  void didUpdateWidget(ClipPlayer old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) {
      if (widget.active && ctrl == null && !loading) {
        unawaited(play());
      } else {
        unawaited(sync());
      }
    }
  }

  Future<void> sync() async {
    final current = ctrl;
    if (current == null || !current.value.isInitialized) return;
    try {
      if (widget.active && visible && !paused) {
        await current.play();
      } else {
        await current.pause();
      }
    } catch (_) {
      if (mounted && current == ctrl && widget.active) {
        setState(() => paused = true);
      }
    }
  }

  Future<void> toggleSound() async {
    final current = ctrl;
    if (current == null) return;
    final next = !silent;
    try {
      await current.setVolume(next ? 0 : 1);
      if (!mounted || current != ctrl) return;
      setState(() {
        silent = next;
        if (!silent) paused = false;
      });
      if (!silent) await sync();
    } catch (_) {
      if (mounted) toast(context, 'Chạm vào clip để nghe lại.');
    }
  }

  Future<void> play() async {
    if (loading) return;
    loading = true;
    broken = false;
    if (mounted) setState(() {});
    VideoPlayerController? next;
    Future<void> Function()? clear;
    try {
      final bytes = await widget.load();
      if (!mounted) return;
      (next, clear) = await playerFor(bytes);
      await next.initialize().timeout(const Duration(seconds: 25));
      if (!mounted) return;
      await next.setLooping(true);
      await next.setVolume(silent ? 0 : 1);
      if (!mounted) return;
      ctrl = next;
      release = clear;
      next = null;
      clear = null;
      await sync();
    } catch (_) {
      if (mounted) {
        broken = true;
        await _disposeCurrent();
      }
    } finally {
      if (next != null) await next.dispose();
      if (clear != null) await clear();
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _disposeCurrent() async {
    final c = ctrl, clean = release;
    ctrl = null;
    release = null;
    try {
      await c?.dispose();
    } finally {
      await clean?.call();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_disposeCurrent());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = ctrl;
    return ColoredBox(
      color: const Color(0xff070c18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (current == null && widget.poster != null)
            PhotoView(widget.poster!, fit: BoxFit.contain),
          if (current != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                setState(() => paused = !paused);
                unawaited(sync());
              },
              child: Center(
                child: AspectRatio(
                  aspectRatio: current.value.aspectRatio,
                  child: VideoPlayer(current),
                ),
              ),
            ),
          if (loading)
            const Busy(color: Colors.white)
          else if (broken)
            Center(
              child: FilledButton.icon(
                onPressed: play,
                icon: const Icon(LucideIcons.rotate_cw),
                label: const Text('Tải lại clip'),
              ),
            )
          else if (paused && current != null)
            const IgnorePointer(
              child: Center(
                child: Icon(
                  Icons.play_circle_fill_rounded,
                  size: 66,
                  color: Colors.white70,
                ),
              ),
            ),
          if (current != null) ...[
            Positioned(
              left: 14,
              bottom: widget.bottom,
              child: widget.showListen && silent
                  ? FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.black54,
                        minimumSize: const Size(90, 37),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: toggleSound,
                      icon: const Icon(Icons.volume_up_rounded, size: 19),
                      label: const Text('Nghe thử'),
                    )
                  : RoundButton(
                      silent ? LucideIcons.volume_x : LucideIcons.volume_2,
                      silent ? 'Bật âm thanh' : 'Tắt âm thanh',
                      toggleSound,
                      dark: true,
                      size: 37,
                    ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: VideoProgressIndicator(
                current,
                allowScrubbing: true,
                colors: const VideoProgressColors(
                  playedColor: yellow,
                  bufferedColor: Colors.white38,
                  backgroundColor: Colors.white12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class Clips extends StatefulWidget {
  const Clips({super.key, this.initial, this.active = true});
  final String? initial;
  final bool active;
  @override
  State<Clips> createState() => _ClipsState();
}

class _ClipsState extends State<Clips> {
  final page = PageController();
  int idx = 0;
  bool suspended = false;
  final order = <String>[];
  Future<void> hold(Future<dynamic> Function() action) async {
    if (suspended) return;
    setState(() => suspended = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => suspended = false);
    }
  }

  @override
  void dispose() {
    page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focus = widget.initial;
    void make() => hold(() => compose(context, 'clip'));
    return Scaffold(
      backgroundColor: const Color(0xff070c18),
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            LivePosts(
              kind: 'clip',
              count: 10,
              builder: (ctx, posts, more) {
                if (focus != null && !posts.any((p) => p.id == focus)) {
                  return OnePost(
                    focus,
                    (p) => p.clip
                        ? showClip(p, true)
                        : const Empty(
                            icon: LucideIcons.video_off,
                            title: 'Không tìm thấy clip',
                            dark: true,
                          ),
                    missing: const Empty(
                      icon: LucideIcons.video_off,
                      title: 'Clip đã được gỡ',
                      dark: true,
                    ),
                  );
                }
                if (posts.isEmpty) {
                  return Empty(
                    icon: LucideIcons.clapperboard,
                    title: 'Clip đầu tiên của 12A3',
                    body: 'Quay một đoạn ngắn hoặc chọn video có sẵn để cả lớp cùng xem.',
                    dark: true,
                    action: FilledButton.icon(
                      onPressed: make,
                      icon: const Icon(LucideIcons.video),
                      label: const Text('Đăng clip'),
                    ),
                  );
                }
                final map = {for (final p in posts) p.id: p};
                order.removeWhere((id) => !map.containsKey(id));
                if (focus != null && !order.contains(focus)) {
                  order.insert(0, focus);
                }
                for (final p in posts) {
                  if (!order.contains(p.id)) order.add(p.id);
                }
                if (idx >= order.length) idx = order.length - 1;
                return PageView.builder(
                  controller: page,
                  scrollDirection: Axis.vertical,
                  itemCount: order.length,
                  onPageChanged: (i) {
                    setState(() => idx = i);
                    if (i >= order.length - 2) more?.call();
                  },
                  itemBuilder: (_, i) {
                    final p = map[order[i]]!;
                    return KeyedSubtree(
                      key: ValueKey(p.id),
                      child: showClip(p, i == idx),
                    );
                  },
                );
              },
            ),
            Positioned(
              left: focus == null ? 17 : 6,
              top: 9,
              right: 14,
              child: Row(
                children: [
                  if (focus != null)
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      tooltip: 'Quay lại',
                      icon: const Icon(
                        LucideIcons.arrow_left,
                        color: Colors.white,
                      ),
                    ),
                  Text('Clip', style: ts(25, color: Colors.white, w: 800)),
                  gap(8),
                  const Tag('12A3', bg: Colors.white12, color: Colors.white),
                  const Spacer(),
                  RoundButton(
                    Icons.headphones_rounded,
                    'Nghe nhạc',
                    () => hold(() => push(context, const MusicHub())),
                    dark: true,
                  ),
                  gap(8),
                  RoundButton(LucideIcons.video, 'Đăng clip', make, dark: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget showClip(Post p, bool active) {
    final s = of(context), author = s.person(p.author);
    final chosen = p.hearts[s.uid];
    Widget button(
      IconData icon,
      String tip,
      VoidCallback onTap, {
      Color color = Colors.white,
      String? label,
    }) => Column(
      children: [
        IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(
            icon,
            size: 28,
            color: color,
            shadows: const [Shadow(blurRadius: 9, color: Colors.black38)],
          ),
        ),
        if (label != null)
          Text(label, style: ts(12, w: 700, color: Colors.white)),
        gap(8),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipPlayer(
          load: () => s.readClip(p),
          poster: p.thumb,
          active: active && widget.active && !suspended,
          bottom: 19,
        ),
        const IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black45,
                  Colors.transparent,
                  Colors.transparent,
                  Colors.black54,
                ],
                stops: [0, .18, .67, 1],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 13,
          left: 62,
          right: 68,
          child: GestureDetector(
            onTap: () => hold(() => push(context, PostDetail(p.id))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(author.name, style: ts(15, w: 700, color: Colors.white)),
                if (p.text.isNotEmpty) ...[
                  gap(5),
                  Text(
                    p.text,
                    style: ts(13.5, color: Colors.white),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                gap(6),
                Text(age(p.at), style: ts(11.5, color: Colors.white70)),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: 14,
          right: 6,
          child: Column(
            children: [
              Face(
                author,
                size: 43,
                onTap: () => hold(() => push(context, Profile(id: p.author))),
              ),
              gap(8),
              GestureDetector(
                onLongPress: () => hold(() => pickReaction(context, p)),
                child: button(
                  chosen == null ? LucideIcons.heart : Icons.favorite_rounded,
                  'Yêu thích',
                  () => handle(context, () => s.react(p, chosen ?? 'heart')),
                  color: chosen == null
                      ? Colors.white
                      : const Color(0xffff476a),
                  label: p.hearts.length.toString(),
                ),
              ),
              button(
                LucideIcons.message_circle,
                'Bình luận',
                () => hold(
                  () => push(context, PostDetail(p.id, commentsOnly: true)),
                ),
              ),
              button(
                s.saved.contains(p.id)
                    ? Icons.bookmark_rounded
                    : LucideIcons.bookmark,
                'Lưu clip',
                () => handle(context, () => s.save(p.id)),
                color: s.saved.contains(p.id) ? yellow : Colors.white,
              ),
              button(
                LucideIcons.ellipsis,
                'Tùy chọn',
                () => hold(() => postOptions(context, p)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
