import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';

Future<(Uint8List, Uint8List?)> encodeClip(XFile picked) async {
  if (await picked.length() > maxClipBytes ||
      !picked.name.toLowerCase().endsWith('.mp4')) {
    throw const UserIssue(
      'Bản xem thử nhận tệp MP4 dưới 4,5 MiB. Ứng dụng điện thoại tự nén video.',
    );
  }
  final ctrl = VideoPlayerController.networkUrl(Uri.parse(picked.path));
  try {
    await ctrl.initialize();
    if (ctrl.value.duration.inMilliseconds > 30400) {
      throw const UserIssue('Clip dài tối đa 30 giây.');
    }
  } finally {
    await ctrl.dispose();
  }
  return (await picked.readAsBytes(), null);
}

Future<(VideoPlayerController, Future<void> Function())> playerFor(
  Uint8List bytes,
) async {
  final url = web.URL.createObjectURL(
    web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: 'video/mp4')),
  );
  return (
    VideoPlayerController.networkUrl(Uri.parse(url)),
    () async {
      web.URL.revokeObjectURL(url);
    },
  );
}

Future<void> discardCapture(XFile capture) async {
  if (capture.path.startsWith('blob:')) web.URL.revokeObjectURL(capture.path);
}

Future<void> purgeClips() async {}
