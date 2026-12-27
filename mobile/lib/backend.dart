import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core.dart';
import 'platform_media.dart';
import 'photos.dart';

typedef Data = Map<String, dynamic>;
typedef Doc = DocumentSnapshot<Data>;
typedef Ref = DocumentReference<Data>;
typedef Q = Query<Data>;
typedef Result = QuerySnapshot<Data>;
FirebaseAuth get auth => FirebaseAuth.instance;
FirebaseFirestore get db => FirebaseFirestore.instance;
FieldValue get nowStamp => FieldValue.serverTimestamp();
DateTime? dateOf(dynamic val) => val is Timestamp ? val.toDate() : null;
Uint8List? bytesOf(dynamic val) => val is Blob ? val.bytes : null;
String explain(Object e) {
  if (e is UserIssue) return e.message;
  if (e is TimeoutException) {
    return 'Kết nối mất quá lâu. Kiểm tra mạng rồi thử lại nhé.';
  }
  if (e is FirebaseException) {
    return switch (e.code) {
      'permission-denied' || 'unauthenticated' => 'Không thể truy cập mục này. Hãy kiểm tra tài khoản hoặc đăng nhập lại.',
      'unavailable' ||
      'network-request-failed' => 'Mất kết nối. Hãy kiểm tra mạng rồi thử lại.',
      'resource-exhausted' =>
        'Lớp đã chạm hạn mức Firebase. Vui lòng thử lại sau.',
      'too-many-requests' => 'Bạn thử quá nhiều lần. Hãy đợi một lát.',
      'requires-recent-login' ||
      'invalid-user-token' ||
      'user-token-expired' => 'Đăng xuất rồi đăng nhập lại để tiếp tục.',
      'weak-password' || 'password-does-not-meet-requirements' =>
        'Hãy chọn mật khẩu dài hơn, có cả chữ và số.',
      'not-found' => 'Nội dung này đã bị gỡ.',
      'user-disabled' => 'Tài khoản đã tạm khóa. Hãy liên hệ quản trị lớp.',
      _ =>
        e is FirebaseAuthException
            ? 'Hãy kiểm tra lại họ tên, số báo danh và mật khẩu.'
            : 'Chưa thực hiện được. Vui lòng thử lại.',
    };
  }
  return 'Không thực hiện được. Hãy thử lại nhé.';
}

const localHost = String.fromEnvironment('A3_EMULATOR');
FirebaseOptions? platformOptions() {
  const project = String.fromEnvironment('A3_PROJECT');
  const sender = String.fromEnvironment('A3_SENDER');
  final (key, app) = kIsWeb
      ? (
          const String.fromEnvironment('A3_WEB_KEY'),
          const String.fromEnvironment('A3_WEB_APP'),
        )
      : defaultTargetPlatform == TargetPlatform.iOS
      ? (
          const String.fromEnvironment('A3_IOS_KEY'),
          const String.fromEnvironment('A3_IOS_APP'),
        )
      : (
          const String.fromEnvironment('A3_ANDROID_KEY'),
          const String.fromEnvironment('A3_ANDROID_APP'),
        );
  if (localHost.isNotEmpty) {
    if (!['localhost', '127.0.0.1', '10.0.2.2'].contains(localHost)) {
      throw const UserIssue('Chỉ chạy bộ mô phỏng trên máy cục bộ.');
    }
    return FirebaseOptions(
      apiKey: 'demo-only-key',
      appId: kIsWeb
          ? '1:123456789:web:0123456789abcdef'
          : defaultTargetPlatform == TargetPlatform.iOS
          ? '1:123456789:ios:0123456789abcdef'
          : '1:123456789:android:0123456789abcdef',
      messagingSenderId: '123456789',
      projectId: 'demo-lop12a3',
    );
  }
  if ([project, sender, key, app].any((s) => s.isEmpty)) return null;
  return FirebaseOptions(
    apiKey: key,
    appId: app,
    messagingSenderId: sender,
    projectId: project,
    iosBundleId: 'com.tienes.lop12a3',
    authDomain: kIsWeb ? const String.fromEnvironment('A3_AUTH_DOMAIN') : null,
  );
}

