import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'music_editor.dart';
import 'music_model.dart';
import 'photos.dart';
import 'platform_media.dart';
import 'clips.dart';

const kinds = <String, (String, IconData, String)>{
  'post': ('Bài viết', LucideIcons.pencil_line, 'Hôm nay lớp mình có gì vui?'),
  'moment': ('Khoảnh khắc', LucideIcons.camera, 'Kể thêm về khoảnh khắc này…'),
  'clip': ('Clip', LucideIcons.clapperboard, 'Viết chú thích cho clip…'),
  'memory': ('Kỷ niệm', LucideIcons.book_heart, 'Mình muốn nhớ mãi điều gì?'),
  'notice': (
    'Thông báo',
    LucideIcons.megaphone,
    'Thông tin cần gửi đến cả lớp…',
  ),
};
Future<String?> compose(
  BuildContext context, [
  String kind = 'post',
  ImageSource? source,
]) => push<String>(context, Composer(kind: kind, source: source), full: true);
Future<void> createMenu(BuildContext context) {
  final admin = read(context).admin;
  return choices(context, 'Chia sẻ cùng 12A3', [
    for (final item in kinds.entries)
      if (item.key != 'notice' || admin)
        (item.value.$2, item.value.$1, () => compose(context, item.key)),
  ]);
}

Future<DateTime?> pickDay(
  BuildContext context,
  DateTime day, {
  bool past = false,
}) async {
  final today = vnDay(DateTime.now());
  final last = past ? today : DateTime.utc(2099, 12, 31);
  final picked = await showDatePicker(
    context: context,
    initialDate: day.isAfter(last) ? last : day,
    firstDate: DateTime(2000),
    lastDate: last,
    currentDate: today,
    useRootNavigator: false,
    helpText: past ? 'Ngày kỷ niệm' : 'Ngày thi tốt nghiệp THPT',
  );
  return picked == null
      ? null
      : DateTime.utc(picked.year, picked.month, picked.day);
}

class Composer extends StatefulWidget {
  const Composer({super.key, required this.kind, this.source});
  final String kind;
  final ImageSource? source;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final body = TextEditingController();
  final selectedKind = GlobalKey();

