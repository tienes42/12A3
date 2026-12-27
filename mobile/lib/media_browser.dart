import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';

@JS('navigator.standalone')
external bool? get _appleStandalone;

bool get installedWebApp =>
    web.window.matchMedia('(display-mode: standalone)').matches ||
    _appleStandalone == true;

bool get appleBrowser {
  final nav = web.window.navigator;
  return RegExp('iPad|iPhone|iPod').hasMatch(nav.userAgent) ||
      (nav.userAgent.contains('Macintosh') && nav.maxTouchPoints > 1);
}

bool get appleInAppBrowser {
  if (!appleBrowser || installedWebApp) return false;
  final ua = web.window.navigator.userAgent;
  return RegExp(
        r'Zalo|FBAN|FBAV|FBIOS|Messenger|Instagram|Line/|TikTok|CriOS|FxiOS|EdgiOS|OPiOS',
        caseSensitive: false,
      ).hasMatch(ua) ||
      !ua.contains('Safari');
}

Future<(Uint8List, Uint8List?)> encodeClip(XFile picked) async {
  if (await picked.length() > maxClipBytes ||
      !picked.name.toLowerCase().endsWith('.mp4')) {
    throw const UserIssue(
      'Trên trình duyệt, chọn clip MP4 tối đa 4,5 MiB và 30 giây.',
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
