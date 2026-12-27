import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('com.tienes.lop12a3/notify');

class DeviceOpenRequest {
  const DeviceOpenRequest({this.roomId, this.peerId, this.postId});
  final String? roomId, peerId, postId;
}

class DeviceNotifier {
  static final _opens = StreamController<DeviceOpenRequest>.broadcast();
  static bool _ready = false;

  static Stream<DeviceOpenRequest> get onOpen => _opens.stream;

  static bool get supportsAndroidBubbles => !kIsWeb && Platform.isAndroid;
  static bool get supportsSystemAlerts => !kIsWeb && Platform.isAndroid;

  static Future<void> init() async {
    if (!supportsSystemAlerts || _ready) return;
    _ready = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openTarget' && call.arguments is Map) {
        final m = Map<Object?, Object?>.from(call.arguments as Map);
        _opens.add(
          DeviceOpenRequest(
            roomId: m['roomId'] as String?,
            peerId: m['peerId'] as String?,
            postId: m['postId'] as String?,
          ),
        );
      }
    });
    try {
      final initial = await _channel.invokeMethod<Map<Object?, Object?>>(
        'takeInitialTarget',
      );
      if (initial != null) {
        _opens.add(
          DeviceOpenRequest(
            roomId: initial['roomId'] as String?,
            peerId: initial['peerId'] as String?,
            postId: initial['postId'] as String?,
          ),
        );
      }
    } catch (e) {
      debugPrint('DeviceNotifier.init skipped: $e');
    }
  }

  static Future<bool> requestPermission() async {
    if (!supportsSystemAlerts) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (e) {
      debugPrint('DeviceNotifier.requestPermission failed: $e');
      return false;
    }
  }

  static Future<bool> hasPermission() async {
    if (!supportsSystemAlerts) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } catch (e) {
      debugPrint('DeviceNotifier.hasPermission failed: $e');
      return false;
    }
  }

  static Future<void> openBubbleSettings() async {
    if (!supportsAndroidBubbles) return;
    try {
      await _channel.invokeMethod<void>('openBubbleSettings');
    } catch (e) {
      debugPrint('DeviceNotifier.openBubbleSettings failed: $e');
    }
  }

  static Future<void> showChat({
    required String roomId,
    required String? peerId,
    required String title,
    required String sender,
    required String body,
    required bool bubble,
    bool autoExpand = false,
    Uint8List? avatar,
  }) async {
    if (!supportsSystemAlerts) return;
    try {
      await _channel.invokeMethod<void>('showChat', {
        'roomId': roomId,
        'peerId': peerId ?? '',
        'title': title,
        'sender': sender,
        'body': body,
        'bubble': bubble,
        'autoExpand': autoExpand,
        'avatar': avatar,
      });
    } catch (e) {
      debugPrint('DeviceNotifier.showChat failed: $e');
    }
  }

  static Future<void> showAlert({
    required String id,
    required String title,
    required String body,
    String? postId,
  }) async {
    if (!supportsSystemAlerts) return;
    try {
      await _channel.invokeMethod<void>('showAlert', {
        'id': id,
        'title': title,
        'body': body,
        'postId': postId ?? '',
      });
    } catch (e) {
      debugPrint('DeviceNotifier.showAlert failed: $e');
    }
  }
}
