import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'photos.dart';

class BuiltInSticker {
  const BuiltInSticker(this.pack, this.id, this.label);
  final String pack, id, label;
  String get code => 'builtin:$pack:$id';
  String get asset => 'assets/stickers/${pack}_$id.png';
}

class StickerPack {
  const StickerPack(this.id, this.title, this.items);
  final String id, title;
  final List<BuiltInSticker> items;
}

const builtInStickerPacks = <StickerPack>[
  StickerPack('meo', 'Mèo A3', [
    BuiltInSticker('meo', 'ok', 'OK luôn'),
    BuiltInSticker('meo', 'haha', 'Cười xỉu'),
    BuiltInSticker('meo', 'tim', 'Yêu lắm'),
    BuiltInSticker('meo', 'ua', 'Ủa???'),
    BuiltInSticker('meo', 'khoc', 'Hết cứu'),
    BuiltInSticker('meo', 'ngungon', 'Ngủ ngon'),
    BuiltInSticker('meo', 'camon', 'Cảm ơn'),
    BuiltInSticker('meo', 'khum', 'Khum nha'),
    BuiltInSticker('meo', 'chay', 'Cháy quá'),
    BuiltInSticker('meo', 'an', 'Đi ăn đê'),
    BuiltInSticker('meo', 'cuu', 'Cứu t với'),
    BuiltInSticker('meo', 'bye', 'Bai nhé'),
  ]),
  StickerPack('lop', 'Lớp 12A3', [
    BuiltInSticker('lop', 'diem10', 'Điểm 10'),
    BuiltInSticker('lop', 'hocbai', 'Học bài đê'),
    BuiltInSticker('lop', 'haohan', 'Hảo hán'),
    BuiltInSticker('lop', 'xintoi', 'Xin lỗi mà'),
    BuiltInSticker('lop', 'diemdanh', 'Điểm danh'),
    BuiltInSticker('lop', 'len', 'Đỗ NV1'),
    BuiltInSticker('lop', 'troi', 'Trời ơi'),
    BuiltInSticker('lop', 'doi', 'Trà sữa?'),
    BuiltInSticker('lop', 'tuyet', 'Quá đỉnh'),
    BuiltInSticker('lop', 'cho', 'Chờ xíu'),
    BuiltInSticker('lop', 'nghe', 'OK nghe'),
    BuiltInSticker('lop', 'a3', '12A3 mãi đỉnh'),
  ]),
];

final Map<String, BuiltInSticker> _builtInIndex = {
  for (final p in builtInStickerPacks)
    for (final s in p.items) s.code: s,
};

String? builtInStickerAsset(String code) => _builtInIndex[code]?.asset;

String stickerSummary(String code) {
  final built = _builtInIndex[code];
  if (built != null) return 'Nhãn dán: ${built.label}';
  if (code.startsWith('custom:')) return 'Nhãn dán';
  return '';
}

class StickerView extends StatefulWidget {
  const StickerView(this.code, {super.key, this.size = 138});
  final String code;
  final double size;

  @override
  State<StickerView> createState() => _StickerViewState();
}

class _StickerViewState extends State<StickerView> {
  Future<Uint8List?>? _fetch;

  @override
  void didUpdateWidget(StickerView old) {
    super.didUpdateWidget(old);
    if (old.code != widget.code) _fetch = null;
  }

  @override
  Widget build(BuildContext context) {
    final asset = builtInStickerAsset(widget.code);
    if (asset != null) {
      return Image.asset(
        asset,
        width: widget.size,
        height: widget.size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _missing(),
      );
    }
    if (!widget.code.startsWith('custom:')) return _missing();
    final id = widget.code.substring(7);
    final store = of(context);
    final cached = store.stickersById[id]?.data;
    if (cached != null) return _memory(cached);
    _fetch ??= store.readSticker(id);
    return FutureBuilder<Uint8List?>(
      future: _fetch,
      builder: (_, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return SizedBox.square(
            dimension: widget.size,
            child: const Busy(size: 20),
          );
        }
        final bytes = snap.data;
        if (bytes == null) return _missing();
        return _memory(bytes);
      },
    );
  }

  Widget _memory(Uint8List bytes) => SizedBox.square(
    dimension: widget.size,
    child: Image.memory(
      bytes,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _missing(),
    ),
  );

  Widget _missing() => Container(
    width: widget.size,
    height: widget.size * .52,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: paper, borderRadius: radius(14)),
    alignment: Alignment.center,
    child: Text(
      'Nhãn dán đã gỡ',
      style: ts(12, color: muted),
      textAlign: TextAlign.center,
    ),
  );
}

Future<String?> showStickerPicker(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _StickerPickerSheet(),
    );

class _StickerPickerSheet extends StatefulWidget {
  const _StickerPickerSheet();

  @override
  State<_StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<_StickerPickerSheet> {
  // 0 = Mèo A3, 1 = Lớp 12A3, 2 = Của lớp (tự tạo)
  int tab = 0;

  Future<void> _openMaker() async {
    final created = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const StickerMakerSheet(),
    );
    if (created != null && mounted) {
      Navigator.pop(context, created);
    }
  }