Future<void> bootstrap() async {
  final options = platformOptions();
  if (options == null) {
    throw const UserIssue('Thiếu cấu hình Firebase cho bản cài này.');
  }
  if (kIsWeb && localHost.isNotEmpty) {
    FirebaseAuth.persistWebEmulatorOrigin = true;
  }
  await Firebase.initializeApp(options: options);
  db.settings = const Settings(persistenceEnabled: false);
  if (localHost.isNotEmpty) {
    await auth.useAuthEmulator(localHost, 9099, automaticHostMapping: false);
    db.useFirestoreEmulator(localHost, 8180, automaticHostMapping: false);
  }
  if (kIsWeb) {
    // An installed app has a dedicated session. Shared browser tabs only
    // keep the login until that tab is closed.
    try {
      await auth.setPersistence(
        installedWebApp ? Persistence.LOCAL : Persistence.SESSION,
      );
    } on FirebaseAuthException {
      await auth.setPersistence(Persistence.NONE);
    }
  }
  try {
    await purgeClips();
  } catch (_) {
    /* No cached clips. */
  }
}

Future<void> login(String name, String number, String? password) async {
  if (fold(name).length < 3 || !RegExp(r'^\d{8}$').hasMatch(number)) {
    throw const UserIssue('Hãy nhập đầy đủ họ tên và 8 chữ số báo danh.');
  }
  final initial = loginPassword(name, number);
  if (password == initial) throw const UserIssue('Hãy chọn Lần đầu vào lớp.');
  try {
    await auth.signInWithEmailAndPassword(
      email: loginAlias(name, number),
      password: password ?? initial,
    );
  } on FirebaseAuthException catch (e) {
    if ([
      'wrong-password',
      'user-not-found',
      'invalid-credential',
      'invalid-login-credentials',
    ].contains(e.code)) {
      throw UserIssue(
        password == null
            ? 'Kiểm tra họ tên và SBD. Nếu đã đặt mật khẩu, hãy chọn “Đã có mật khẩu”.'
            : 'Họ tên, SBD hoặc mật khẩu chưa đúng.',
      );
    }
    rethrow;
  }
}

// Only Firebase Authentication receives passwords. Firestore gets one server
// timestamp, used to invalidate every session started at or before that time.
Future<void> replacePassword({
  required String uid,
  required String? current,
  required String next,
  required Future<void> Function() beforeCutoff,
}) async {
  final user = auth.currentUser;
  if (user == null || user.uid != uid || user.email == null) {
    throw const UserIssue('Phiên đã hết hạn. Hãy đăng nhập lại.');
  }
  final issue = passwordIssue(next);
  if (issue != null) throw UserIssue(issue);
  final ref = db.collection('access').doc(uid);
  final email = user.email!;
  if (current != null) {
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: current),
      );
    } on FirebaseAuthException catch (e) {
      if ([
        'wrong-password',
        'invalid-credential',
        'invalid-login-credentials',
      ].contains(e.code)) {
        throw const UserIssue('Mật khẩu hiện tại chưa đúng.');
      }
      rethrow;
    }
  } else {
    // Reject a cached session whose refresh token was revoked on another phone.
    final refreshed = await user.getIdTokenResult(true);
    final issued = refreshed.issuedAtTime, entered = refreshed.authTime;
    if (issued == null ||
        entered == null ||
        issued.difference(entered) > const Duration(minutes: 4, seconds: 30)) {
      throw const UserIssue(
        'Phiên đặt mật khẩu đã hết hạn. Chọn “Dùng tài khoản khác” rồi đăng nhập lại.',
      );
    }
  }
  final access = (await ref.get(const GetOptions(source: Source.server)))
      .data();
  if (access?['enabled'] != true ||
      (access!.containsKey('passwordSetAt') != (current != null))) {
    throw const UserIssue('Tài khoản đã thay đổi. Hãy đăng nhập lại.');
  }
  await user.updatePassword(next);
  await beforeCutoff();
  try {
    await ref
        .update({'passwordSetAt': nowStamp})
        .timeout(const Duration(seconds: 15));
    // Firebase auth_time has whole-second resolution. Let the backend cross
    // the cutoff before asking Auth for a fresh sign-in, not just a token refresh.
    await Future<void>.delayed(const Duration(milliseconds: 1150));
    if (auth.currentUser?.uid != uid) {
      throw const UserIssue('Phiên đã thay đổi.');
    }
    await auth.signInWithEmailAndPassword(email: email, password: next);
  } catch (_) {
    throw const UserIssue(
      'Mật khẩu mới đã lưu. Hãy đăng xuất và dùng mật khẩu mới để tiếp tục.',
    );
  }
}

