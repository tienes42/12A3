import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'clips.dart';
import 'core.dart';
import 'design.dart';
import 'music_model.dart';
import 'platform_media.dart';

class MusicEditor extends StatefulWidget {
  const MusicEditor({
    super.key,
    required this.source,
    required this.clipMs,
    this.poster,
    this.initial,
    this.render = mixClip,
    this.pick = pickMusic,
  });
  final Uint8List source;
  final int clipMs;
  final Uint8List? poster;
  final MixedClip? initial;
  final Future<Uint8List> Function(Uint8List, MixSettings) render;
  final Future<MusicTrack?> Function() pick;
  @override
  State<MusicEditor> createState() => _MusicEditorState();
}

class _MusicEditorState extends State<MusicEditor> {
  late final suggested = autoSong(widget.clipMs);
  MusicTrack? track;
  MixedClip? preview;
  int start = 0;
  double original = .65, bed = .55;
  bool picking = false, rendering = false;
  String? error;
  Timer? cooldown;
  MixSettings? queued;
  MixSettings get settings =>
      (track: track!, startMs: start, original: original, bed: bed);
  bool get bothMuted => original == 0 && bed == 0;
  bool get ready =>
      track != null && !bothMuted && preview?.settings == settings && !picking;

  @override
  void initState() {
    super.initState();
    preview = widget.initial;
    final saved = preview?.settings;
    if (saved == null) {
      unawaited(choose(suggested));
    } else {
      track = saved.track;
      start = saved.startMs;
      original = saved.original;
      bed = saved.bed;
    }
  }

  @override
  void dispose() {
    cooldown?.cancel();
    super.dispose();
  }

