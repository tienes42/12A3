import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:image_picker/image_picker.dart' show ImagePicker, ImageSource;

import 'profile.dart';
import 'compose.dart';
import 'core.dart';
import 'design.dart';
import 'library.dart';
import 'moment_review.dart';
import 'notices.dart';
import 'photos.dart';
import 'platform_media.dart';

const cameraBackground = Color(0xff070c18);
const _tray = Color(0xff1c2333);

/// Opened only inside the authenticated navigator, after a live membership check.
class CameraPage extends StatelessWidget {
  const CameraPage({super.key, required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final store = of(context);
    return MomentCamera(
      active: active,
      onCreate: () => createMenu(context),
      onMembers: () => push(context, const DirectoryPage()),
      onAlerts: () => push(context, const NotificationsPage()),
      alerts: store.newAlerts,
      albumCover: store.albumCover,
      onAlbum: () => push(context, const Album()),
      onReview: (bytes) => push<bool>(
        context,
        MomentReview(
          bytes: bytes,
          publish: (text) async {
            await store.publish(text: text, kind: 'moment', photos: [bytes]);
          },
        ),
        full: true,
      ),
    );
  }
}

class MomentCamera extends StatefulWidget {
  const MomentCamera({
    super.key,
    required this.active,
    required this.onReview,
    required this.onAlbum,
    required this.onMembers,
    required this.onCreate,
    required this.onAlerts,
    required this.alerts,
    this.albumCover,
    this.findCameras = availableCameras,
  });
  final bool active, alerts;
  final Uint8List? albumCover;
  final Future<bool?> Function(Uint8List) onReview;
  final VoidCallback onAlbum, onMembers, onCreate, onAlerts;
  final Future<List<CameraDescription>> Function() findCameras;
  @override
  State<MomentCamera> createState() => _MomentCameraState();
}

class _MomentCameraState extends State<MomentCamera>
    with WidgetsBindingObserver {
  CameraController? _lens;
  List<CameraDescription> _devices = [];
  CameraLensDirection _direction = CameraLensDirection.back;
  Future<void> _queue = Future.value();
  bool _foreground = true, _busy = false, _flash = false, _delay = false;
  int _seconds = 0, _timerId = 0;
  String? _issue;
  bool _denied = false;
  double _zoom = 1, _maxZoom = 1;
  bool get _visible => mounted && widget.active && _foreground;
  bool get _wanted => _visible && !_busy && _issue == null;
  bool get _ready => _wanted && _lens != null && _seconds == 0;
  bool get _canFlip => _devices.any((c) => c.lensDirection != _direction);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didUpdateWidget(MomentCamera old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timerId++;
    _queue = _queue.then((_) => _release());
    super.dispose();
  }

  // A permission sheet can generate multiple lifecycle events during initialize.
  // Never open the next lens until the previous controller is fully released.
  Future<void> _sync() {
    if (!_wanted) {
      _timerId++;
      _seconds = 0;
    }
    return _queue = _queue.then((_) => _reconcile());
  }

  Future<void> _close(CameraController? c) async {
    if (c == null) return;
    c.removeListener(_checkCamera);
    try {
      await c.dispose();
    } catch (_) {
      /* Already disconnected. */
    }
  }

  Future<void> _release() async {
    final previous = _lens;
    _lens = null;
    _flash = false;
    _zoom = _maxZoom = 1;
    if (mounted && previous != null) setState(() {});
    await _close(previous);
  }

  void _checkCamera() {
    if (mounted && _lens?.value.hasError == true && _issue == null) {
      setState(() => _issue = 'Camera đã ngắt kết nối.');
      _sync();
    }
  }

  Future<void> _reconcile() async {
    if (!_wanted || _lens?.description.lensDirection != _direction) {
      await _release();
    }
    if (!_wanted || _lens != null) return;
    CameraController? opening;
    try {
      if (_devices.isEmpty) {
        _devices = await widget.findCameras().timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw const UserIssue(
            'Camera phản hồi chậm. Hãy thử lại hoặc chọn ảnh từ thư viện.',
          ),
        );
      }
      if (!_wanted) return;
      if (_devices.isEmpty) throw const UserIssue('Thiết bị chưa có camera.');
      final device = _devices.firstWhere(
        (c) => c.lensDirection == _direction,
        orElse: () => _devices.first,
      );
      _direction = device.lensDirection;
      opening = CameraController(
        device,
        ResolutionPreset.veryHigh,
        enableAudio: false,
      );
      await opening.initialize();
      if (!_wanted) return;
      if (!kIsWeb) {
        try {
          await opening.setFlashMode(FlashMode.off);
        } catch (_) {
          /* No flash. */
        }
        try {
          _maxZoom = await opening.getMaxZoomLevel();
        } catch (_) {
          /* Fixed zoom. */
        }
      }
      if (!_wanted) return;
      _lens = opening..addListener(_checkCamera);
      opening = null;
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      final code = switch (e) {
        CameraException() => e.code,
        PlatformException() => e.code,
        _ => '',
      };
      setState(() {
        _denied =
            code.toLowerCase().contains('denied') ||
            code.contains('Restricted');
        _issue = _denied
            ? 'Cho phép A3 dùng camera trong Cài đặt, rồi thử lại.'
            : e is UserIssue
            ? e.message
            : 'Chưa mở được camera. Hãy thử lại hoặc chọn ảnh có sẵn.';
      });
    } finally {
      await _close(opening);
    }
  }