  void revealKind() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chip = selectedKind.currentContext;
      final box = chip?.findRenderObject();
      if (chip == null || box == null || !box.attached) return;
      Scrollable.of(chip, axis: Axis.horizontal).position.ensureVisible(
        box,
        alignment: .5,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  final images = <Uint8List>[];
  Uint8List? sourceVideo, cover;
  int clipMs = 0;
  MixedClip? mix;
  Uint8List? get video => mix?.video ?? sourceVideo;
  bool editingMusic = false;

  void clearVideo() {
    sourceVideo = null;
    cover = null;
    mix = null;
    clipMs = 0;
  }

  Future<void> editMusic() async {
    if (busy || editingMusic || sourceVideo == null) return;
    FocusScope.of(context).unfocus();
    setState(() => editingMusic = true);
    try {
      final next = await push<MixedClip>(
        context,
        MusicEditor(
          source: sourceVideo!,
          poster: cover,
          clipMs: clipMs,
          initial: mix,
        ),
        full: true,
      );
      if (mounted && next != null) {
        mix = next;
        error = null;
      }
    } finally {
      if (mounted) setState(() => editingMusic = false);
    }
  }

  bool busy = false, pin = true, submitted = false;
  String? error;
  DateTime day = vnDay(DateTime.now());
  late String kind = widget.kind;
  final picker = ImagePicker();
  bool get isClip => kind == 'clip';
  bool get single => kind == 'moment';
  bool get dirty =>
      body.text.trim().isNotEmpty || images.isNotEmpty || video != null;
  bool get ready =>
      !busy &&
      switch (kind) {
        'clip' => video != null,
        'moment' => images.length == 1,
        'notice' => body.text.trim().isNotEmpty,
        _ => dirty,
      };
  @override
  void initState() {
    super.initState();
    revealKind();
    if (widget.source != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) select(widget.source!);
      });
    }
  }

  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  Future<void> select(ImageSource source) async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      error = null;
      busy = true;
    });
    try {
      if (isClip) {
        final file = await picker.pickVideo(
          source: source,
          maxDuration: const Duration(seconds: maxClipSeconds),
        );
        if (file == null) return;
        final (data, poster, duration) = await encodeClip(file);
        if (!mounted) return;
        sourceVideo = data;
        clipMs = duration;
        mix = null;
        cover = poster;
      } else {
        final remaining = single ? 1 : maxParts - images.length;
        if (remaining < 1) throw const UserIssue('Bài viết đã có đủ 6 ảnh.');
        final files = <XFile>[];
        if (source == ImageSource.gallery && remaining > 1) {
          files.addAll(
            await picker.pickMultiImage(
              maxWidth: 1920,
              maxHeight: 1920,
              limit: remaining,
              requestFullMetadata: false,
            ),
          );
        } else {
          final file = await picker.pickImage(
            source: source,
            maxWidth: 1920,
            maxHeight: 1920,
            requestFullMetadata: false,
          );
          if (file != null) files.add(file);
        }
        if (files.length > remaining) {
          throw UserIssue('Bạn có thể chọn thêm tối đa $remaining ảnh.');
        }
        for (final f in files) {
          final jpeg = await photo(f);
          if (single) images.clear();
          images.add(jpeg);
        }
      }
    } catch (e) {
      error = e is UserIssue ? e.message : 'Chưa mở được tệp. Kiểm tra quyền camera, thư viện hoặc thử tệp khác.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> publish() async {
    if (!ready) return;
    final store = read(context);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final id = await store.publish(
        text: body.text,
        kind: kind,
        photos: images,
        video: video,
        poster: cover,
        day: kind == 'memory' ? day : null,
        pinned: pin,
      );
      if (mounted) {
        submitted = true;
        toast(context, 'Đã chia sẻ với lớp.');
        Navigator.of(context).pop(id);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = explain(e);
        });
      }
    }
  }

  Future<void> leave() async {
    if (busy) return;
    if (!dirty ||
        await confirm(
          context,
          'Bỏ bản nháp?',
          'Ảnh và nội dung chưa đăng sẽ bị bỏ.',
          button: 'Bỏ bản nháp',
        )) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> changeKind(String value) async {
    if (value == kind || busy) return;
    final clear =
        (value == 'clip' && images.isNotEmpty) ||
        (value == 'moment' && images.length > 1) ||
        video != null;
    if (clear &&
        !await confirm(
          context,
          'Đổi kiểu bài?',
          'Các tệp đã chọn sẽ bị bỏ. Phần chữ vẫn được giữ.',
          button: 'Đổi kiểu',
          negative: false,
        )) {
      return;
    }
    if (mounted) {
      setState(() {
        if (clear) {
          images.clear();
          clearVideo();
        }
        kind = value;
        error = null;
      });
      revealKind();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context), item = kinds[kind]!;
    return PopScope<String>(
      canPop: submitted || (!dirty && !busy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !submitted) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: busy ? null : leave,
            icon: const Icon(LucideIcons.x),
            tooltip: 'Đóng',
          ),
          titleSpacing: 0,
          title: Text('Tạo ${item.$1.toLowerCase()}', style: ts(17, w: 800)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: FilledButton(
                onPressed: ready ? publish : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(72, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
                child: busy ? const Busy(size: 17) : const Text('Đăng'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 17),
                      child: Row(
                        children: [
                          Face(s.me, size: 48),
                          gap(12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.me.name, style: ts(15, w: 700)),
                                gap(3),
                                Row(
                                  children: [
                                    const Icon(
                                      LucideIcons.lock_keyhole,
                                      size: 13,
                                      color: muted,
                                    ),
                                    gap(5),
                                    Text(
                                      'Chỉ lớp 12A3',
                                      style: ts(12.5, color: muted, w: 500),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    gap(16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          for (final k in kinds.entries)
                            if (k.key != 'notice' || s.admin)
                              Padding(
                                padding: const EdgeInsets.only(right: 7),
                                child: ChoiceChip(
                                  key: kind == k.key ? selectedKind : null,
                                  showCheckmark: false,
                                  side: BorderSide.none,
                                  selectedColor: pale,
                                  backgroundColor: paper,
                                  shape: shape(22),
                                  label: Text(
                                    k.value.$1,
                                    style: ts(
                                      12,
                                      w: 700,
                                      color: k.key == kind ? blue : muted,
                                    ),
                                  ),
                                  selected: kind == k.key,
                                  onSelected: (_) => changeKind(k.key),
                                ),
                              ),
                        ],
                      ),
                    ),
                    if (kind == 'memory')
                      ListTile(
                        onTap: busy
                            ? null
                            : () async {
                                final v = await pickDay(
                                  context,
                                  day,
                                  past: true,
                                );
                                if (mounted && v != null) {
                                  setState(() => day = v);
                                }
                              },
                        leading: const Icon(
                          LucideIcons.calendar_heart,
                          color: blue,
                        ),
                        title: Text(
                          'Kỷ niệm ngày ${dayLabel(day)}',
                          style: ts(14, w: 700),
                        ),
                        trailing: const Icon(
                          LucideIcons.chevron_down,
                          size: 18,
                        ),
                      ),
                    if (kind == 'notice')
                      SwitchListTile(
                        title: Text('Ghim đầu bảng tin', style: ts(14, w: 700)),
                        subtitle: Text(
                          'Thay thông báo đang ghim',
                          style: ts(12.5, color: muted),
                        ),
                        value: pin,
                        onChanged: busy ? null : (v) => setState(() => pin = v),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: TextField(
                        controller: body,
                        onChanged: (_) => setState(() {}),
                        enabled: !busy,
                        style: ts(body.text.length > 120 ? 16 : 19, h: 1.55),
                        maxLength: 3000,
                        maxLines: null,
                        minLines: isClip ? 1 : 4,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: item.$3,
                          hintStyle: ts(18, color: muted),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          filled: false,
                          counterText: body.text.length > 2800 ? null : '',
                        ),
                      ),
                    ),
                    if (video != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                        child: Material(
                          color: pale,
                          shape: shape(16),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: busy ? null : editMusic,
                                  borderRadius: radius(),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.library_music_rounded,
                                          color: blue,
                                          size: 21,
                                        ),
                                        gap(10),
                                        Expanded(
                                          child: Text(
                                            mix?.settings.track.name ??
                                                'Thêm nhạc',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: ts(14, w: 700, color: blue),
                                          ),
                                        ),
                                        Icon(
                                          mix == null
                                              ? Icons.add_rounded
                                              : Icons.tune_rounded,
                                          color: blue,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (mix != null)
                                IconButton(
                                  onPressed: busy
                                      ? null
                                      : () => setState(() => mix = null),
                                  tooltip: 'Bỏ nhạc',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 19,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: ClipRRect(
                          borderRadius: radius(),
                          child: SizedBox(
                            height: 304,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ClipPlayer(
                                  key: ObjectKey(video),
                                  load: () async => video!,
                                  active: !busy && !editingMusic,
                                  showListen: mix != null,
                                  poster: cover,
                                ),
                                Positioned(
                                  top: 10,
                                  right: 10,
                                  child: RoundButton(
                                    LucideIcons.x,
                                    'Bỏ clip',
                                    () {
                                      if (!busy) {
                                        setState(clearVideo);
                                      }
                                    },
                                    dark: true,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (images.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 17),
                        child: GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: images.length == 1 ? 1 : 2,
                          mainAxisSpacing: 7,
                          crossAxisSpacing: 7,
                          children: [
                            for (int i = 0; i < images.length; i++)
                              ClipRRect(
                                borderRadius: radius(),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    PhotoView(images[i]),
                                    Positioned(
                                      top: 7,
                                      right: 7,
                                      child: RoundButton(
                                        LucideIcons.x,
                                        'Bỏ ảnh',
                                        () {
                                          if (!busy) {
                                            setState(() => images.removeAt(i));
                                          }
                                        },
                                        size: 32,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    if ((isClip || single) && images.isEmpty && video == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 17),
                        child: Material(
                          color: pale,
                          shape: shape(22),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: busy
                                ? null
                                : () => select(ImageSource.camera),
                            child: Empty(
                              icon: item.$2,
                              title: isClip
                                  ? 'Quay video'
                                  : 'Chụp một khoảnh khắc',
                              body: isClip
                                  ? 'Tối đa 30 giây, 4,5 MiB sau khi nén.'
                                  : 'Ảnh hiện trên đầu bảng tin 24 giờ và được lưu vào album chung.',
                            ),
                          ),
                        ),
                      ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.all(17),
                        child: Text(
                          error!,
                          style: ts(14, color: danger, w: 600),
                        ),
                      ),
                    gap(15),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 9, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => select(ImageSource.camera),
                        icon: Icon(
                          isClip ? LucideIcons.video : LucideIcons.camera,
                          size: 19,
                        ),
                        label: Text(isClip ? 'Quay clip' : 'Chụp ảnh'),
                      ),
                    ),
                    Container(width: 1, height: 24, color: hair),
                    Expanded(
                      child: TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => select(ImageSource.gallery),
                        icon: const Icon(LucideIcons.images, size: 19),
                        label: const Text('Thư viện'),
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