class Member {
  final String id, name, bio;
  final int number;
  final bool admin;
  final Uint8List? avatar;
  Member(
    this.id,
    this.name, {
    this.bio = '',
    this.number = 0,
    this.admin = false,
    this.avatar,
  });
  factory Member.from(Doc doc) {
    final d = doc.data()!;
    return Member(
      doc.id,
      d['name'],
      number: d['number'],
      bio: d['bio'],
      admin: d['admin'],
      avatar: bytesOf(d['avatar']),
    );
  }
  String get short => name.split(' ').last;
  String get initials => name
      .trim()
      .split(RegExp(r'\s+'))
      .reversed
      .take(2)
      .map((s) => s[0])
      .toList()
      .reversed
      .join()
      .toUpperCase();
}

// Newly created posts have an unresolved server timestamp until their batch
// commits. Media reads require the parent to exist on the server. Existing
// posts keep their timestamp while edits and reactions are pending.
bool postReadable(Doc doc) =>
    !doc.metadata.hasPendingWrites || dateOf(doc.data()?['at']) != null;

class Post {
  final String id, author, kind, text, when;
  final int files;
  final DateTime? at;
  final Uint8List? thumb;
  final Map<String, String> hearts;
  const Post(
    this.id,
    this.author,
    this.kind,
    this.text,
    this.when,
    this.files,
    this.at,
    this.thumb,
    this.hearts,
  );
  factory Post.from(Doc doc) {
    final d = doc.data()!;
    return Post(
      doc.id,
      d['author'],
      d['kind'],
      d['text'],
      d['when'],
      d['files'],
      dateOf(d['at']),
      bytesOf(d['thumb']),
      Map<String, String>.from(d['hearts']),
    );
  }
  Ref get ref => db.collection('posts').doc(id);
  bool get clip => kind == 'clip';
  bool get hasPhotos => !clip && files > 0;
  String get label => switch (kind) {
    'clip' => 'Clip',
    'notice' => 'Thông báo',
    'moment' => 'Khoảnh khắc',
    'memory' => 'Kỷ niệm',
    _ => 'Bài viết',
  };
}

class ClassSticker {
  final String id, author, label;
  final Uint8List data;
  final DateTime? at;
  const ClassSticker(this.id, this.author, this.label, this.data, this.at);
  factory ClassSticker.from(Doc doc) {
    final d = doc.data()!;
    return ClassSticker(
      doc.id,
      d['author'] as String,
      (d['label'] as String?) ?? '',
      bytesOf(d['data']) ?? Uint8List(0),
      dateOf(d['at']),
    );
  }
}

class LiveEvent {
  const LiveEvent({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    this.sender = '',
    this.roomId,
    this.peerId,
    this.postId,
    this.avatar,
  });
  final String id, kind, title, body, sender;
  final String? roomId, peerId, postId;
  final Uint8List? avatar;
}

class Conversation {
  final String id, other, last, author;
  final DateTime? at;
  Conversation(this.id, this.other, this.last, this.author, this.at);
  factory Conversation.from(Doc doc, String uid) {
    final d = doc.data()!;
    return Conversation(
      doc.id,
      List<String>.from(d['people'])
          .firstWhere((s) => s != uid, orElse: () => ''),
      d['last'],
      d['author'],
      dateOf(d['at']),
    );
  }
}

