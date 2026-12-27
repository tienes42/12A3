import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:v_video_compressor/v_video_compressor.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';

bool get installedWebApp => false;
bool get appleBrowser => false;
bool get appleInAppBrowser => false;

Future<(Uint8List, Uint8List?)> encodeClip(XFile picked) async {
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
    return (await file.readAsBytes(), thumb);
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
