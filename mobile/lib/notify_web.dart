import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

class DeviceOpenRequest {
  const DeviceOpenRequest({this.roomId, this.peerId, this.postId});
  final String? roomId, peerId, postId;
}

@JS('Notification')
external JSAny? get _notificationCtor;

class DeviceNotifier {
  static final _opens = StreamController<DeviceOpenRequest>.broadcast();
  static Stream<DeviceOpenRequest> get onOpen => _opens.stream;

  static bool get supportsAndroidBubbles => false;
  static bool get supportsSystemAlerts => _notificationCtor != null;

  static Future<void> init() async {}

  static Future<bool> hasPermission() async {
    if (!supportsSystemAlerts) return false;
    try {
      return web.Notification.permission == 'granted';
    } catch (e) {
      debugPrint('Web Notification permission read failed: $e');
      return false;
    }
  }

  static Future<bool> requestPermission() async {
    if (!supportsSystemAlerts) return false;
    try {
      final result = await web.Notification.requestPermission().toDart;
      return result.toDart == 'granted';
    } catch (e) {
      debugPrint('Web Notification request failed: $e');
      return false;
    }
  }

  static Future<void> openBubbleSettings() async {}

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
    if (web.Notification.permission != 'granted') return;
    try {
      final note = web.Notification(
        title,
        web.NotificationOptions(
          body: '$sender: $body',
          icon: '/apple-touch-icon.png',
          tag: 'a3-chat-$roomId',
        ),
      );
      note.onclick = ((web.Event _) {
        web.window.focus();
        _opens.add(DeviceOpenRequest(roomId: roomId, peerId: peerId));
      }).toJS;
    } catch (e) {
      debugPrint('Web chat notification failed: $e');
    }
  }

  static Future<void> showAlert({
    required String id,
    required String title,
    required String body,
    String? postId,
  }) async {
    if (!supportsSystemAlerts) return;
    if (web.Notification.permission != 'granted') return;
    try {
      final note = web.Notification(
        title,
        web.NotificationOptions(
          body: body,
          icon: '/apple-touch-icon.png',
          tag: 'a3-alert-$id',
        ),
      );
      note.onclick = ((web.Event _) {
        web.window.focus();
        if (postId != null && postId.isNotEmpty) {
          _opens.add(DeviceOpenRequest(postId: postId));
        }
      }).toJS;
    } catch (e) {
      debugPrint('Web alert notification failed: $e');
    }
  }
}