  Future<void> _deleteCustom(ClassSticker item) async {
    final s = read(context);
    if (item.author != s.uid && !s.admin) return;
    final ok = await confirm(
      context,
      'Xóa nhãn dán này?',
      'Nhãn dán sẽ bị gỡ khỏi kho chung của lớp 12A3.',
    );
    if (ok && mounted) {
      await handle(
        context,
        () => s.deleteSticker(item.id),
        success: 'Đã gỡ nhãn dán.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = of(context);
    final custom = s.stickers;
    Widget chip(int index, String label, IconData icon) {
      final active = tab == index;
      return Expanded(
        child: InkWell(
          onTap: () => setState(() => tab = index),
          borderRadius: radius(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
            decoration: BoxDecoration(
              color: active ? Colors.white : Colors.transparent,
              borderRadius: radius(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: active ? blue : muted),
                gap(5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(12.5, w: 700, color: active ? blue : muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: SizedBox(
        height: (MediaQuery.sizeOf(context).height * .56).clamp(320.0, 490.0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
              child: Row(
                children: [
                  Expanded(child: Text('Nhãn dán 12A3', style: ts(18, w: 800))),
                  FilledButton.tonalIcon(
                    onPressed: _openMaker,
                    style: FilledButton.styleFrom(
                      backgroundColor: pale,
                      foregroundColor: blue,
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: ts(12.5, w: 700),
                    ),
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Tạo từ ảnh'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: paper,
                  borderRadius: radius(14),
                ),
                child: Row(
                  children: [
                    chip(0, 'Mèo A3', LucideIcons.cat),
                    chip(1, 'Lớp 12A3', LucideIcons.graduation_cap),
                    chip(2, 'Của lớp (${custom.length})', LucideIcons.sparkles),
                  ],
                ),
              ),
            ),
            gap(10),
            Expanded(
              child: tab < 2
                  ? GridView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: builtInStickerPacks[tab].items.length,
                      itemBuilder: (_, i) {
                        final item = builtInStickerPacks[tab].items[i];
                        return InkWell(
                          borderRadius: radius(14),
                          onTap: () => Navigator.pop(context, item.code),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Image.asset(
                              item.asset,
                              fit: BoxFit.contain,
                              semanticLabel: item.label,
                            ),
                          ),
                        );
                      },
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: custom.length + 1,
                      itemBuilder: (_, i) {
                        if (i == 0) {
                          return InkWell(
                            borderRadius: radius(16),
                            onTap: _openMaker,
                            child: Container(
                              decoration: BoxDecoration(
                                color: pale,
                                borderRadius: radius(16),
                                border: Border.all(
                                  color: blue.withValues(alpha: .3),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    LucideIcons.image_plus,
                                    color: blue,
                                    size: 24,
                                  ),
                                  gap(4),
                                  Text(
                                    'Tạo mới',
                                    style: ts(11.5, w: 700, color: blue),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        final item = custom[i - 1];
                        return InkWell(
                          borderRadius: radius(14),
                          onTap: () =>
                              Navigator.pop(context, 'custom:${item.id}'),
                          onLongPress: () => _deleteCustom(item),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Image.memory(
                              item.data,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                              semanticLabel: item.label.isEmpty
                                  ? 'Nhãn dán lớp'
                                  : item.label,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            if (tab == 2 && custom.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Chạm để gửi ngay · Nhấn giữ nhãn dán bạn tạo để xóa',
                  style: ts(11.5, color: muted),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum _StickerShape { rounded, circle, square }

class StickerMakerSheet extends StatefulWidget {
  const StickerMakerSheet({super.key});

  @override
  State<StickerMakerSheet> createState() => _StickerMakerSheetState();
}

class _StickerMakerSheetState extends State<StickerMakerSheet> {
  final boundaryKey = GlobalKey();
  final caption = TextEditingController();
  final picker = ImagePicker();
  Uint8List? source;
  _StickerShape cropShape = _StickerShape.rounded;
  bool whiteBorder = true;
  int styleIdx = 0;
  bool busy = false;

  static const _styles = [
    (Colors.white, Color(0xff143e9e), 'Xanh A3'),
    (Color(0xffffeb7a), Color(0xffb81d38), 'Vàng đỏ'),
    (Colors.white, Color(0xff141923), 'Đen trắng'),
  ];

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource src) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final file = await picker.pickImage(
        source: src,
        maxWidth: 1024,
        maxHeight: 1024,
        requestFullMetadata: false,
      );
      if (file != null) {
        final bytes = await photo(
          file,
          limit: photoBytes,
          edge: 512,
          square: true,
        );
        if (mounted) setState(() => source = bytes);
      }
    } catch (e) {
      if (mounted) {
        toast(
          context,
          e is UserIssue ? e.message : 'Chưa đọc được ảnh. Hãy thử ảnh khác.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Uint8List> _renderStickerBytes() async {
    final boundary =
        boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary != null) {
      for (final ratio in [1.35, 1.05, 0.85]) {
        final image = await boundary.toImage(pixelRatio: ratio);
        try {
          final byteData = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (byteData != null) {
            final png = byteData.buffer.asUint8List();
            if (png.length <= stickerBytes) return png;
          }
        } finally {
          image.dispose();
        }
      }
    }
    return compressImage(source!, stickerBytes, 320, square: true);
  }

  Future<void> _save() async {
    if (source == null || busy) return;
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final data = await _renderStickerBytes();
      if (!mounted) return;
      final id = await read(context).addSticker(data, caption.text.trim());
      if (mounted) {
        toast(context, 'Đã thêm nhãn dán vào kho chung 12A3.');
        Navigator.pop(context, 'custom:$id');
      }
    } catch (e) {
      if (mounted) toast(context, explain(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _stickerCanvas() {
    final st = _styles[styleIdx];
    final label = caption.text.trim().toUpperCase();
    final BorderRadius br = switch (cropShape) {
      _StickerShape.rounded => BorderRadius.circular(34),
      _StickerShape.circle => BorderRadius.circular(999),
      _StickerShape.square => BorderRadius.circular(10),
    };
    return RepaintBoundary(
      key: boundaryKey,
      child: SizedBox.square(
        dimension: 204,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: whiteBorder ? Colors.white : Colors.transparent,
                  borderRadius: br,
                  boxShadow: whiteBorder
                      ? const [
                          BoxShadow(
                            color: Color(0x28101d38),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ]
                      : null,
                ),
                padding: EdgeInsets.all(whiteBorder ? 7 : 0),
                child: ClipRRect(
                  borderRadius: cropShape == _StickerShape.circle
                      ? BorderRadius.circular(999)
                      : cropShape == _StickerShape.rounded
                      ? BorderRadius.circular(27)
                      : BorderRadius.circular(6),
                  child: Image.memory(
                    source!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
              ),
              if (label.isNotEmpty)
                Align(
                  alignment: const Alignment(0, .94),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Stack(
                      children: [
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ts(20, w: 800, h: 1.08).copyWith(
                            foreground: Paint()
                              ..style = PaintingStyle.stroke
                              ..strokeWidth = 6
                              ..strokeJoin = StrokeJoin.round
                              ..color = st.$2,
                          ),
                        ),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ts(20, w: 800, color: st.$1, h: 1.08),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Tạo nhãn dán từ ảnh', style: ts(20, w: 800)),
            gap(4),
            Text(
              'Nhãn dán tạo xong sẽ lưu vào kho chung để cả lớp 12A3 cùng dùng.',
              style: ts(13, color: muted),
            ),
            gap(16),
            if (source == null) ...[
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy ? null : () => _pick(ImageSource.gallery),
                      icon: const Icon(LucideIcons.images, size: 18),
                      label: const Text('Chọn từ ảnh'),
                    ),
                  ),
                  gap(10),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: busy ? null : () => _pick(ImageSource.camera),
                      style: FilledButton.styleFrom(
                        backgroundColor: pale,
                        foregroundColor: blue,
                      ),
                      icon: const Icon(LucideIcons.camera, size: 18),
                      label: const Text('Chụp mới'),
                    ),
                  ),
                ],
              ),
              gap(12),
            ] else ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: paper,
                    borderRadius: radius(22),
                    border: Border.all(color: hair),
                  ),
                  child: _stickerCanvas(),
                ),
              ),
              gap(14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('Bo tròn'),
                    selected: cropShape == _StickerShape.rounded,
                    onSelected: (_) =>
                        setState(() => cropShape = _StickerShape.rounded),
                  ),
                  ChoiceChip(
                    label: const Text('Hình tròn'),
                    selected: cropShape == _StickerShape.circle,
                    onSelected: (_) =>
                        setState(() => cropShape = _StickerShape.circle),
                  ),
                  ChoiceChip(
                    label: const Text('Vuông'),
                    selected: cropShape == _StickerShape.square,
                    onSelected: (_) =>
                        setState(() => cropShape = _StickerShape.square),
                  ),
                  FilterChip(
                    label: const Text('Viền trắng'),
                    selected: whiteBorder,
                    onSelected: (v) => setState(() => whiteBorder = v),
                  ),
                ],
              ),
              gap(12),
              TextField(
                controller: caption,
                maxLength: 24,
                enabled: !busy,
                onChanged: (_) => setState(() {}),
                decoration: field(
                  'Thêm chữ ngắn trên nhãn dán (tùy chọn)',
                  LucideIcons.type,
                ).copyWith(counterText: ''),
              ),
              if (caption.text.trim().isNotEmpty) ...[
                gap(8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (var i = 0; i < _styles.length; i++)
                      ChoiceChip(
                        label: Text(_styles[i].$3),
                        selected: styleIdx == i,
                        onSelected: (_) => setState(() => styleIdx = i),
                      ),
                  ],
                ),
              ],
              gap(16),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: busy ? null : () => _pick(ImageSource.gallery),
                    child: const Text('Đổi ảnh'),
                  ),
                  gap(10),
                  Expanded(
                    child: FilledButton(
                      onPressed: busy ? null : _save,
                      child: busy
                          ? const Busy(color: Colors.white)
                          : const Text('Lưu và gửi ngay'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
