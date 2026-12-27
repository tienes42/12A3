import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lop12a3/camera_page.dart';
import 'package:lop12a3/core.dart';
import 'package:lop12a3/main.dart';
import 'package:lop12a3/moment_review.dart';

void handset(WidgetTester tester, [Size size = const Size(393, 852)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('Only name and eight-digit SBD are needed before camera access', (
    tester,
  ) async {
    handset(tester);
    final submissions = <List<String>>[];
    await tester.pumpWidget(
      A3App(
        home: LoginPage(
          onLogin: (n, s) async {
            submissions.add([n, s]);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MomentCamera), findsNothing);
    await tester.tap(find.text('Vào lớp'));
    await tester.pumpAndSettle();
    expect(submissions, isEmpty);
    expect(find.text('Số báo danh gồm 8 chữ số.'), findsOneWidget);
    for (final pair in [('name', 'Bạn Thử Nghiệm'), ('sbd', 'a00000007')]) {
      await tester.enterText(find.byKey(ValueKey(pair.$1)), pair.$2);
    }
    await tester.ensureVisible(find.text('Vào lớp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vào lớp'));
    await tester.pumpAndSettle();
    expect(submissions.single, ['Bạn Thử Nghiệm', '00000007']);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.byTooltip('Hiện số báo danh'), findsOneWidget);
    await tester.tap(find.byTooltip('Hiện số báo danh'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ẩn số báo danh'), findsOneWidget);
    expect(find.text('Dùng tài khoản thử'), findsNothing);
  });

  testWidgets('Submit from numeric keyboard once, edit after a failed login', (
    tester,
  ) async {
    handset(tester, const Size(320, 568));
    final attempts = <List<String>>[];
    final delayed = Completer<void>();
    await tester.pumpWidget(
      A3App(
        home: LoginPage(
          onLogin: (name, number) async {
            attempts.add([name, number]);
            if (attempts.length == 1) {
              await delayed.future;
              throw const UserIssue('Họ tên hoặc số báo danh chưa đúng.');
            }
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final name = find.byKey(const ValueKey('name'));
    final sbd = find.byKey(const ValueKey('sbd'));
    final submit = find.text('Vào lớp');
    await tester.enterText(name, '  Ban Thu Nghiem  ');
    await tester.ensureVisible(sbd);
    await tester.enterText(sbd, '34');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(attempts, isEmpty);
    expect(find.text('Số báo danh gồm 8 chữ số.'), findsOneWidget);
    await tester.enterText(sbd, '00000009');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(attempts.single, ['Ban Thu Nghiem', '00000009']);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    delayed.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa đúng.'), findsOneWidget);
    await tester.enterText(sbd, '00000000');
    await tester.pumpAndSettle();
    expect(find.textContaining('chưa đúng.'), findsNothing);
    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(attempts.length, 2);
    expect(attempts.last, ['Ban Thu Nghiem', '00000000']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'No camera request offstage, denial is recoverable, gallery available',
    (tester) async {
      handset(tester, const Size(320, 560));
      int calls = 0, album = 0;
      Widget page(bool active) => A3App(
        home: MomentCamera(
          active: active,
          alerts: false,
          onAlerts: () {},
          onCreate: () {},
          onMembers: () {},
          onReview: (_) async => null,
          onAlbum: () {
            album++;
          },
          findCameras: () async {
            if (++calls == 1) {
              throw CameraException('CameraAccessDenied', 'denied');
            }
            return [];
          },
        ),
      );
      await tester.pumpWidget(page(false));
      await tester.pump();
      expect(calls, 0);
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Cần quyền camera'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Chọn ảnh từ thư viện',
              ),
            )
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Thiết bị chưa có camera.'), findsOneWidget);
      await tester.tap(find.text('Ảnh chung'));
      expect(album, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Slow camera discovery times out and retry still works', (
    tester,
  ) async {
    handset(tester);
    int attempts = 0;
    final pending = Completer<List<CameraDescription>>();
    await tester.pumpWidget(
      A3App(
        home: MomentCamera(
          active: true,
          alerts: false,
          onAlbum: () {},
          onAlerts: () {},
          onCreate: () {},
          onMembers: () {},
          onReview: (_) async => null,
          findCameras: () =>
              ++attempts == 1 ? pending.future : Future.value([]),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 21));
    await tester.pumpAndSettle();
    expect(find.textContaining('Camera phản hồi chậm'), findsOneWidget);
    await tester.tap(find.text('Thử lại'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Thiết bị chưa có camera.'), findsOneWidget);
    pending.complete([]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Live album cover updates without reopening the camera, swipe opens album',
    (tester) async {
      handset(tester);
      int opens = 0, swipes = 0;
      final cover = img.encodeJpg(img.Image(width: 80, height: 80));
      Widget page(bool hasPhoto) => A3App(
        home: MomentCamera(
          active: true,
          alerts: false,
          albumCover: hasPhoto ? cover : null,
          onAlbum: () => swipes++,
          onAlerts: () {},
          onCreate: () {},
          onMembers: () {},
          onReview: (_) async => null,
          findCameras: () async {
            opens++;
            return [];
          },
        ),
      );
      final preview = find.byKey(const ValueKey('albumCover'));
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      await tester.pumpWidget(page(true));
      await tester.pumpAndSettle();
      expect(preview, findsOneWidget);
      expect(opens, 1);
      await tester.flingFrom(
        const Offset(110, 280),
        const Offset(0, -140),
        900,
      );
      await tester.pumpAndSettle();
      expect(swipes, 1);
      await tester.pumpWidget(page(false));
      await tester.pumpAndSettle();
      expect(preview, findsNothing);
      expect(opens, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Leaving the session while camera discovery is pending is safe', (
    tester,
  ) async {
    final discovery = Completer<List<CameraDescription>>();
    await tester.pumpWidget(
      A3App(
        home: MomentCamera(
          active: true,
          alerts: false,
          onAlbum: () {},
          onAlerts: () {},
          onCreate: () {},
          onMembers: () {},
          onReview: (_) async => null,
          findCameras: () => discovery.future,
        ),
      ),
    );
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    discovery.complete([]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Capture review never sends automatically, retry keeps caption and sends once',
    (tester) async {
      handset(tester);
      final bytes = img.encodeJpg(img.Image(width: 80, height: 80));
      final sent = <String>[];
      final pending = Completer<void>();
      bool? result;
      await tester.pumpWidget(
        A3App(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.push<bool>(
                    ctx,
                    MaterialPageRoute(
                      builder: (_) => MomentReview(
                        bytes: bytes,
                        publish: (text) async {
                          sent.add(text);
                          if (sent.length == 1) {
                            throw const UserIssue('Chưa gửi được');
                          }
                          await pending.future;
                        },
                      ),
                    ),
                  );
                },
                child: const Text('Chụp'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chụp'));
      await tester.pumpAndSettle();
      expect(sent, isEmpty);
      await tester.tap(find.byTooltip('Chụp lại'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(sent, isEmpty);
      await tester.tap(find.text('Chụp'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('momentCaption')),
        '  Gửi lớp mình!  ',
      );
      final send = find.byKey(const ValueKey('sendMoment'));
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text('Chưa gửi được'), findsOneWidget);
      await tester.tap(send);
      await tester.pump();
      await tester.tap(send);
      await tester.pump();
      expect(sent, ['Gửi lớp mình!', 'Gửi lớp mình!']);
      pending.complete();
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
