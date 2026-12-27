import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'core.dart';

Future<Uint8List> photo(
  XFile input, {
  int limit = photoBytes,
  int edge = 1600,
  bool square = false,
  bool mirror = false,
}) async {
  if (await input.length() > 25 * 1024 * 1024) {
    throw const UserIssue('Vui lòng chọn ảnh nhỏ hơn 25 MB.');
  }
  return compressImage(
    await input.readAsBytes(),
    limit,
    edge,
    square: square,
    mirror: mirror,
  );
}

Future<Uint8List> compressImage(
  Uint8List input,
  int limit,
  int edge, {
  bool square = false,
  bool mirror = false,
}) => compute(_jpeg, (input, limit, edge, square, mirror));
Uint8List _jpeg((Uint8List, int, int, bool, bool) args) {
  final (input, limit, edge, square, mirror) = args;
  final decoder = img.findDecoderForData(input);
  final info = decoder?.startDecode(input);
  if (info == null ||
      info.width * info.height > 24000000 ||
      info.width < 2 ||
      info.height < 2) {
    throw const UserIssue('Chọn ảnh JPEG, PNG hoặc WebP dưới 24 megapixel.');
  }
  final frame = decoder!.decodeFrame(0);
  if (frame == null) throw const UserIssue('Không đọc được ảnh này.');
  var source = img.bakeOrientation(frame);
  // Match the centred square viewfinder, after applying sensor orientation.
  if (square) {
    final side = source.width < source.height ? source.width : source.height;
    source = img.copyCrop(
      source,
      x: (source.width - side) ~/ 2,
      y: (source.height - side) ~/ 2,
      width: side,
      height: side,
    );
  }
  if (mirror) img.flipHorizontal(source);
  // Drop EXIF (including GPS), ICC data and text metadata before encoding.
  source.exif = img.ExifData();
  source.iccProfile = null;
  source.textData = null;
  int longest = source.width > source.height ? source.width : source.height;
  int target = longest > edge ? edge : longest;
  for (int i = 0; i < 7; i++) {
    final out = target < longest
        ? img.copyResize(
            source,
            width: source.width >= source.height ? target : null,
            height: source.height > source.width ? target : null,
            interpolation: img.Interpolation.linear,
          )
        : source;
    final bytes = img.encodeJpg(out, quality: (86 - i * 5).clamp(55, 90));
    if (bytes.length <= limit) return bytes;
    target = (target * .8).round().clamp(1, target);
  }
  throw const UserIssue('Ảnh còn quá lớn sau khi nén. Hãy thử ảnh khác.');
}
