import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'core.dart';
import 'updater_model.dart';

const _method = MethodChannel('com.tienes.lop12a3/updater');
const _events = EventChannel('com.tienes.lop12a3/updater_progress');

class AppUpdater {
  static bool get isAndroidApp => !kIsWeb && Platform.isAndroid;

  static Stream<DownloadProgress> get progress =>
      _events.receiveBroadcastStream().where((e) => e is Map).map((e) {
        final m = Map<Object?, Object?>.from(e as Map);
        return DownloadProgress(
          percent: (m['percent'] as num?)?.toInt() ?? -1,
          downloaded: (m['downloaded'] as num?)?.toInt() ?? 0,
          total: (m['total'] as num?)?.toInt() ?? 0,
        );
      });

  static Future<ReleaseUpdate?> fetchLatest() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final uri = Uri.parse(
        '$updateManifestUrl?t=${DateTime.now().millisecondsSinceEpoch}',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final body = await res.transform(utf8.decoder).join();
      return parseReleaseUpdate(body);
    } catch (e) {
      debugPrint('AppUpdater.fetchLatest failed: $e');
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<String>> deviceAbis() async {
    if (!isAndroidApp) return const [];
    try {
      final info = await _method.invokeMethod<Map<Object?, Object?>>(
        'getDeviceInfo',
      );
      final raw = info?['abis'];
      if (raw is List) return raw.map((e) => e.toString()).toList();
    } catch (e) {
      debugPrint('AppUpdater.deviceAbis failed: $e');
    }
    return const ['arm64-v8a'];
  }

  static Future<String> downloadAndInstall(ApkArtifact apk) async {
    if (!isAndroidApp) return 'unsupported';
    final status = await _method.invokeMethod<String>('downloadAndInstall', {
      'url': apk.url,
      'sha256': apk.sha256,
    });
    return status ?? 'installing';
  }

  static Future<String> installCached(ApkArtifact apk) async {
    if (!isAndroidApp) return 'unsupported';
    final status = await _method.invokeMethod<String>('installCached', {
      'sha256': apk.sha256,
    });
    return status ?? 'missing';
  }

  static Future<void> reloadWebApp() async {}
}