/// One authenticated session. No roster or private conversation is persisted to disk.
class ClassStore extends ChangeNotifier {
  ClassStore(this.uid, this.prefs);
  final String uid;
  final SharedPreferencesAsync prefs;
  Map<String, Member> people = {};
  Member get me => person(uid);
  Member person(String id) => people[id] ?? Member(id, 'Thành viên');
  bool _admin = false;
  bool get admin => allowed && _admin;
  String pin = '';
  DateTime? exam;
  bool provisional = true;
  List<Doc> alerts = [];
  List<Post> notices = [];
  Set<String> saved = {};
  List<Conversation> privateRooms = [];
  Conversation? group;
  List<Conversation> get rooms => [?group, ...privateRooms];
  Conversation? chat(String room) =>
      rooms.where((r) => r.id == room).firstOrNull;
  List<ClassSticker> stickers = [];
  Map<String, ClassSticker> stickersById = {};
  final _stickerCache = <String, Future<Uint8List?>>{};
  final events = StreamController<LiveEvent>.broadcast();
  bool bubblesEnabled = true;
  bool alertsEnabled = true;
  String? activeChatRoom;
  String? pinnedBubbleRoom;
  bool bubbleDismissed = false;
  bool _seededGroup = false,
      _seededPrivate = false,
      _seededAlerts = false,
      _seededNotices = false;
  final Map<String, String> _knownRoomLast = {};
  final Set<String> _knownAlertIds = {}, _knownNoticeIds = {};
  final Map<String, String> seen = {};
  String _key(String key) => 'a3.$uid.$key';
  bool unread(Conversation room) =>
      room.author != uid && seen[room.id] != room.last;
  int get unreadCount => rooms.where(unread).length;
  bool get newAlerts =>
      alerts.any(
        (d) =>
            (dateOf(d.data()?['at'])?.millisecondsSinceEpoch ?? 0) > alertTime,
      ) ||
      notices.any(
        (p) =>
            p.author != uid && (p.at?.millisecondsSinceEpoch ?? 0) > alertTime,
      );
  int alertTime = 0;
  final _subs = <StreamSubscription<dynamic>>[];
  bool _closed = false;
  bool allowed = false, ready = false, revoked = false;
  bool needsPassword = false, oldSession = false;
  Uint8List? albumCover;
  Object? failure;
  late final Ref access = db.collection('access').doc(uid);
  late final Ref settings = db.doc('classes/main');
  void changed() {
    if (!_closed) notifyListeners();
  }

  void _listen<T>(Stream<T> stream, void Function(T data) call) {
    if (_closed) return;
    _subs.add(
      stream.listen(
        (value) {
          if (!_closed) {
            call(value);
            changed();
          }
        },
        onError: (Object e) {
          if (!_closed) {
            failure = e;
            changed();
          }
        },
      ),
    );
  }

  Future<void> start() async {
    try {
      final user = auth.currentUser;
      if (user == null || user.uid != uid) {
        revoked = true;
        changed();
        return;
      }
      final signedAt = (await user.getIdTokenResult()).authTime;
      final keys = await prefs.getAll(allowList: null);
      for (final e in keys.entries) {
        if (e.key.startsWith(_key('')) && e.value is String) {
          seen[e.key.substring(_key('').length)] = e.value as String;
        }
      }
      alertTime = int.tryParse(seen['alerts'] ?? '') ?? 0;
      bubblesEnabled = seen['pref.bubbles'] != '0';
      alertsEnabled = seen['pref.alerts'] != '0';
      if (_closed) return;
      _listen(access.snapshots(includeMetadataChanges: true), (d) {
        if (d.metadata.isFromCache || d.metadata.hasPendingWrites) return;
        if (d.data()?['enabled'] != true) {
          revoked = true;
          allowed = false;
          return;
        }
        final stamp = dateOf(d.data()?['passwordSetAt']);
        needsPassword = stamp == null && !allowed;
        oldSession = !needsPassword && !sessionAfter(signedAt, stamp);
        if (needsPassword || oldSession) {
          allowed = false;
          return;
        }
        _admin = d.data()?['admin'] == true;
        if (!allowed && !revoked) {
          allowed = true;
          _open();
        }
      });
    } catch (e) {
      failure = e;
      changed();
    }
  }

