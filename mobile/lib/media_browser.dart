import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;
import 'package:video_player/video_player.dart';

import 'core.dart';
import 'music_model.dart';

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

@JS('a3MovToMp4')
external JSPromise<JSUint8Array> _movToMp4(JSUint8Array data);

Future<(Uint8List, Uint8List?, int)> encodeClip(XFile picked) async {
  try {
    final name = picked.name.toLowerCase();
    final mov = name.endsWith('.mov');
    if (await picked.length() > maxClipBytes ||
        !(mov || name.endsWith('.mp4'))) {
      throw const UserIssue(
        'Chọn clip MP4 hoặc MOV tối đa 4,5 MiB và 30 giây.',
      );
    }
    var data = await picked.readAsBytes();
    if (mov) {
      try {
        data = (await _movToMp4(data.toJS).toDart).toDart;
      } catch (_) {
        throw const UserIssue(
          'Chưa chuyển được MOV này. Hãy thử clip MP4 dùng hình H.264 và tiếng AAC.',
        );
      }
      if (data.length > maxClipBytes) {
        throw const UserIssue(
          'Clip sau khi chuyển vượt 4,5 MiB. Hãy chọn đoạn ngắn hơn.',
        );
      }
    }
    // Verify playback with the exact MP4 bytes and MIME type used by the feed.
    final (ctrl, release) = await playerFor(data);
    try {
      try {
        await ctrl.initialize().timeout(const Duration(seconds: 20));
      } catch (_) {
        throw const UserIssue(
          'Trình duyệt chưa phát được clip này. Thử MP4 dùng hình H.264 và tiếng AAC hoặc mở trên thiết bị khác.',
        );
      }
      final ms = ctrl.value.duration.inMilliseconds;
      if (ms <= 0 || ms > maxClipSeconds * 1000 + 400) {
        throw const UserIssue('Clip dài tối đa 30 giây.');
      }
      return (data, null, ms);
    } finally {
      try {
        await ctrl.dispose();
      } finally {
        await release();
      }
    }
  } finally {
    await discardCapture(picked);
  }
}

@JS('a3InspectMusic')
external JSPromise<JSNumber> _inspect(JSUint8Array data);
@JS('a3MixClip')
external JSPromise<JSUint8Array> _mix(
  JSUint8Array video,
  JSUint8Array music,
  int start,
  double original,
  double bed,
);

Future<MusicTrack?> pickMusic() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Nhạc',
        extensions: audioExtensions,
        mimeTypes: ['audio/mpeg', 'audio/mp4', 'audio/aac', 'audio/wav'],
      ),
    ],
  );
  if (file == null) return null;
  try {
    final ext = musicExtension(file.name);
    if (await file.length() > maxMusicBytes) throw tooLargeMusic;
    final data = await file.readAsBytes();
    final ms = await _inspect(data.toJS).toDart;
    return MusicTrack(file.name, ext, data, ms.toDartInt);
  } finally {
    await discardCapture(file);
  }
}

Future<Uint8List> mixClip(Uint8List video, MixSettings settings) async {
  final result = await _mix(
    video.toJS,
    settings.track.bytes.toJS,
    settings.startMs,
    settings.original,
    settings.bed,
  ).toDart;
  return checkedMix(result.toDart);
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
