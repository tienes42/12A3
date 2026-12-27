import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'core.dart';
import 'design.dart';

typedef SavePassword = Future<void> Function(String? current, String next);

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.enabled,
    required this.validator,
    required this.onChanged,
    this.onSubmit,
    this.newPassword = false,
  });

  final TextEditingController controller;
  final String label;
  final bool enabled, newPassword;
  final FormFieldValidator<String> validator;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmit;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool hidden = true;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    enabled: widget.enabled,
    onChanged: widget.onChanged,
    autocorrect: false,
    enableSuggestions: false,
    obscureText: hidden,
    keyboardType: TextInputType.visiblePassword,
    smartDashesType: SmartDashesType.disabled,
    smartQuotesType: SmartQuotesType.disabled,
    autofillHints: [
      widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    textInputAction: widget.onSubmit == null
        ? TextInputAction.next
        : TextInputAction.done,
    onFieldSubmitted: (_) => widget.onSubmit?.call(),
    decoration: field(widget.label, LucideIcons.lock_keyhole).copyWith(
      suffixIcon: IconButton(
        tooltip: hidden ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
        onPressed: widget.enabled
            ? () => setState(() => hidden = !hidden)
            : null,
        icon: Icon(hidden ? LucideIcons.eye : LucideIcons.eye_off, size: 20),
      ),
    ),
    validator: widget.validator,
  );
}

class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key, required this.save, this.onSignOut});

  final SavePassword save;
  // On first entry, the only exits are saving a password and signing out.
  final Future<void> Function()? onSignOut;

  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> {
  final form = GlobalKey<FormState>();
  final current = TextEditingController();
  final next = TextEditingController();
  final repeat = TextEditingController();
  bool busy = false;
  String? error;
  bool get first => widget.onSignOut != null;

  @override
  void dispose() {
    for (final c in [current, next, repeat]) {
      c.dispose();
    }
    super.dispose();
  }

  void clear(String _) {
    if (error != null) setState(() => error = null);
  }

  Future<void> submit() async {
    if (busy || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save(first ? null : current.text, next.text);
      TextInput.finishAutofillContext(shouldSave: true);
    } catch (e) {
      if (mounted) setState(() => error = explain(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy && !first,
    child: Scaffold(
      backgroundColor: paper,
      appBar: first ? null : AppBar(title: const Text('Đổi mật khẩu')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 430),
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: radius(28),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0c172c57),
                    blurRadius: 32,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: AutofillGroup(
                onDisposeAction: AutofillContextAction.cancel,
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Logo(56),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: pale,
                              borderRadius: radius(30),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.shield_check,
                                  color: blue,
                                  size: 17,
                                ),
                                gap(6),
                                Text(
                                  'Tài khoản A3',
                                  style: ts(12, color: blue, w: 700),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      gap(20),
                      Text(
                        first ? 'Đặt mật khẩu' : 'Chọn mật khẩu mới',
                        style: ts(25, w: 800, spacing: -.8),
                      ),
                      gap(7),
                      Text(
                        first
                            ? 'Đặt mật khẩu trước khi vào lớp. Lần sau, bạn sẽ dùng mật khẩu này cùng họ tên và SBD.'
                            : 'Sau khi đổi, các thiết bị khác cần đăng nhập lại bằng mật khẩu mới.',
                        style: ts(14, color: muted, h: 1.5),
                      ),
                      if (!first) ...[
                        gap(21),
                        Text('Mật khẩu hiện tại', style: ts(13.5, w: 700)),
                        gap(7),
                        PasswordField(
                          key: const ValueKey('currentPassword'),
                          controller: current,
                          label: 'Nhập mật khẩu hiện tại',
                          enabled: !busy,
                          onChanged: clear,
                          validator: (v) => (v ?? '').isEmpty
                              ? 'Nhập mật khẩu hiện tại.'
                              : null,
                        ),
                      ],
                      gap(21),
                      Text('Mật khẩu mới', style: ts(13.5, w: 700)),
                      gap(7),
                      PasswordField(
                        key: const ValueKey('newPassword'),
                        controller: next,
                        label: 'Tạo mật khẩu',
                        enabled: !busy,
                        onChanged: clear,
                        newPassword: true,
                        validator: (v) =>
                            !first &&
                                v == current.text &&
                                current.text.isNotEmpty
                            ? 'Chọn mật khẩu khác mật khẩu cũ.'
                            : passwordIssue(v ?? ''),
                      ),
                      gap(7),
                      Text(
                        'Ít nhất 10 ký tự, gồm cả chữ và số. Đừng dùng SBD hoặc ngày sinh.',
                        style: ts(12, color: muted),
                      ),
                      gap(18),
                      Text('Xác nhận mật khẩu', style: ts(13.5, w: 700)),
                      gap(7),
                      PasswordField(
                        key: const ValueKey('confirmPassword'),
                        controller: repeat,
                        label: 'Nhập lại mật khẩu mới',
                        enabled: !busy,
                        onChanged: clear,
                        newPassword: true,
                        onSubmit: submit,
                        validator: (v) => v == next.text && next.text.isNotEmpty
                            ? null
                            : 'Hai mật khẩu chưa khớp.',
                      ),
                      if (error != null) ...[
                        gap(13),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            error!,
                            style: ts(13, color: danger, w: 600),
                          ),
                        ),
                      ],
                      gap(23),
                      FilledButton(
                        onPressed: busy ? null : submit,
                        child: busy
                            ? const Busy()
                            : Text(
                                first ? 'Lưu và vào lớp' : 'Lưu mật khẩu mới',
                              ),
                      ),
                      if (first) ...[
                        gap(7),
                        TextButton(
                          onPressed: busy ? null : widget.onSignOut,
                          child: const Text('Dùng tài khoản khác'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
