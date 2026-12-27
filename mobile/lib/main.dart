import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_lucide/flutter_lucide.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend.dart';
import 'chat_bubble.dart';
import 'core.dart';
import 'design.dart';
import 'home.dart';
import 'install_apple.dart';
import 'password_page.dart';
import 'platform_media.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const A3App());
}

class A3App extends StatelessWidget {
  const A3App({super.key, this.home});
  final Widget? home;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'A3 • 12A3',
    theme: theme(),
    debugShowCheckedModeBanner: false,
    locale: const Locale('vi'),
    supportedLocales: const [Locale('vi')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home ?? const _Start(),
  );
}

class _Start extends StatefulWidget {
  const _Start();
  @override
  State<_Start> createState() => _StartState();
}

class _StartState extends State<_Start> {
  late Future<void> init = initialize();
  bool returning = false;
  Future<void> initialize() async {
    // Decode the WebP while Firebase starts. Some WebKit versions defer a
    // standalone image repaint until a gesture if it arrives after the form.
    await Future.wait([
      bootstrap(),
      if (kIsWeb)
        precacheImage(
          const AssetImage('assets/campus.webp'),
          context,
          onError: (_, _) {},
        ).timeout(const Duration(seconds: 6), onTimeout: () {}),
    ]);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: init,
    builder: (ctx, s) {
      if (s.hasError) {
        return Problem(
          title: explain(s.error!),
          retry: () => setState(() => init = initialize()),
        );
      }
      if (s.connectionState != ConnectionState.done) return const Waiting();
      return StreamBuilder<User?>(
        stream: auth.authStateChanges(),
        builder: (ctx, data) {
          if (data.connectionState == ConnectionState.waiting) {
            return const Waiting();
          }
          final user = data.data;
          if (user == null) {
            return LoginPage(onLogin: login, returning: returning);
          }
          return _SignedIn(
            key: ValueKey(user.uid),
            id: user.uid,
            onMode: (value) => returning = value,
          );
        },
      );
    },
  );
}

class _SignedIn extends StatefulWidget {
  const _SignedIn({super.key, required this.id, required this.onMode});
  final String id;
  final ValueChanged<bool> onMode;
  @override
  State<_SignedIn> createState() => _SignedInState();
}