  void _open() {
    // The camera can start as soon as the server approves membership. Loading
    // 45 profiles and their photos must not block opening the viewfinder.
    _listen(
      db
          .collection('members')
          .orderBy('number')
          .snapshots(includeMetadataChanges: true),
      (s) {
        people = {for (final d in s.docs) d.id: Member.from(d)};
        ready = people.containsKey(uid);
        if (!s.metadata.isFromCache && !ready) revoked = true;
      },
    );
    _listen(
      posts(photos: true).limit(1).snapshots(includeMetadataChanges: true),
      (s) {
        final latest = s.docs.firstOrNull;
        if (latest == null || postReadable(latest)) {
          albumCover = latest == null ? null : bytesOf(latest.data()['thumb']);
        }
      },
    );
    _listen(settings.snapshots(), (s) {
      final d = s.data();
      if (d != null) {
        pin = d['pin'];
        provisional = d['provisional'];
        exam = parseDay(d['exam']);
      }
    });
    _listen(
      access
          .collection('alerts')
          .orderBy('at', descending: true)
          .limit(60)
          .snapshots(),
      (s) {
        alerts = s.docs;
        if (!_seededAlerts) {
          _seededAlerts = true;
          for (final d in s.docs) {
            _knownAlertIds.add(d.id);
          }
          return;
        }
        for (final d in s.docs) {
          if (_knownAlertIds.add(d.id)) {
            final data = d.data();
            final by = data['by'] as String? ?? '';
            if (by.isEmpty || by == uid) continue;
            final sender = person(by);
            final target = data['target'] as String? ?? '';
            final postId = data['post'] as String? ?? '';
            _emit(
              LiveEvent(
                id: 'alert_${d.id}',
                kind: 'alert',
                title: sender.name,
                sender: sender.short,
                body: target == 'heart'
                    ? 'đã thả cảm xúc về bài viết của bạn'
                    : 'đã bình luận về bài viết của bạn',
                postId: postId,
                avatar: sender.avatar,
              ),
            );
          }
        }
      },
    );
    _listen(
      posts(kind: 'notice').limit(20).snapshots(includeMetadataChanges: true),
      (s) {
        final list = s.docs.where(postReadable).map(Post.from).toList();
        notices = list;
        if (s.metadata.isFromCache) return;
        if (!_seededNotices) {
          _seededNotices = true;
          for (final p in list) {
            _knownNoticeIds.add(p.id);
          }
          return;
        }
        for (final p in list) {
          if (_knownNoticeIds.add(p.id) && p.author != uid) {
            final sender = person(p.author);
            _emit(
              LiveEvent(
                id: 'notice_${p.id}',
                kind: 'notice',
                title: 'Thông báo lớp 12A3',
                sender: sender.short,
                body: p.text.isEmpty
                    ? '${sender.short} vừa đăng thông báo'
                    : p.text,
                postId: p.id,
                avatar: sender.avatar,
              ),
            );
          }
        }
      },
    );
    _listen(
      access.collection('saved').orderBy('at', descending: true).snapshots(),
      (s) => saved = s.docs.map((d) => d.id).toSet(),
    );
    _listen(
      db
          .collection('stickers')
          .orderBy('at', descending: true)
          .limit(80)
          .snapshots(),
      (s) {
        final list = s.docs
            .map(ClassSticker.from)
            .where((item) => item.data.isNotEmpty)
            .toList();
        stickers = list;
        stickersById = {for (final item in list) item.id: item};
      },
    );
    _listen(
      db
          .collection('rooms')
          .where('people', arrayContains: uid)
          .snapshots(includeMetadataChanges: true),
      (s) {
        // A new room has no read permission until its first batch is committed.
        // Keep existing conversations visible during subsequent sends.
        final known = privateRooms.map((room) => room.id).toSet();
        final list =
            s.docs
                .where(
                  (d) => !d.metadata.hasPendingWrites || known.contains(d.id),
                )
                .map((d) => Conversation.from(d, uid))
                .toList()
              ..sort(
                (a, b) => (b.at?.millisecondsSinceEpoch ?? 0).compareTo(
                  a.at?.millisecondsSinceEpoch ?? 0,
                ),
              );
        privateRooms = list;
        if (s.metadata.isFromCache) return;
        if (!_seededPrivate) {
          _seededPrivate = true;
          for (final r in list) {
            _knownRoomLast[r.id] = r.last;
          }
          return;
        }
        for (final r in list) {
          if (_knownRoomLast[r.id] != r.last) {
            _knownRoomLast[r.id] = r.last;
            _notifyRoom(r);
          }
        }
      },
    );
    _listen(db.doc('rooms/class').snapshots(), (d) {
      final conv = d.exists ? Conversation.from(d, uid) : null;
      group = conv;
      if (d.metadata.isFromCache) return;
      if (!_seededGroup) {
        _seededGroup = true;
        if (conv != null) _knownRoomLast[conv.id] = conv.last;
        return;
      }
      if (conv != null && _knownRoomLast[conv.id] != conv.last) {
        _knownRoomLast[conv.id] = conv.last;
        _notifyRoom(conv);
      }
    });
  }