  Future<void> choose(Soundtrack? song, {bool reset = false}) async {
    if (picking) return;
    // Keep a failed preview retryable if the system picker is cancelled.
    setState(() => picking = true);
    try {
      final next = song == null ? await widget.pick() : await song.load();
      if (!mounted || next == null) return;
      setState(() {
        track = next;
        start = next.autoStart(widget.clipMs);
        if (reset) {
          original = .65;
          bed = .55;
        }
      });
      schedule(immediate: true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is UserIssue ? e.message : 'Không đọc được bài này. Hãy thử tệp MP3, M4A, AAC hoặc WAV khác.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  // Each preview starts from the unmodified clip. Keep at most one pending mix
  // while the platform encoder finishes the previous edit.
  void schedule({bool immediate = false}) {
    cooldown?.cancel();
    queued = null;
    error = null;
    if (bothMuted || preview?.settings == settings) return;
    void submit() {
      queued = settings;
      if (!rendering) unawaited(renderLatest());
    }

    if (immediate) {
      submit();
    } else {
      cooldown = Timer(const Duration(milliseconds: 370), submit);
    }
  }

  Future<void> renderLatest() async {
    setState(() => rendering = true);
    while (mounted && queued != null) {
      final current = queued!;
      queued = null;
      try {
        final video = await widget.render(widget.source, current);
        if (!mounted) return;
        if (settings == current) {
          preview = (settings: current, video: video);
          queued = null;
        }
      } catch (e) {
        if (!mounted) return;
        if (settings == current) {
          error = e is UserIssue ? e.message : 'Chưa ghép được trên thiết bị này. Hãy thử bài khác hoặc clip MP4 có âm thanh AAC.';
          if (kDebugMode) debugPrint('Mix failed: $e');
        }
      }
    }
    if (mounted) setState(() => rendering = false);
  }

  Widget control(
    String title,
    String label,
    double value,
    double max,
    ValueChanged<double> change,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: Text(title, style: ts(13, w: 700))),
          Text(label, style: ts(13, w: 700, color: blue)),
        ],
      ),
      SizedBox(
        height: 38,
        child: Slider(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          max: max <= 0 ? 1 : max,
          value: value,
          semanticFormatterCallback: (_) => label,
          onChanged: max <= 0 || picking
              ? null
              : (v) {
                  setState(() => change(v));
                  schedule();
                },
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final picked = track;
    final height = (MediaQuery.sizeOf(context).height * .285).clamp(
      165.0,
      285.0,
    );
    final repeats = picked != null && picked.durationMs - start < widget.clipMs;
    return Scaffold(
      appBar: AppBar(
        title: Text('Ghép nhạc', style: ts(18, w: 800)),
        titleSpacing: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(76, 38),
                padding: const EdgeInsets.symmetric(horizontal: 15),
              ),
              onPressed: ready ? () => Navigator.pop(context, preview) : null,
              child: const Text('Dùng nhạc'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 5, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: radius(20),
                child: SizedBox(
                  height: height,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (ready)
                        ClipPlayer(
                          key: ObjectKey(preview!.video),
                          load: () async => preview!.video,
                          active: true,
                          poster: widget.poster,
                          muted: kIsWeb,
                          showListen: true,
                        )
                      else ...[
                        const ColoredBox(color: ink),
                        if (widget.poster != null)
                          Opacity(
                            opacity: .42,
                            child: PhotoView(
                              widget.poster!,
                              fit: BoxFit.contain,
                            ),
                          ),
                        Center(
                          child: bothMuted && !picking
                              ? Padding(
                                  padding: const EdgeInsets.all(22),
                                  child: Text(
                                    'Tăng tiếng gốc hoặc nhạc nền để nghe thử.',
                                    textAlign: TextAlign.center,
                                    style: ts(14, color: Colors.white, w: 600),
                                  ),
                                )
                              : error == null || picking
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Busy(color: Colors.white),
                                    gap(12),
                                    Text(
                                      picking
                                          ? 'Đang chọn nhạc…'
                                          : 'Đang ghép nhạc…',
                                      style: ts(
                                        13,
                                        color: Colors.white,
                                        w: 600,
                                      ),
                                    ),
                                  ],
                                )
                              : FilledButton.icon(
                                  onPressed: track == null
                                      ? () => choose(suggested)
                                      : () => schedule(immediate: true),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Thử lại'),
                                ),
                        ),
                      ],
                      Positioned(
                        top: 12,
                        right: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: radius(20),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Text(
                              musicTime(widget.clipMs, precise: true),
                              style: ts(12, color: Colors.white, w: 700),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error!, style: ts(13, color: danger, w: 600)),
                ),
              Row(
                children: [
                  Expanded(child: Text('Nhạc A3', style: ts(16, w: 800))),
                  TextButton.icon(
                    onPressed: picking
                        ? null
                        : () => choose(suggested, reset: true),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                    label: const Text('Tự ghép'),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final song in songs) ...[
                    if (song != songs.first) gap(8),
                    Expanded(
                      child: _SongCard(
                        song,
                        picked?.song == song,
                        picking ? null : () => choose(song),
                      ),
                    ),
                  ],
                ],
              ),
              gap(8),
              Material(
                color: picked != null && picked.song == null ? pale : paper,
                shape: shape(14),
                child: InkWell(
                  borderRadius: radius(14),
                  onTap: picking ? null : () => choose(null),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 13,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.folder_open_rounded,
                          size: 21,
                          color: blue,
                        ),
                        gap(9),
                        Expanded(
                          child: Text(
                            picked != null && picked.song == null
                                ? picked.name
                                : 'Chọn nhạc từ máy',
                            style: ts(13, w: 700),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 19,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              gap(15),
              if (picked != null) ...[
                control(
                  'Bắt đầu bài nhạc',
                  '${musicTime(start, precise: true)} / ${musicTime(picked.durationMs)}',
                  start.toDouble(),
                  picked.lastStart.toDouble(),
                  (v) => start =
                      (v / 100).round().clamp(0, picked.lastStart ~/ 100) * 100,
                ),
                if (repeats)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Lặp đoạn đã chọn cho đủ clip.',
                      style: ts(12, color: blue, w: 600),
                    ),
                  ),
                control(
                  'Tiếng gốc',
                  '${(original * 100).round()}%',
                  original,
                  1,
                  (v) => original = (100 * v).round() / 100,
                ),
                control(
                  'Nhạc nền',
                  '${(bed * 100).round()}%',
                  bed,
                  1,
                  (v) => bed = (100 * v).round() / 100,
                ),
              ],
              Text(
                'A3 tự cắt hoặc lặp nhạc cho vừa clip. Chỉ chọn nhạc bạn có quyền dùng, tối đa 16 MiB và 5 phút.',
                style: ts(12, color: muted, h: 1.55),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SongCard extends StatelessWidget {
  const _SongCard(this.song, this.selected, this.onTap);
  final Soundtrack song;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (song.asset) {
      'tan-truong' => (const Color(0xffc3541a), Icons.wb_twilight_rounded),
      'bat-nhip' => (const Color(0xff9c3068), Icons.graphic_eq_rounded),
      _ => (const Color(0xff3c51b5), Icons.cloud_outlined),
    };
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? color : color.withValues(alpha: .09),
        borderRadius: radius(15),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius(15),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      icon,
                      size: 24,
                      color: selected ? Colors.white : color,
                    ),
                    const Spacer(),
                    if (selected)
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 17,
                        color: Colors.white,
                      ),
                  ],
                ),
                gap(6),
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(12.5, w: 800, color: selected ? Colors.white : ink),
                ),
                gap(2),
                Text(
                  '${song.bpm} BPM',
                  style: ts(11, w: 600, color: selected ? Colors.white : color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
