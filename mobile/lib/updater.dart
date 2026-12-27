import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';
import 'updater_model.dart';
import 'updater_native.dart' if (dart.library.js_interop) 'updater_web.dart';

export 'updater_model.dart';

Future<void> checkAndPromptUpdate(
  BuildContext context, {
  bool manual = false,
}) async {
  if (localHost.isNotEmpty) {
    if (manual && context.mounted) {
      toast(context, 'Đang chạy bản thử cục bộ ($appVersion).');
    }
    return;
  }
  final release = await AppUpdater.fetchLatest();
  if (!context.mounted) return;
  if (release == null) {
    if (manual) {
      toast(context, 'Chưa kiểm tra được bản mới. Hãy kiểm tra mạng nhé.');
    }
    return;
  }
  if (!release.isNewer) {
    if (manual) {
      toast(context, 'Bạn đang dùng A3 phiên bản mới nhất ($appVersion).');
    }
    return;
  }
  ApkArtifact? artifact;
  if (AppUpdater.isAndroidApp) {
    final abis = await AppUpdater.deviceAbis();
    artifact = release.pickFor(abis);
    if (artifact == null) {
      if (manual && context.mounted) {
        toast(context, 'Bản ${release.version} chưa có tệp cài cho máy này.');
      }
      return;
    }
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: false,
    builder: (_) => _UpdateDialog(release: release, apk: artifact),
  );
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.release, this.apk});
  final ReleaseUpdate release;
  final ApkArtifact? apk;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog>
    with WidgetsBindingObserver {
  StreamSubscription<DownloadProgress>? _sub;
  bool busy = false;
  bool awaitingPermission = false;
  int percent = 0;
  int downloaded = 0, total = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (AppUpdater.isAndroidApp) {
      _sub = AppUpdater.progress.listen((p) {
        if (!mounted) return;
        setState(() {
          percent = p.percent;
          downloaded = p.downloaded;
          total = p.total;
        });
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        awaitingPermission &&
        widget.apk != null &&
        !busy) {
      unawaited(_resumeInstall());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _resumeInstall() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await AppUpdater.installCached(widget.apk!);
      if (!mounted) return;
      if (res == 'installing') {
        setState(() {
          awaitingPermission = false;
          busy = false;
        });
      } else if (res == 'missing') {
        setState(() {
          awaitingPermission = false;
          busy = false;
        });
      } else {
        setState(() => busy = false);
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message ?? 'Không mở được trình cài đặt.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = explain(e);
        });
      }
    }
  }

  Future<void> _startUpdate() async {
    if (busy) return;
    if (kIsWeb) {
      setState(() => busy = true);
      await AppUpdater.reloadWebApp();
      return;
    }
    final apk = widget.apk;
    if (apk == null) return;
    setState(() {
      busy = true;
      error = null;
      percent = 0;
    });
    try {
      final status = awaitingPermission
          ? await AppUpdater.installCached(apk)
          : await AppUpdater.downloadAndInstall(apk);
      if (!mounted) return;
      if (status == 'need_permission') {
        setState(() {
          awaitingPermission = true;
          busy = false;
        });
      } else {
        setState(() {
          awaitingPermission = false;
          busy = false;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e.message ?? 'Chưa tải được bản cập nhật. Hãy thử lại.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = explain(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final apk = widget.apk;
    final progressText = total > 0
        ? '${(downloaded / 1048576).toStringAsFixed(1)} / ${(total / 1048576).toStringAsFixed(1)} MB (${percent.clamp(0, 100)}%)'
        : downloaded > 0
        ? 'Đã tải ${(downloaded / 1048576).toStringAsFixed(1)} MB…'
        : 'Đang kết nối máy chủ…';

    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: pale, borderRadius: radius(12)),
              child: const Icon(
                LucideIcons.arrow_down_to_line,
                color: blue,
                size: 21,
              ),
            ),
            gap(11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Đã có A3 ${widget.release.version}',
                    style: ts(17, w: 800),
                  ),
                  Text(
                    'Bản hiện tại: $appVersion${apk != null && apk.sizeLabel.isNotEmpty ? '  ·  ${apk.sizeLabel}' : ''}',
                    style: ts(12, color: muted, w: 500),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.release.notes.isNotEmpty)
              Text(widget.release.notes, style: ts(13.8, h: 1.5)),
            if (AppUpdater.isAndroidApp) ...[
              gap(10),
              Text(
                'Cài đè trực tiếp lên bản cũ, giữ nguyên đăng nhập và tin nhắn.',
                style: ts(12.5, color: muted),
              ),
            ],
            if (busy && AppUpdater.isAndroidApp) ...[
              gap(14),
              LinearProgressIndicator(
                value: percent > 0 ? percent / 100 : null,
                borderRadius: radius(8),
                minHeight: 7,
              ),
              gap(7),
              Text(
                progressText,
                style: ts(12, color: blue, w: 600),
                textAlign: TextAlign.center,
              ),
            ],
            if (awaitingPermission) ...[
              gap(12),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xfffff6dc),
                  borderRadius: radius(12),
                  border: Border.all(color: const Color(0xfff0cf74)),
                ),
                child: Text(
                  'Bản mới đã tải xong. Hãy bật “Cho phép từ nguồn này” cho A3 rồi bấm nút bên dưới để cài đè.',
                  style: ts(12.5, color: const Color(0xff6b4700), w: 600),
                ),
              ),
            ],
            if (error != null) ...[
              gap(10),
              Text(error!, style: ts(12.5, color: danger, w: 600)),
            ],
          ],
        ),
        actions: [
          if (!busy)
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Để sau'),
            ),
          FilledButton(
            onPressed: busy ? null : _startUpdate,
            child: busy
                ? const Busy(size: 18, color: Colors.white)
                : Text(
                    awaitingPermission
                        ? 'Cài bản đã tải'
                        : kIsWeb
                        ? 'Cập nhật ngay'
                        : 'Tải & cập nhật',
                  ),
          ),
        ],
      ),
    );
  }
}