  void _emit(LiveEvent event) {
    if (!_closed && !events.isClosed) events.add(event);
  }

  void _notifyRoom(Conversation r) {
    if (r.author == uid || r.last.isEmpty) return;
    if (seen[r.id] == r.last) return;
    final sender = person(r.author);
    final isClass = r.id == 'class';
    if (bubblesEnabled) {
      pinnedBubbleRoom = r.id;
      bubbleDismissed = false;
    }
    unawaited(_emitChatWithPreview(r, sender, isClass));
  }

  Future<void> _emitChatWithPreview(
    Conversation r,
    Member sender,
    bool isClass,
  ) async {
    var body = 'Đã gửi tin nhắn mới';
    try {
      final snap = await db
          .collection('rooms')
          .doc(r.id)
          .collection('messages')
          .doc(r.last)
          .get();
      final d = snap.data();
      if (d != null) {
        final text = (d['text'] as String?)?.trim() ?? '';
        final sticker = (d['sticker'] as String?)?.trim() ?? '';
        if (text.isNotEmpty) {
          body = text;
        } else if (sticker.isNotEmpty) {
          body = 'Đã gửi một nhãn dán';
        } else if (d['photo'] != null) {
          body = 'Đã gửi một ảnh';
        }
      }
    } catch (e) {
      debugPrint('Room preview fetch skipped: $e');
    }
    _emit(
      LiveEvent(
        id: 'chat_${r.id}_${r.last}',
        kind: 'chat',
        title: isClass ? 'Nhóm lớp 12A3' : sender.name,
        sender: sender.short,
        body: isClass ? '${sender.short}: $body' : body,
        roomId: r.id,
        peerId: isClass ? null : r.other,
        avatar: sender.avatar,
      ),
    );
  }

  void setBubblesEnabled(bool value) {
    if (_closed || bubblesEnabled == value) return;
    bubblesEnabled = value;
    if (!value) pinnedBubbleRoom = null;
    seen['pref.bubbles'] = value ? '1' : '0';
    unawaited(prefs.setString(_key('pref.bubbles'), value ? '1' : '0'));
    changed();
  }

  void setAlertsEnabled(bool value) {
    if (_closed || alertsEnabled == value) return;
    alertsEnabled = value;
    seen['pref.alerts'] = value ? '1' : '0';
    unawaited(prefs.setString(_key('pref.alerts'), value ? '1' : '0'));
    changed();
  }

  void setActiveChatRoom(String? roomId) {
    activeChatRoom = roomId;
  }

  void pinBubble(String roomId) {
    if (_closed) return;
    bubblesEnabled = true;
    pinnedBubbleRoom = roomId;
    bubbleDismissed = false;
    changed();
  }

