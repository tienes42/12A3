import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:v_video_compressor/v_video_compressor.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';
import 'music_model.dart';

bool get installedWebApp => false;
bool get appleBrowser => false;
bool get appleInAppBrowser => false;

Future<(Uint8List, Uint8List?, int)> encodeClip(XFile picked) async {
  VVideoCompressor.configureLogging(VVideoLogConfig.disabled());
  final codec = VVideoCompressor();
  final info = await codec.getVideoInfo(picked.path);
  if (info == null || info.durationMillis <= 0) {
    throw const UserIssue(
      'Không đọc được clip này. Thử chọn tệp MP4 khác nhé.',
    );
  }
  if (info.durationMillis > (maxClipSeconds * 1000 + 400)) {
    throw const UserIssue('Hãy cắt clip còn tối đa 30 giây trước khi đăng.');
  }
  String? output;
  String? cover;
  try {
    final result = await codec.compressVideo(
      picked.path,
      const VVideoCompressionConfig.low(
        copyMetadata: false,
        includeMetadata: false,
        fallbackToOriginalIfNotSmaller: false,
        advanced: VVideoAdvancedConfig(
          videoBitrate: 850000,
          audioBitrate: 72000,
          videoCodec: VVideoCodec.h264,
        ),
      ),
    );
    if (result == null || result.usedOriginalFile) {
      throw const UserIssue('Chưa nén được video. Hãy chọn một clip ngắn hơn.');
    }
    output = result.compressedFilePath;
    final file = File(output);
    if (await file.length() > maxClipBytes) {
      throw const UserIssue(
        'Clip sau nén vượt 4,5 MiB. Hãy chọn đoạn ngắn hơn.',
      );
    }
    Uint8List? thumb;
    try {
      cover = (await codec.getVideoThumbnail(
        output,
        const VVideoThumbnailConfig(maxWidth: 270, maxHeight: 360, quality: 72),
      ))?.thumbnailPath;
      if (cover != null) thumb = await File(cover).readAsBytes();
    } catch (_) {
      /* The video can also play without a cover. */
    }
    return (await file.readAsBytes(), thumb, info.durationMillis);
  } finally {
    for (final path in [output, cover]) {
      if (path != null && path != picked.path) {
        try {
          await File(path).delete();
        } on FileSystemException {
          /* OS-managed temp storage. */
        }
      }
    }
  }
}

const _channel = MethodChannel('com.tienes.lop12a3/music');

Future<T> _withMusic<T>(
  Uint8List data,
  String extension,
  Future<T> Function(Directory, File) work,
) async {
  final dir = await (await getTemporaryDirectory()).createTemp('a3-clip-');
  try {
    final music = await File('${dir.path}/audio.$extension').writeAsBytes(data);
    return await work(dir, music);
  } finally {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // The cache is also purged on logout and on the next launch.
    }
  }
}

Future<MusicTrack?> pickMusic() async {
  final String name;
  final Uint8List data;
  if (Platform.isAndroid) {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('pick');
      if (result == null) return null;
      name = result['name'] as String;
      data = result['data'] as Uint8List;
    } on PlatformException catch (e) {
      if (e.code == 'size') throw tooLargeMusic;
      rethrow;
    }
  } else {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Nhạc',
          extensions: audioExtensions,
          uniformTypeIdentifiers: ['public.audio'],
        ),
      ],
    );
    if (file == null) return null;
    name = file.name;
    if (await file.length() > maxMusicBytes) throw tooLargeMusic;
    data = await file.readAsBytes();
  }
  final ext = musicExtension(name);
  final ms = await _withMusic(
    data,
    ext,
    (_, music) => _channel.invokeMethod<int>('inspect', {'path': music.path}),
  );
  return MusicTrack(name, ext, data, ms ?? 0);
}

// A route can close while its export still owns the device encoder. A new
// editor waits for that file to be released, including after an export error.
Future<void> _encoderIdle = Future.value();
Future<Uint8List> mixClip(Uint8List video, MixSettings settings) {
  final task = _encoderIdle.then((_) => _export(video, settings));
  _encoderIdle = task.then<void>((_) {}, onError: (Object _) {});
  return task;
}

Future<Uint8List> _export(Uint8List video, MixSettings settings) => _withMusic(
  settings.track.bytes,
  settings.track.extension,
  (dir, music) async {
    final input = await File('${dir.path}/video.mp4').writeAsBytes(video);
    await _channel.invokeMethod<void>('mix', {
      'video': input.path,
      'music': music.path,
      'startMs': settings.startMs,
      'original': settings.original,
      'bed': settings.bed,
    });
    final output = File('${dir.path}/mix.mp4');
    if (await output.length() > maxClipBytes) {
      throw const UserIssue(
        'Clip ghép nhạc vượt 4,5 MiB. Hãy chọn clip ngắn hơn hoặc bỏ nhạc.',
      );
    }
    return checkedMix(await output.readAsBytes());
  },
);

Future<(VideoPlayerController, Future<void> Function())> playerFor(
  Uint8List bytes,
) async {
  final cache = await getTemporaryDirectory();
  final folder = await cache.createTemp('a3-clip-');
  final file = File('${folder.path}/play.mp4');
  try {
    await file.writeAsBytes(bytes);
  } catch (_) {
    await folder.delete(recursive: true);
    rethrow;
  }
  return (
    VideoPlayerController.file(file),
    () async {
      if (await folder.exists()) await folder.delete(recursive: true);
    },
  );
}

/// Only for a new temporary file created by CameraController.takePicture.
Future<void> discardCapture(XFile capture) async {
  try {
    await File(capture.path).delete();
  } on FileSystemException {
    // The OS can collect the temporary file before us.
  }
}

Future<void> purgeClips() async {
  final cache = await getTemporaryDirectory();
  await for (final item in cache.list(followLinks: false)) {
    if (item is Directory &&
        item.uri.pathSegments
            .where((s) => s.isNotEmpty)
            .last
            .startsWith('a3-clip-')) {
      try {
        await item.delete(recursive: true);
      } on FileSystemException {
        /* Already removed. */
      }
    }
  }
}
