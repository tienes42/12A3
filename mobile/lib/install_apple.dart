import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'design.dart';
import 'platform_media.dart';

Future<void> copyA3Link(
  BuildContext context, {
  BuildContext? closeSheet,
}) async {
  try {
    await Clipboard.setData(ClipboardData(text: '${Uri.base.origin}/'));
    if (closeSheet != null && closeSheet.mounted) Navigator.pop(closeSheet);
    if (context.mounted) {
      toast(context, 'Đã sao chép liên kết A3. Hãy dán vào Safari.');
    }
  } catch (e) {
    debugPrint('Clipboard copy failed: $e');
    if (closeSheet != null && closeSheet.mounted) Navigator.pop(closeSheet);
    if (context.mounted) {
      toast(context, 'Hãy sao chép địa chỉ từ thanh trình duyệt.');
    }
  }
}

void showInstallAppleSheet(BuildContext context) {
  final inApp = appleInAppBrowser;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Logo(52),
                gap(14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Cài A3 trên iPhone', style: ts(20, w: 800)),
                      gap(2),
                      Text(
                        'Mở toàn màn hình và tự giữ đăng nhập',
                        style: ts(12.5, color: muted, w: 500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (inApp) ...[
              gap(16),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xfffff6dc),
                  borderRadius: radius(15),
                  border: Border.all(color: const Color(0xfff0cf74)),
                ),
                child: Text(
                  'Bạn đang mở A3 trong Zalo, Messenger hoặc trình duyệt khác Safari. Hãy sao chép liên kết bên dưới rồi dán vào Safari để cài.',
                  style: ts(13, color: const Color(0xff6b4700), w: 600, h: 1.5),
                ),
              ),
            ],
            gap(20),
            _hint(
              '1',
              LucideIcons.compass,
              'Mở liên kết A3 bằng Safari (biểu tượng la bàn trên iPhone). Nếu đang ở Zalo, bấm sao chép liên kết bên dưới rồi dán vào Safari.',
            ),
            _hint(
              '2',
              LucideIcons.share,
              'Chạm nút Chia sẻ (ô vuông có mũi tên hướng lên ở thanh dưới Safari). Nếu không thấy, chạm menu … rồi chọn Chia sẻ.',
            ),
            _hint(
              '3',
              LucideIcons.square_plus,
              'Kéo xuống, chọn “Thêm vào MH chính”. Bật “Mở dưới dạng ứng dụng web” nếu có, rồi chạm “Thêm”.',
            ),
            _hint(
              '4',
              LucideIcons.smartphone,
              'Mở biểu tượng A3 mới ngoài màn hình chính và đăng nhập bằng tài khoản lớp của bạn.',
            ),
            gap(4),
            if (inApp) ...[
              FilledButton.icon(
                onPressed: () => copyA3Link(context, closeSheet: ctx),
                icon: const Icon(LucideIcons.copy, size: 17),
                label: const Text('Sao chép liên kết mở Safari'),
              ),
              gap(6),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
            ] else ...[
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đã hiểu'),
              ),
              TextButton.icon(
                onPressed: () => copyA3Link(context, closeSheet: ctx),
                icon: const Icon(LucideIcons.copy, size: 16),
                label: const Text('Sao chép liên kết A3'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _hint(String step, IconData icon, String body) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: pale, borderRadius: radius(13)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 19, color: blue),
            Positioned(
              right: 3,
              bottom: 2,
              child: Text(step, style: ts(9.5, w: 800, color: blue)),
            ),
          ],
        ),
      ),
      gap(13),
      Expanded(child: Text(body, style: ts(13.8, h: 1.5))),
    ],
  ),
);

class InstallApple extends StatelessWidget {
  const InstallApple({super.key});

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(LucideIcons.square_plus, size: 16),
    label: const Text('Cài A3'),
    style: TextButton.styleFrom(
      backgroundColor: const Color(0x9e0a3281),
      foregroundColor: Colors.white,
      textStyle: ts(13, w: 700),
      minimumSize: const Size(80, 40),
      side: const BorderSide(color: Colors.white38),
    ),
    onPressed: () => showInstallAppleSheet(context),
  );
}

class InstallAppleBanner extends StatelessWidget {
  const InstallAppleBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final inApp = appleInAppBrowser;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
      decoration: BoxDecoration(
        color: inApp ? const Color(0xfffff6dc) : pale,
        borderRadius: radius(16),
        border: Border.all(
          color: inApp ? const Color(0xfff0cf74) : const Color(0xffcfe0ff),
        ),
      ),
      child: Row(
        children: [
          Icon(
            inApp ? LucideIcons.compass : LucideIcons.smartphone,
            size: 20,
            color: inApp ? const Color(0xff8a5a00) : blue,
          ),
          gap(10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inApp
                      ? 'Mở bằng Safari để cài A3'
                      : 'Cài A3 ra màn hình chính iPhone',
                  style: ts(
                    13,
                    w: 700,
                    color: inApp ? const Color(0xff6b4700) : blue,
                  ),
                ),
                gap(2),
                Text(
                  inApp
                      ? 'Sao chép liên kết rồi dán vào Safari để tạo app A3.'
                      : 'Dùng toàn màn hình, giữ đăng nhập như app thật.',
                  style: ts(
                    11.8,
                    color: inApp ? const Color(0xff7d570b) : muted,
                    h: 1.35,
                  ),
                ),
              ],
            ),
          ),
          gap(6),
          TextButton(
            style: TextButton.styleFrom(
              backgroundColor: inApp ? const Color(0xff8a5a00) : blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              minimumSize: const Size(0, 34),
              textStyle: ts(12, w: 700),
            ),
            onPressed: inApp
                ? () => copyA3Link(context)
                : () => showInstallAppleSheet(context),
            child: Text(inApp ? 'Chép link' : 'Cách cài'),
          ),
        ],
      ),
    );
  }
}