  void dismissBubble() {
    if (_closed) return;
    bubbleDismissed = true;
    pinnedBubbleRoom = null;
    changed();
  }

  void markRead(String room, String last) {
    if (_closed || seen[room] == last) return;
    seen[room] = last;
    unawaited(prefs.setString(_key(room), last));
    changed();
  }

  void markAlerts() {
    alertTime = [
      alertTime,
      ...alerts.map(
        (d) => dateOf(d.data()?['at'])?.millisecondsSinceEpoch ?? 0,
      ),
      ...notices.map((p) => p.at?.millisecondsSinceEpoch ?? 0),
    ].reduce(math.max);
    markRead('alerts', alertTime.toString());
  }

  Q posts({String? kind, String? author, bool photos = false}) {
    Q q = db.collection('posts');
    if (kind != null) q = q.where('kind', isEqualTo: kind);
    if (author != null) q = q.where('author', isEqualTo: author);
    if (photos) q = q.where('hasPhoto', isEqualTo: true);
    return q.orderBy('at', descending: true);
  }

  Future<String> publish({
    required String text,
    required String kind,
    required List<Uint8List> photos,
    Uint8List? video,
    Uint8List? poster,
    DateTime? day,
    bool pinned = false,
  }) async {
    final ref = db.collection('posts').doc();
    final batch = db.batch();
    if (video != null && video.length > maxClipBytes) {
      throw const UserIssue('Clip vượt quá 4,5 MiB.');
    }
    final chunks = video == null
        ? photos
        : [
            for (var start = 0; start < video.length; start += chunkSize)
              Uint8List.sublistView(
                video,
                start,
                math.min(video.length, start + chunkSize),
              ),
          ];
    final first = poster ?? photos.firstOrNull;
    final thumb = first == null
        ? null
        : await compressImage(first, previewBytes, 300);
    batch.set(ref, {
      'at': nowStamp,
      'author': uid,
      'text': text.trim(),
      'kind': kind,
      'files': chunks.length,
      'thumb': thumb == null ? null : Blob(thumb),
      'hasPhoto': photos.isNotEmpty,
      'when': day == null ? '' : isoDay(day),
      'hearts': <String, String>{},
    });
    for (var i = 0; i < chunks.length; i++) {
      batch.set(ref.collection('media').doc(i.toString()), {
        'index': i,
        'data': Blob(chunks[i]),
      });
    }
    if (kind == 'notice' && pinned) batch.update(settings, {'pin': ref.id});
    await batch.commit();
    return ref.id;
  }

  void _activity(WriteBatch batch, Post p, String target) {
    if (p.author == uid) return;
    batch.set(
      db.collection('access').doc(p.author).collection('alerts').doc(),
      {'at': nowStamp, 'by': uid, 'target': target, 'post': p.id},
    );
  }

  Future<void> react(Post p, String type) async {
    final previous = p.hearts[uid];
    final batch = db.batch();
    batch.update(p.ref, {
      'hearts.$uid': previous == type ? FieldValue.delete() : type,
    });
    if (previous == null) _activity(batch, p, 'heart');
    await batch.commit();
  }

  Future<void> comment(Post p, String msg, {String sticker = ''}) async {
    final ref = p.ref.collection('comments').doc();
    final batch = db.batch();
    final payload = <String, dynamic>{
      'author': uid,
      'text': msg.trim(),
      'at': nowStamp,
      if (sticker.isNotEmpty) 'sticker': sticker,
    };
    batch.set(ref, payload);
    _activity(batch, p, ref.id);
    await batch.commit();
  }

  Future<String> addSticker(Uint8List data, String label) async {
    if (data.isEmpty || data.length > stickerBytes) {
      throw const UserIssue('Nhãn dán vượt quá 96 KiB. Hãy thử ảnh khác.');
    }
    final cleanLabel = label.trim();
    final safeLabel = cleanLabel.length > 24
        ? cleanLabel.substring(0, 24)
        : cleanLabel;
    final ref = db.collection('stickers').doc();
    await ref.set({
      'author': uid,
      'at': nowStamp,
      'label': safeLabel,
      'data': Blob(data),
    });
    return ref.id;
  }

