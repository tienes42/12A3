import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lop12a3/core.dart';
import 'package:lop12a3/photos.dart';
import 'package:lop12a3/stickers.dart';
import 'package:lop12a3/updater_model.dart';

void main() {
  test('Passwords must be distinct from the initial format', () {
    for (final bad in [
      'abcd12',
      '1234567890',
      'abcdefghij',
      'abcdefgh1 ',
      'a' * 64,
    ]) {
      expect(passwordIssue(bad), isNotNull);
    }
    expect(passwordIssue('Cây xanh 2027'), isNull);
    expect(passwordIssue('võ 123456789'), isNull);
    final at = DateTime.utc(2027, 1, 5, 9, 0, 1, 50);
    expect(sessionAfter(null, at), isFalse);
    expect(sessionAfter(at, null), isFalse);
    expect(sessionAfter(at, at), isFalse);
    expect(sessionAfter(at.subtract(const Duration(seconds: 1)), at), isFalse);
    expect(sessionAfter(at.add(const Duration(seconds: 1)), at), isTrue);
  });
  test(
    'Vietnamese names match the provisioner and preserve SBD leading zeroes',
    () {
      const email =
          '0c3b43174a3d03ca78f461f67ab17be5c9ad036599d1882f@login.a3.invalid';
      expect(loginAlias('  Đặng  Thùy ANH ', '00000007'), email);
      expect(loginAlias('Dang Thuy Anh', ' 00000007 '), email);
      expect(loginAlias('Dang Thuy Anh', '7'), isNot(email));
      expect(loginAlias('Đặng Thùy Anh', '00000008'), isNot(email));
      const expected =
          '4cf7da3a610c8441e9a9cd19d54f577e1410232c9dfee7a598d31df9f4b90baa';
      expect(loginPassword('  Đặng  Thùy ANH ', '00000007'), expected);
      expect(loginPassword('Dang Thuy Anh', ' 00000007 '), expected);
      expect(loginPassword('Dang Thuy Anh', '00000008'), isNot(expected));
      expect(loginPassword('Dang Thuy', '00000007'), isNot(expected));
      expect(loginPassword('Dang Thuy Anh', '7'), isNot(expected));
    },
  );
  test('Conversation IDs are the same on both devices', () {
    expect(roomFor('aaa', 'bbb'), 'aaa_bbb');
    expect(roomFor('bbb', 'aaa'), roomFor('aaa', 'bbb'));
    expect(roomFor('aaa', 'ccc'), isNot(roomFor('aaa', 'bbb')));
  });
  test('Exam countdown rolls over at midnight in Vietnam', () {
    final day = parseDay('2027-06-11')!;
    expect(daysTo(day, DateTime.utc(2027, 6, 10, 16, 59, 59)), 1);
    expect(daysTo(day, DateTime.utc(2027, 6, 10, 17)), 0);
    expect(daysTo(day, DateTime.utc(2027, 6, 11, 17)), -1);
    expect(dayLabel(day), '11/06/2027');
    expect(parseDay('2027-02-29'), isNull);
    expect(parseDay('2028-02-29'), isNotNull);
    expect(parseDay('2028-13-01'), isNull);
    expect(parseDay('2027-6-1'), isNull);
    expect(countdownLabel(0), 'Hôm nay');
    expect(countdownLabel(-1), 'Đã qua 1 ngày');
  });
  test('Moment strip expires at 24 hours, including midnight', () {
    final at = DateTime.utc(2026, 12, 31, 16, 50);
    expect(
      inLastDay(at, at.add(const Duration(hours: 23, minutes: 59))),
      isTrue,
    );
    expect(inLastDay(at, at.add(const Duration(hours: 24))), isFalse);
    expect(inLastDay(null, at), isTrue);
  });
  test(
    'Square photos crop the middle and mirror selfies only on request',
    () async {
      final landscape = img.Image(width: 200, height: 100);
      img.fill(landscape, color: img.ColorRgb8(10, 220, 10));
      img.fillRect(
        landscape,
        x1: 50,
        y1: 0,
        x2: 99,
        y2: 99,
        color: img.ColorRgb8(250, 0, 0),
      );
      img.fillRect(
        landscape,
        x1: 100,
        y1: 0,
        x2: 149,
        y2: 99,
        color: img.ColorRgb8(0, 0, 245),
      );
      landscape.exif.imageIfd.make = 'Private';
      final bytes = img.encodeJpg(landscape, quality: 100);
      for (final mirror in [false, true]) {
        final encoded = await compressImage(
          bytes,
          photoBytes,
          80,
          square: true,
          mirror: mirror,
        );
        final out = img.decodeJpg(encoded)!;
        expect(out.width, 80);
        expect(out.height, 80);
        expect(out.exif.imageIfd.make, isNull);
        final left = out.getPixel(9, 40), right = out.getPixel(70, 40);
        expect(mirror ? left.b : left.r, greaterThan(200));
        expect(mirror ? right.r : right.b, greaterThan(200));
      }
      final out = img.decodeJpg(await compressImage(bytes, previewBytes, 90))!;
      expect((out.width, out.height), (90, 45));
    },
  );
  test('Portrait EXIF orientation is baked before saving', () async {
    final frame = img.Image(width: 160, height: 100);
    frame.exif.imageIfd.orientation = 6;
    final out = img.decodeJpg(
      await compressImage(img.encodeJpg(frame), photoBytes, 160),
    )!;
    expect((out.width, out.height), (100, 160));
    expect(out.exif.imageIfd.orientation, isNull);
  });
  test('Image conversion rejects broken files and impossible limits', () async {
    await expectLater(
      compressImage(Uint8List(6), photoBytes, 24),
      throwsA(isA<UserIssue>()),
    );
    final png = img.encodePng(img.Image(width: 45, height: 32));
    await expectLater(compressImage(png, 1, 24), throwsA(isA<UserIssue>()));
  });
  test('Sticker codes validate and all 24 built-in assets exist', () {
    expect(validStickerCode(''), isTrue);
    expect(validStickerCode('builtin:meo:ok'), isTrue);
    expect(validStickerCode('custom:AbCdEfGhIj1234567890'), isTrue);
    expect(validStickerCode('custom:short'), isFalse);
    expect(validStickerCode('builtin:BAD:UPPER'), isFalse);
    var count = 0;
    for (final pack in builtInStickerPacks) {
      for (final item in pack.items) {
        count++;
        expect(validStickerCode(item.code), isTrue);
        expect(builtInStickerAsset(item.code), item.asset);
        expect(File(item.asset).existsSync(), isTrue);
      }
    }
    expect(count, 24);
  });
  test('Release update parser selects best ABI and validates SHA-256', () {
    final goodSha = 'a' * 64;
    final raw =
        '''
{
  "version": "1.3.0",
  "build_number": ${appBuild + 1},
  "notes": "Bản mới",
  "apks": {
    "arm64-v8a": {"url": "https://github.com/tienes42/12A3/releases/download/v1.3.0/arm64.apk", "sha256": "$goodSha", "size": 25000000},
    "armeabi-v7a": {"url": "https://github.com/tienes42/12A3/releases/download/v1.3.0/v7a.apk", "sha256": "$goodSha", "size": 23000000},
    "bad": {"url": "http://insecure.example/x.apk", "sha256": "short", "size": 10}
  }
}
''';
    final rel = parseReleaseUpdate(raw)!;
    expect(rel.isNewer, isTrue);
    expect(rel.apks.containsKey('bad'), isFalse);
    expect(rel.pickFor(['arm64-v8a', 'armeabi-v7a'])?.abi, 'arm64-v8a');
    expect(rel.pickFor(['armeabi-v7a'])?.abi, 'armeabi-v7a');
    expect(rel.pickFor(['x86_64'])?.abi, 'arm64-v8a');
  });
}