class _SignedInState extends State<_SignedIn> {
  late ClassStore store;
  final nav = GlobalKey<NavigatorState>();
  Timer? timeout;
  bool slow = false;
  bool leaving = false, sealing = false;
  String? signOutError;
  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    slow = false;
    store = ClassStore(widget.id, SharedPreferencesAsync());
    unawaited(store.start());
    timeout = Timer(const Duration(seconds: 15), () {
      if (mounted && !store.allowed) setState(() => slow = true);
    });
  }

  void again() {
    timeout?.cancel();
    store.dispose();
    setState(_init);
  }

  Future<void> savePassword(String? current, String next) async {
    try {
      await replacePassword(
        uid: widget.id,
        current: current,
        next: next,
        beforeCutoff: () async {
          if (!mounted) throw const UserIssue('Hãy đăng nhập lại.');
          timeout?.cancel();
          widget.onMode(true);
          setState(() => sealing = true);
          // Release private page streams before invalidating this session.
          await Future.wait([
            store.close(),
            WidgetsBinding.instance.endOfFrame,
          ]);
        },
      );
      if (mounted) {
        sealing = false;
        again();
      }
    } catch (e) {
      if (!sealing) rethrow;
      if (mounted) {
        setState(() {
          sealing = false;
          signOutError = explain(e);
        });
      }
    }
  }

  Future<void> leave() async {
    if (leaving || sealing) return;
    widget.onMode(!store.needsPassword || signOutError != null);
    timeout?.cancel();
    setState(() {
      leaving = true;
      signOutError = null;
    });
    // Disposing the private navigator also cancels page-level streams.
    // Firebase must keep the current user until those reads have stopped.
    try {
      await Future.wait([store.close(), WidgetsBinding.instance.endOfFrame]);
      if (mounted && auth.currentUser?.uid == widget.id) await auth.signOut();
    } catch (error) {
      if (mounted) {
        setState(() {
          leaving = false;
          signOutError = explain(error);
        });
      }
    }
  }

  @override
  void dispose() {
    timeout?.cancel();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClassScope(
    store: store,
    onSignOut: leave,
    onPassword: savePassword,
    child: Builder(
      builder: (context) {
        if (leaving || sealing) return const Waiting();
        if (signOutError != null) {
          return Problem(title: signOutError!, signOut: leave);
        }
        final s = of(context);
        if (s.revoked) {
          return Problem(
            title: 'Tài khoản này chưa được phép vào lớp.',
            signOut: leave,
          );
        }
        if (s.oldSession) {
          return Problem(
            title: 'Mật khẩu đã thay đổi. Hãy đăng nhập lại.',
            signOut: leave,
          );
        }
        if (s.needsPassword && s.failure == null) {
          return PasswordPage(save: savePassword, onSignOut: leave);
        }
        if (!s.allowed || s.failure != null) {
          if (s.failure != null || slow) {
            return Problem(
              title: s.failure != null
                  ? explain(s.failure!)
                  : 'Chưa kết nối được với lớp.',
              retry: again,
              signOut: leave,
            );
          }
          return const Waiting();
        }
        // All private routes live under this navigator and disappear on logout.
        return ColoredBox(
          color: const Color(0xffe5ebf6),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: NavigatorPopHandler<Object?>(
                onPopWithResult: (_) {
                  nav.currentState?.maybePop();
                },
                child: AppNotifyAndBubbleShell(
                  nav: nav,
                  child: Navigator(
                    key: nav,
                    onGenerateRoute: (_) =>
                        MaterialPageRoute<void>(builder: (_) => const Home()),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

class Waiting extends StatelessWidget {
  const Waiting({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Logo(104), SizedBox(height: 25), Busy()],
      ),
    ),
  );
}

class Problem extends StatelessWidget {
  const Problem({super.key, required this.title, this.retry, this.signOut});
  final String title;
  final VoidCallback? retry;
  final VoidCallback? signOut;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Empty(
        icon: LucideIcons.wifi_off,
        title: title,
        action: Column(
          children: [
            if (retry != null)
              FilledButton(onPressed: retry, child: const Text('Thử lại')),
            if (signOut != null)
              TextButton(onPressed: signOut, child: const Text('Đăng xuất')),
          ],
        ),
      ),
    ),
  );
}

typedef LoginCallback = Future<void> Function(
  String name,
  String number,
  String? password,
);

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.onLogin, this.returning = false});
  final LoginCallback onLogin;
  final bool returning;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final name = TextEditingController(), sbd = TextEditingController();
  final password = TextEditingController();
  late bool returning = widget.returning;
  final form = GlobalKey<FormState>();
  bool busy = false, hideNumber = true;
  String? error;
  @override
  void dispose() {
    for (final v in [name, sbd, password]) {
      v.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onLogin(
        name.text.trim(),
        sbd.text,
        returning ? password.text : null,
      );
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void clearError(String _) {
    if (error != null) setState(() => error = null);
  }

  void mode(bool existing) {
    if (busy || existing == returning) return;
    FocusScope.of(context).unfocus();
    setState(() {
      password.clear();
      returning = existing;
      error = null;
    });
  }

  Widget _choice(bool existing) {
    final active = returning == existing;
    return Expanded(
      child: Semantics(
        selected: active,
        child: TextButton(
          style: TextButton.styleFrom(
            shape: shape(12),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            minimumSize: const Size(0, 41),
            backgroundColor: active ? Colors.white : Colors.transparent,
          ),
          onPressed: busy ? null : () => mode(existing),
          child: Text(
            existing ? 'Đã có mật khẩu' : 'Lần đầu vào lớp',
            textAlign: TextAlign.center,
            style: ts(13, w: 700, color: active ? blue : muted),
          ),
        ),
      ),
    );
  }

  Widget _panel(double pad) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    padding: EdgeInsets.fromLTRB(pad, 22, pad, 16),
    child: Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Logo(54),
              gap(13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Chào 12A3!', style: ts(27, w: 800, spacing: -1)),
                    gap(2),
                    Text(
                      'THPT Lưu Hữu Phước • Cần Thơ',
                      style: ts(12.5, color: muted, w: 500),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (localHost.isNotEmpty) ...[
            gap(16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: pale, borderRadius: radius(14)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bản thử cục bộ', style: ts(14, w: 700, color: blue)),
                  gap(4),
                  Text(
                    'Chỉ dùng tài khoản mẫu. Đừng nhập thông tin thật của lớp.',
                    style: ts(13),
                  ),
                  gap(6),
                  OutlinedButton(
                    onPressed: busy
                        ? null
                        : () {
                            name.text = 'Bạn Thử Nghiệm';
                            sbd.text = '00000000';
                            clearError('');
                            submit();
                          },
                    child: const Text('Dùng tài khoản thử'),
                  ),
                ],
              ),
            ),
          ],
          if (appleBrowser && !installedWebApp) ...[
            gap(15),
            const InstallAppleBanner(),
          ],
          gap(18),
          Container(
            decoration: BoxDecoration(
              color: const Color(0xffedf1f8),
              borderRadius: radius(16),
            ),
            padding: const EdgeInsets.all(4),
            child: Row(children: [_choice(false), _choice(true)]),
          ),
          gap(17),
          _label('Họ và tên'),
          gap(7),
          TextFormField(
            key: const ValueKey('name'),
            controller: name,
            enabled: !busy,
            onChanged: clearError,
            textCapitalization: TextCapitalization.words,
            autocorrect: false,
            textInputAction: TextInputAction.next,
            decoration: field(
              'Họ tên có dấu hoặc không',
              LucideIcons.user_round,
            ),
            validator: (v) =>
                fold(v ?? '').length < 3 ? 'Nhập đầy đủ họ và tên.' : null,
          ),
          gap(15),
          _label('Số báo danh'),
          gap(7),
          TextFormField(
            key: const ValueKey('sbd'),
            controller: sbd,
            enabled: !busy,
            onChanged: clearError,
            keyboardType: TextInputType.number,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: hideNumber,
            textInputAction: returning
                ? TextInputAction.next
                : TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!returning) submit();
            },
            autofillHints: null,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            decoration: field('Nhập đủ 8 chữ số', LucideIcons.hash).copyWith(
              suffixIcon: IconButton(
                tooltip: hideNumber ? 'Hiện số báo danh' : 'Ẩn số báo danh',
                onPressed: () => setState(() => hideNumber = !hideNumber),
                icon: Icon(
                  hideNumber ? LucideIcons.eye : LucideIcons.eye_off,
                  size: 20,
                ),
              ),
            ),
            validator: (v) =>
                v?.length == 8 ? null : 'Số báo danh gồm 8 chữ số.',
          ),
          if (returning) ...[
            gap(15),
            _label('Mật khẩu'),
            gap(7),
            PasswordField(
              key: const ValueKey('password'),
              controller: password,
              label: 'Nhập mật khẩu của bạn',
              enabled: !busy,
              onChanged: clearError,
              onSubmit: submit,
              validator: (v) =>
                  (v ?? '').isEmpty ? 'Nhập mật khẩu của bạn.' : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: busy
                    ? null
                    : () => showDialog<void>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Quên mật khẩu?'),
                          content: const Text(
                            'Liên hệ trực tiếp quản trị lớp để xác nhận danh tính và đặt lại mật khẩu. Đừng gửi mật khẩu cũ cho ai.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Đã hiểu'),
                            ),
                          ],
                        ),
                      ),
                child: const Text('Quên mật khẩu?'),
              ),
            ),
          ] else ...[
            gap(8),
            Text(
              'Dùng SBD trong danh sách lớp, khác với số thứ tự. Bạn sẽ đặt mật khẩu ở bước tiếp theo.',
              style: ts(12, color: muted),
            ),
          ],
          if (error != null) ...[
            gap(10),
            Semantics(
              liveRegion: true,
              child: Text(error!, style: ts(13, color: danger, w: 600)),
            ),
          ],
          gap(returning ? 6 : 19),
          Container(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: blue.withValues(alpha: .2),
                  blurRadius: 18,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: SizedBox(
              width: double.infinity,
              height: 55,
              child: FilledButton(
                onPressed: busy ? null : submit,
                child: busy
                    ? const Busy()
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(returning ? 'Vào lớp' : 'Tiếp tục'),
                          gap(10),
                          const Icon(LucideIcons.arrow_right, size: 20),
                        ],
                      ),
              ),
            ),
          ),
          gap(15),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(LucideIcons.shield_check, color: muted, size: 15),
              gap(6),
              Flexible(
                child: Text(
                  'Chỉ dành cho 45 thành viên 12A3',
                  style: ts(12, color: muted, w: 500),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  Widget _label(String s) => Text(s, style: ts(13.5, w: 700));
  Widget _hero({required bool compact}) => Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(
        color: const Color(0xff1553d2),
        child: Image.asset(
          'assets/campus.webp',
          fit: BoxFit.cover,
          alignment: const Alignment(0, -.36),
        ),
      ),
      const Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: 66,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x50082866), Color(0x00082866)],
            ),
          ),
        ),
      ),
      Positioned(
        top: 10,
        left: 21,
        child: SafeArea(
          bottom: false,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const WordMark(light: true),
              if (!compact) ...[
                gap(9),
                Container(height: 18, width: 1, color: Colors.white54),
                gap(10),
                Text(
                  '2026 – 2027',
                  style: ts(12.5, w: 700, color: Colors.white),
                ),
              ],
            ],
          ),
        ),
      ),
      if (appleBrowser && !installedWebApp)
        const Positioned(
          top: 8,
          right: 16,
          child: SafeArea(bottom: false, child: InstallApple()),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 840;
          if (wide) {
            return Row(
              children: [
                Expanded(
                  flex: 11,
                  child: ColoredBox(
                    color: const Color(0xff1553d2),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: SizedBox(
                            height: mathMin(c.maxHeight, c.maxWidth * .42),
                            width: double.infinity,
                            child: Image.asset(
                              'assets/campus.webp',
                              fit: BoxFit.cover,
                              alignment: Alignment.bottomCenter,
                            ),
                          ),
                        ),
                        Positioned(
                          top: 30,
                          left: 38,
                          child: const WordMark(light: true),
                        ),
                        if (appleBrowser && !installedWebApp)
                          const Positioned(
                            top: 21,
                            right: 26,
                            child: InstallApple(),
                          ),
                        if (c.maxHeight > 500)
                          Positioned(
                            top: mathMin(c.maxHeight * .17, 145),
                            left: 40,
                            right: 20,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Một lớp mình,',
                                  style: ts(
                                    c.maxWidth < 1100 ? 35 : 49,
                                    w: 800,
                                    color: Colors.white,
                                    spacing: -2,
                                  ),
                                ),
                                Text(
                                  'bao kỷ niệm.',
                                  style: ts(
                                    c.maxWidth < 1100 ? 35 : 49,
                                    w: 800,
                                    color: yellow,
                                    spacing: -2,
                                  ),
                                ),
                                gap(14),
                                Text(
                                  'NIÊN KHÓA   •   2026 – 2027',
                                  style: ts(
                                    12,
                                    w: 700,
                                    color: Colors.white,
                                    spacing: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  flex: 9,
                  child: Center(
                    child: SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 474),
                        child: _panel(36),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          final h =
              (MediaQuery.sizeOf(context).height - (returning ? 550 : 466))
                  .clamp(166.0, 392.0);
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 650),
                child: SafeArea(
                  top: false,
                  child: Stack(
                    children: [
                      SizedBox(
                        height: h,
                        child: _hero(compact: h < 240 || c.maxWidth < 350),
                      ),
                      Padding(
                        padding: EdgeInsets.only(top: h - 31),
                        child: _panel(c.maxWidth < 360 ? 19 : 25),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

double mathMin(double a, double b) => a < b ? a : b;
