import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'updater_model.dart';

class AppUpdater {
  static bool get isAndroidApp => false;

  static Stream<DownloadProgress> get progress => const Stream.empty();

  static Future<ReleaseUpdate?> fetchLatest() async {
    try {
      final url =
          '${Uri.base.origin}/update.json?t=${DateTime.now().millisecondsSinceEpoch}';
      final res = await web.window
          .fetch(url.toJS, web.RequestInit(cache: 'no-store'))
          .toDart;
      if (!res.ok) return null;
      final text = (await res.text().toDart).toDart;
      return parseReleaseUpdate(text);
    } catch (e) {
      debugPrint('Web AppUpdater.fetchLatest failed: $e');
      return null;
    }
  }

  static Future<List<String>> deviceAbis() async => const [];

  static Future<String> downloadAndInstall(ApkArtifact apk) async =>
      'unsupported';

  static Future<String> installCached(ApkArtifact apk) async => 'unsupported';

  static Future<void> reloadWebApp() async {
    try {
      final cacheKeys = await web.window.caches.keys().toDart;
      for (final key in cacheKeys.toDart) {
        await web.window.caches.delete(key.toDart).toDart;
      }
    } catch (e) {
      debugPrint('Web cache clear skipped: $e');
    }
    try {
      final regs = await web.window.navigator.serviceWorker
          .getRegistrations()
          .toDart;
      for (final reg in regs.toDart) {
        await reg.unregister().toDart;
      }
    } catch (e) {
      debugPrint('Web SW unregister skipped: $e');
    }
    web.window.location.reload();
  }
}