  Future<void> deleteSticker(String id) async {
    await db.collection('stickers').doc(id).delete();
    _stickerCache.remove(id);
  }

  Future<Uint8List?> readSticker(String id) {
    final existing = stickersById[id]?.data;
    if (existing != null) return Future.value(existing);
    final found = _stickerCache[id];
    if (found != null) return found;
    final future = db
        .collection('stickers')
        .doc(id)
        .get()
        .then((d) => bytesOf(d.data()?['data']))
        .catchError((Object e) {
          debugPrint('readSticker($id) failed: $e');
          _stickerCache.remove(id);
          return null;
        });
    _stickerCache[id] = future;
    return future;
  }

  Future<void> save(String id) async {
    final ref = access.collection('saved').doc(id);
    if (saved.contains(id)) {
      await ref.delete();
    } else {
      await ref.set({'at': nowStamp});
    }
  }

  Future<void> remove(Post p) async {
    // Remove subcollections before their parent disappears.
    final comments = p.ref.collection('comments');
    while (true) {
      final page = await comments
          .limit(350)
          .get(const GetOptions(source: Source.server));
      if (page.docs.isEmpty) break;
      final batch = db.batch();
      for (final d in page.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
      if (page.docs.length < 350) break;
    }
    await db.runTransaction((tx) async {
      final data = await tx.get(settings);
      if (data.data()?['pin'] == p.id && admin) {
        tx.update(settings, {'pin': ''});
      }
      for (var i = 0; i < p.files; i++) {
        tx.delete(p.ref.collection('media').doc(i.toString()));
      }
      tx.delete(p.ref);
    });
    _media.removeWhere((key, _) => key.startsWith('${p.id}/'));
  }

  Future<void> send(
    String? to,
    String text,
    Uint8List? image,
    String reply, {
    String sticker = '',
  }) async {
    final room = to == null ? 'class' : roomFor(uid, to);
    final ref = db.collection('rooms').doc(room);
    final message = ref.collection('messages').doc();
    final batch = db.batch();
    batch.set(ref, {
      'people': to == null ? <String>[] : ([uid, to]..sort()),
      'at': nowStamp,
      'last': message.id,
      'author': uid,
    });
    batch.set(message, {
      'author': uid,
      'at': nowStamp,
      'text': text.trim(),
      'photo': image == null ? null : Blob(image),
      'reply': reply,
      'recalled': false,
      if (sticker.isNotEmpty) 'sticker': sticker,
    });
    await batch.commit();
  }

  final _media = <String, Future<Uint8List>>{};
  Future<Uint8List> readPart(Post p, int i) {
    final key = '${p.id}/$i';
    final found = _media.remove(key);
    if (_media.length >= 24) _media.remove(_media.keys.first);
    final result = found ?? _retrieve(p, i, key);
    _media[key] = result;
    return result;
  }

  Future<Uint8List> _retrieve(Post p, int i, String key) async {
    try {
      final s = await p.ref.collection('media').doc(i.toString()).get();
      final v = bytesOf(s.data()?['data']);
      if (v == null) throw const UserIssue('Không tìm thấy tệp này.');
      return v;
    } catch (_) {
      _media.remove(key);
      rethrow;
    }
  }

  Future<Uint8List> readClip(Post p) async {
    final chunks = await Future.wait([
      for (var i = 0; i < p.files; i++) readPart(p, i),
    ]);
    final out = BytesBuilder(copy: false);
    for (final part in chunks) {
      out.add(part);
    }
    return out.takeBytes();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _media.clear();
    _stickerCache.clear();
    if (!events.isClosed) unawaited(events.close());
    unawaited(
      purgeClips().catchError((Object e) {
        debugPrint('purgeClips failed: $e');
      }),
    );
    await Future.wait([for (final sub in _subs) sub.cancel()]);
    _subs.clear();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }
}