  void _retry() {
    setState(() {
      _devices = [];
      _issue = null;
      _denied = false;
    });
    _sync();
  }

  void _flip() {
    if (!_ready || !_canFlip) return;
    final next = _devices.firstWhere((c) => c.lensDirection != _direction);
    _direction = next.lensDirection;
    _sync();
  }

  Future<void> _toggleFlash() async {
    if (!_ready) return;
    final c = _lens!, value = !_flash;
    try {
      await c.setFlashMode(value ? FlashMode.always : FlashMode.off);
      if (mounted && _lens == c) setState(() => _flash = value);
    } catch (_) {
      if (mounted && _lens == c) {
        toast(context, 'Camera này không hỗ trợ đèn flash.');
      }
    }
  }

  Future<void> _toggleZoom() async {
    if (!_ready) return;
    final c = _lens!, zoom = _zoom == 1 ? 2.0 : 1.0;
    try {
      await c.setZoomLevel(zoom);
      if (mounted && _lens == c) setState(() => _zoom = zoom);
    } catch (_) {
      if (mounted && _lens == c) toast(context, 'Không thể đổi mức thu phóng.');
    }
  }

  Future<void> _capture({bool gallery = false, bool system = false}) async {
    final picker = gallery || system;
    if (!_visible || _busy || _seconds > 0 || (!picker && !_ready)) return;
    final c = _lens;
    if (_delay && !picker) {
      final timer = ++_timerId;
      for (int i = 3; i > 0; i--) {
        setState(() => _seconds = i);
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!_wanted || _timerId != timer || _lens != c) return;
      }
    }
    setState(() {
      _seconds = 0;
      _busy = true;
    });
    XFile? capture;
    try {
      if (picker) {
        unawaited(_sync());
        capture = await ImagePicker().pickImage(
          source: system ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1920,
          maxHeight: 1920,
          requestFullMetadata: false,
        );
      } else {
        unawaited(HapticFeedback.lightImpact());
        capture = await c!.takePicture();
        unawaited(_sync());
      }
      if (capture == null || !mounted || !widget.active) return;
      final jpeg = await photo(
        capture,
        square: true,
        mirror: !picker && !kIsWeb && _direction == CameraLensDirection.front,
      );
      if (!mounted || !widget.active) return;
      final sent = await widget.onReview(jpeg);
      if (mounted && sent == true) {
        toast(context, 'Đã gửi khoảnh khắc cho 12A3.');
      }
    } catch (e) {
      if (mounted && widget.active) {
        toast(
          context,
          e is UserIssue
              ? e.message
              : gallery
              ? 'Không đọc được ảnh. Hãy thử ảnh khác.'
              : 'Chưa chụp được ảnh. Thử lại nhé.',
        );
      }
    } finally {
      if ((!gallery || kIsWeb) && capture != null) {
        await discardCapture(capture);
      }
      if (mounted) {
        setState(() => _busy = false);
        _sync();
      }
    }
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        RoundButton(
          LucideIcons.plus,
          'Tạo bài mới',
          widget.onCreate,
          dark: true,
          size: 44,
        ),
        Flexible(
          child: TextButton(
            onPressed: widget.onMembers,
            style: TextButton.styleFrom(
              backgroundColor: _tray,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.fromLTRB(7, 5, 14, 5),
              minimumSize: const Size(0, 46),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Logo(36),
                gap(9),
                Flexible(
                  child: Text(
                    'Lớp 12A3',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(15.5, w: 800, color: Colors.white),
                  ),
                ),
                gap(7),
                const Icon(
                  LucideIcons.chevron_down,
                  size: 16,
                  color: Colors.white70,
                ),
              ],
            ),
          ),
        ),
        RoundButton(
          LucideIcons.bell,
          'Thông báo',
          widget.onAlerts,
          dot: widget.alerts,
          dark: true,
          size: 44,
        ),
      ],
    ),
  );

  Widget _fallback() => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff202c45), Color(0xff131a29)],
      ),
    ),
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(19),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _denied ? LucideIcons.lock_keyhole : LucideIcons.camera_off,
              color: yellow,
              size: 36,
            ),
            gap(16),
            Text(
              _denied ? 'Cần quyền camera' : 'Camera chưa sẵn sàng',
              style: ts(17, w: 800, color: Colors.white),
              textAlign: TextAlign.center,
            ),
            gap(6),
            Text(
              _issue!,
              style: ts(13, color: Colors.white70, h: 1.55),
              textAlign: TextAlign.center,
            ),
            gap(15),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 9,
              runSpacing: 8,
              children: [
                if (kIsWeb)
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _capture(system: true),
                    icon: const Icon(LucideIcons.camera, size: 17),
                    label: const Text('Chụp ảnh'),
                    style: FilledButton.styleFrom(
                      backgroundColor: yellow,
                      foregroundColor: ink,
                    ),
                  ),
                OutlinedButton(
                  onPressed: _retry,
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.white30),
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Thử lại'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _preview(CameraController c) => ValueListenableBuilder<CameraValue>(
    valueListenable: c,
    builder: (_, value, child) {
      final size = value.previewSize!;
      final sideways =
          value.deviceOrientation == DeviceOrientation.landscapeLeft ||
          value.deviceOrientation == DeviceOrientation.landscapeRight;
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: sideways ? size.width : size.height,
          height: sideways ? size.height : size.width,
          child: child,
        ),
      );
    },
    child: IgnorePointer(child: CameraPreview(c)),
  );

  Widget _control(IconData icon, String label, VoidCallback tap, bool on) =>
      IconButton(
        tooltip: label,
        onPressed: _ready ? tap : null,
        iconSize: 23,
        style: IconButton.styleFrom(
          backgroundColor: Colors.black45,
          foregroundColor: on ? yellow : Colors.white,
          disabledForegroundColor: Colors.white54,
        ),
        icon: Icon(icon),
      );

  Widget _albumIcon() {
    final bytes = widget.albumCover;
    if (bytes == null) {
      return const Icon(LucideIcons.images, size: 21, color: yellow);
    }
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 35,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.rotate(
              angle: -.24,
              child: Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: yellow,
                  borderRadius: radius(9),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: Transform.rotate(
                angle: .09,
                child: Container(
                  width: 31,
                  height: 31,
                  padding: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: radius(9),
                  ),
                  child: ClipRRect(
                    borderRadius: radius(8),
                    child: PhotoView(bytes, key: const ValueKey('albumCover')),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _finder(double side) {
    final c = _lens;
    return GestureDetector(
      onDoubleTap: _canFlip && _ready ? _flip : null,
      onVerticalDragEnd: (d) {
        if ((d.primaryVelocity ?? 0) < -180 && !_busy) widget.onAlbum();
      },
      child: ClipRRect(
        borderRadius: radius(math.min(40, side * .11)),
        child: SizedBox.square(
          dimension: side,
          child: ColoredBox(
            color: _tray,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_issue != null && !_busy)
                  _fallback()
                else if (c != null && !_busy && _visible) ...[
                  _preview(c),
                  Positioned(
                    left: 13,
                    top: 13,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!kIsWeb && _direction != CameraLensDirection.front)
                          _control(
                            _flash
                                ? CupertinoIcons.bolt_fill
                                : CupertinoIcons.bolt_slash_fill,
                            _flash ? 'Tắt đèn flash' : 'Bật đèn flash',
                            _toggleFlash,
                            _flash,
                          ),
                      ],
                    ),
                  ),
                  Positioned(
                    right: 13,
                    top: 13,
                    child: _control(
                      _delay ? CupertinoIcons.timer_fill : CupertinoIcons.timer,
                      _delay ? 'Tắt hẹn giờ' : 'Hẹn giờ 3 giây',
                      () => setState(() => _delay = !_delay),
                      _delay,
                    ),
                  ),
                  if (_maxZoom >= 2)
                    Positioned(
                      bottom: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: TextButton(
                          onPressed: _ready ? _toggleZoom : null,
                          style: TextButton.styleFrom(
                            shape: const CircleBorder(),
                            backgroundColor: Colors.black45,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size.square(43),
                          ),
                          child: Text(
                            '${_zoom.toInt()}×',
                            style: ts(14, w: 700, color: yellow),
                          ),
                        ),
                      ),
                    ),
                  if (_seconds > 0)
                    ColoredBox(
                      color: Colors.black26,
                      child: Center(
                        child: Text(
                          '$_seconds',
                          style: ts(86, w: 800, color: Colors.white),
                        ),
                      ),
                    ),
                ] else
                  const Busy(color: yellow, size: 29),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buttons(double size) {
    final timer = _seconds > 0;
    final canPick = !_busy && !timer;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Chọn ảnh từ thư viện',
          onPressed: canPick ? () => _capture(gallery: true) : null,
          icon: const Icon(CupertinoIcons.photo_on_rectangle, size: 32),
          color: Colors.white,
          disabledColor: Colors.white30,
        ),
        SizedBox(width: size * .67),
        Semantics(
          button: true,
          label: timer ? 'Hủy hẹn giờ' : 'Chụp ảnh',
          enabled: _ready || timer,
          child: GestureDetector(
            key: const ValueKey('shutter'),
            onTap: timer
                ? () => setState(() {
                    _timerId++;
                    _seconds = 0;
                  })
                : _ready
                ? _capture
                : null,
            child: AnimatedOpacity(
              opacity: _ready || timer ? 1 : .4,
              duration: const Duration(milliseconds: 180),
              child: Container(
                width: size,
                height: size,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: yellow, width: 4),
                ),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: timer ? const Icon(LucideIcons.x, size: 32) : null,
                ),
              ),
            ),
          ),
        ),
        SizedBox(width: size * .67),
        IconButton(
          tooltip: 'Đổi camera',
          onPressed: _canFlip && _ready ? _flip : null,
          icon: const Icon(CupertinoIcons.camera_rotate, size: 36),
          color: Colors.white,
          disabledColor: Colors.white30,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Material(
      color: cameraBackground,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, c) {
            final short = c.maxHeight < 580;
            final shutter = math.min(c.maxWidth * .26, short ? 75.0 : 91.0);
            final side = math.min(
              c.maxWidth - 24,
              math.max(224.0, c.maxHeight - shutter - 154),
            );
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: _header(),
                    ),
                    _finder(side),
                    Padding(
                      padding: const EdgeInsets.only(top: 14, bottom: 4),
                      child: _buttons(shutter),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextButton(
                        onPressed: _busy ? null : widget.onAlbum,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 51),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _albumIcon(),
                            gap(11),
                            Flexible(
                              child: Text(
                                'Ảnh chung',
                                style: ts(15, w: 700, color: Colors.white),
                              ),
                            ),
                            gap(8),
                            const Icon(
                              LucideIcons.chevron_up,
                              size: 17,
                              color: Colors.white60,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}
