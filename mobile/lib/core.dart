import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:unorm_dart/unorm_dart.dart' as unicode;

String fold(String text) => unicode
    .nfd(text.toLowerCase())
    .replaceAll(RegExp(r'[\u0300-\u036f]'), '')
    .replaceAll('đ', 'd')
    .replaceAll(RegExp('[^a-z0-9]'), '');
String loginAlias(String name, String candidate) {
  final input = '${fold(name)}|${candidate.trim()}';
  return '${sha256.convert(utf8.encode(input)).toString().substring(0, 48)}@login.a3.invalid';
}

// Name/SBD are usable only until the initial password is replaced in Auth.
String loginPassword(String name, String candidate) {
  final input = 'a3/sign-in/v2|${fold(name)}|${candidate.trim()}';
  return sha256.convert(utf8.encode(input)).toString();
}

String? passwordIssue(String input) {
  if (input.trim().runes.length < 10) return 'Dùng ít nhất 10 ký tự.';
  if (input.runes.length > 128) return 'Dùng tối đa 128 ký tự.';
  if (input.trim() != input) return 'Bỏ khoảng trắng ở đầu và cuối.';
  if (!RegExp(r'[0-9]').hasMatch(input) ||
      !RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(input)) {
    return 'Dùng cả chữ và số.';
  }
  if (RegExp(r'^[0-9a-f]{64}$').hasMatch(input)) {
    return 'Hãy chọn một mật khẩu của riêng bạn.';
  }
  return null;
}

bool sessionAfter(DateTime? authTime, DateTime? cutoff) =>
    authTime != null && cutoff != null && authTime.isAfter(cutoff);

String roomFor(String a, String b) => ([a, b]..sort()).join('_');
DateTime localVn(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 7));
DateTime vnDay(DateTime instant) {
  final d = localVn(instant);
  return DateTime.utc(d.year, d.month, d.day);
}

DateTime? parseDay(String s) {
  if (!RegExp(r'^20\d\d-\d\d-\d\d$').hasMatch(s)) return null;
  final d = DateTime.tryParse('${s}T00:00:00Z');
  return d != null && isoDay(d) == s ? d : null;
}

String isoDay(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';
String two(int n) => n.toString().padLeft(2, '0');
String dayLabel(DateTime d) => '${two(d.day)}/${two(d.month)}/${d.year}';
int daysTo(DateTime target, DateTime now) => DateTime.utc(
  target.year,
  target.month,
  target.day,
).difference(vnDay(now)).inDays;
String countdownLabel(int days) => days == 0
    ? 'Hôm nay'
    : days > 0
    ? '$days ngày nữa'
    : 'Đã qua ${-days} ngày';
String clockText(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String age(DateTime? d, {DateTime? now}) {
  if (d == null) return 'Đang gửi';
  final delta = (now ?? DateTime.now()).difference(d);
  if (delta.inMinutes < 1) return 'Vừa xong';
  if (delta.inMinutes < 60) return '${delta.inMinutes} phút';
  if (delta.inHours < 24) return '${delta.inHours} giờ';
  return dayLabel(localVn(d));
}

bool inLastDay(DateTime? at, DateTime now) =>
    at == null || now.difference(at) < const Duration(hours: 24);
const appVersion = '1.2.1';
const appBuild = 6;
const updateManifestUrl = 'https://a3-86a26.web.app/update.json';
const maxParts = 6;
const chunkSize = 786432;
const maxClipBytes = maxParts * chunkSize;
const maxClipSeconds = 30;
const photoBytes = 358400;
const messageBytes = 256000;
const stickerBytes = 98304;
const avatarBytes = 32768;
const previewBytes = 24576;

bool validStickerCode(String code) =>
    code.isEmpty ||
    RegExp(r'^builtin:[a-z0-9_]{1,12}:[a-z0-9_]{1,16}$').hasMatch(code) ||
    RegExp(r'^custom:[A-Za-z0-9]{20}$').hasMatch(code);

class UserIssue implements Exception {
  final String message;
  const UserIssue(this.message);
}
