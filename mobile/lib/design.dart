import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';

const blue = Color(0xff1855e8),
    ink = Color(0xff101d38),
    muted = Color(0xff63728c),
    yellow = Color(0xffffd454),
    pale = Color(0xffedf3ff),
    paper = Color(0xfff3f5fa),
    hair = Color(0xffe5eaf2),
    danger = Color(0xffc42d48);
const _weights = {
  400: FontWeight.w400,
  500: FontWeight.w500,
  600: FontWeight.w600,
  700: FontWeight.w700,
  800: FontWeight.w800,
};
TextStyle ts(
  double size, {
  int w = 400,
  Color color = ink,
  double? spacing,
  double h = 1.37,
}) => TextStyle(
  fontFamily: 'BeVietnam',
  fontWeight: _weights[w],
  fontSize: size,
  height: h,
  letterSpacing: spacing ?? (size >= 17 ? -.4 : -.1),
  color: color,
);
SizedBox gap(double s) => SizedBox(height: s, width: s);
BorderRadius radius([double r = 16]) => BorderRadius.circular(r);
RoundedRectangleBorder shape([double r = 16]) =>
    RoundedRectangleBorder(borderRadius: radius(r));
ThemeData theme() {
  final scheme = ColorScheme.fromSeed(seedColor: blue, surface: Colors.white)
      .copyWith(
        primary: blue,
        onPrimary: Colors.white,
        onSurface: ink,
        secondary: blue,
        error: danger,
        outlineVariant: hair,
      );
  final border = OutlineInputBorder(
    borderRadius: radius(15),
    borderSide: const BorderSide(color: hair),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'BeVietnam',
    scaffoldBackgroundColor: Colors.white,
    colorScheme: scheme,
    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.white,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: ts(20, w: 800),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    iconTheme: const IconThemeData(color: ink, size: 22),
    dividerTheme: const DividerThemeData(color: hair, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: const Color(0xfff6f8fc),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: blue, width: 1.5),
      ),
      hintStyle: ts(14, color: muted),
      prefixIconColor: muted,
      suffixIconColor: muted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: ts(14, w: 700)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        textStyle: ts(15, w: 700),
        shape: shape(16),
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 22),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      showDragHandle: true,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      contentTextStyle: ts(14, color: Colors.white, w: 500),
      shape: shape(14),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      titleTextStyle: ts(19, w: 800),
      contentTextStyle: ts(14, color: muted, h: 1.55),
      shape: shape(23),
    ),
  );
}

InputDecoration field(String hint, IconData icon) => InputDecoration(
  hintText: hint,
  prefixIcon: Icon(icon, size: 20),
  prefixIconConstraints: const BoxConstraints(minWidth: 48),
);

class ClassScope extends InheritedNotifier<ClassStore> {
  const ClassScope({
    super.key,
    required ClassStore store,
    required this.onSignOut,
    required this.onPassword,
    required super.child,
  }) : super(notifier: store);
  final Future<void> Function() onSignOut;
  final Future<void> Function(String?, String) onPassword;

  static Future<void> Function(String?, String) password(
    BuildContext context,
  ) => context.getInheritedWidgetOfExactType<ClassScope>()!.onPassword;

  static Future<void> signOut(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ClassScope>()!.onSignOut();
}

ClassStore of(BuildContext context) =>
    context.dependOnInheritedWidgetOfExactType<ClassScope>()!.notifier!;
ClassStore read(BuildContext context) =>
    context.getInheritedWidgetOfExactType<ClassScope>()!.notifier!;
void toast(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> handle(
  BuildContext context,
  Future<void> Function() task, {
  String? success,
}) async {
  try {
    await task();
    if (context.mounted && success != null) toast(context, success);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, explain(e));
    return false;
  }
}

Future<T?> push<T>(BuildContext context, Widget page, {bool full = false}) =>
    Navigator.of(context).push<T>(
      MaterialPageRoute<T>(builder: (_) => page, fullscreenDialog: full),
    );
Future<bool> confirm(
  BuildContext context,
  String title,
  String message, {
  String button = 'Xóa',
  bool negative = true,
}) async =>
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              button,
              style: TextStyle(color: negative ? danger : blue),
            ),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> editText(
  BuildContext context, {
  required String title,
  String value = '',
  String hint = '',
  int max = 500,
  String action = 'Lưu',
  bool optional = false,
}) async {
  final c = TextEditingController(text: value);
  final result = await showDialog<String>(
    context: context,
    useRootNavigator: false,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLines: 5,
        minLines: 2,
        maxLength: max,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Hủy'),
        ),
        TextButton(
          onPressed: () {
            if (optional || c.text.trim().isNotEmpty) {
              Navigator.pop(ctx, c.text.trim());
            }
          },
          child: Text(action),
        ),
      ],
    ),
  );
  return result;
}

typedef Choice = (IconData, String, VoidCallback);
Future<void> choices(
  BuildContext context,
  String title,
  List<Choice> items,
) async {
  final choice = await showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 13),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Text(title, style: ts(19, w: 800)),
              ),
              for (int i = 0; i < items.length; i++)
                ListTile(
                  shape: shape(13),
                  leading: Icon(
                    items[i].$1,
                    color: items[i].$1 == LucideIcons.trash ? danger : blue,
                  ),
                  title: Text(items[i].$2, style: ts(15, w: 600)),
                  onTap: () => Navigator.pop(ctx, i),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (context.mounted && choice != null) items[choice].$3();
}

class Busy extends StatelessWidget {
  const Busy({super.key, this.size = 22, this.color = blue});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
    ),
  );
}

class Logo extends StatelessWidget {
  final double size;
  const Logo(this.size, {super.key});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/logo.png',
    semanticLabel: 'Logo lớp 12A3',
    width: size,
    height: size,
    filterQuality: FilterQuality.high,
  );
}

class WordMark extends StatelessWidget {
  const WordMark({super.key, this.light = false});
  final bool light;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        'A3',
        style: ts(
          34,
          w: 800,
          color: light ? Colors.white : blue,
          spacing: -2.2,
          h: 1.14,
        ),
      ),
      const Padding(
        padding: EdgeInsets.only(left: 3, top: 15),
        child: CircleAvatar(radius: 4.3, backgroundColor: yellow),
      ),
    ],
  );
}

class Face extends StatelessWidget {
  const Face(this.person, {super.key, this.size = 42, this.onTap});
  final Member person;
  final double size;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    const pairs = [
      (0xff2254cb, 0xffe1ecff),
      (0xffaf4e20, 0xffffe9d2),
      (0xff6e41c2, 0xffeee5ff),
      (0xff06755e, 0xffd3f5ed),
      (0xffbb3b68, 0xffffe4ed),
    ];
    final p = pairs[person.number % pairs.length];
    final disc = CircleAvatar(
      radius: size / 2,
      backgroundColor: Color(p.$2),
      foregroundImage: person.avatar == null
          ? null
          : MemoryImage(person.avatar!),
      onForegroundImageError: person.avatar == null ? null : (_, _) {},
      child: Text(
        person.initials,
        style: ts(size * .34, w: 800, color: Color(p.$1)),
      ),
    );
    return Semantics(
      label: person.name,
      button: onTap != null,
      child: GestureDetector(onTap: onTap, child: disc),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton(
    this.icon,
    this.label,
    this.onTap, {
    super.key,
    this.dot = false,
    this.dark = false,
    this.size = 41,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool dot, dark;
  final double size;
  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: dot,
    smallSize: 10,
    backgroundColor: const Color(0xfffb4057),
    alignment: const Alignment(.72, -.83),
    child: IconButton(
      tooltip: label,
      style: IconButton.styleFrom(
        backgroundColor: dark ? Colors.white.withValues(alpha: .14) : paper,
        foregroundColor: dark ? Colors.white : ink,
        minimumSize: Size.square(size),
        fixedSize: Size.square(size),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: EdgeInsets.zero,
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 21),
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
    this.dark = false,
  });
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;
  final bool dark;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 31),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 67,
            height: 67,
            decoration: BoxDecoration(
              color: dark ? Colors.white12 : pale,
              borderRadius: radius(23),
            ),
            child: Icon(icon, size: 30, color: dark ? yellow : blue),
          ),
          gap(16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: ts(17.5, w: 800, color: dark ? Colors.white : ink),
          ),
          if (body != null) ...[
            gap(7),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                body!,
                textAlign: TextAlign.center,
                style: ts(13.5, color: dark ? Colors.white70 : muted, h: 1.55),
              ),
            ),
          ],
          if (action != null) ...[gap(17), action!],
        ],
      ),
    ),
  );
}

class PhotoView extends StatelessWidget {
  const PhotoView(this.bytes, {super.key, this.fit = BoxFit.cover});
  final Uint8List bytes;
  final BoxFit fit;
  @override
  Widget build(BuildContext context) => Image.memory(
    bytes,
    fit: fit,
    width: double.infinity,
    height: double.infinity,
    gaplessPlayback: true,
    errorBuilder: (_, _, _) =>
        const Center(child: Icon(LucideIcons.image_off, color: muted)),
  );
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.trailing, this.pad = 16});
  final String title;
  final Widget? trailing;
  final double pad;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(pad, 12, pad, 10),
    child: Row(
      children: [
        Expanded(child: Text(title, style: ts(18, w: 800))),
        ?trailing,
      ],
    ),
  );
}

class Tag extends StatelessWidget {
  final String text;
  final Color color, bg;
  final IconData? icon;
  const Tag(
    this.text, {
    super.key,
    this.color = blue,
    this.bg = pale,
    this.icon,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: bg, borderRadius: radius(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 13, color: color), gap(5)],
        Text(text, style: ts(11.5, w: 700, color: color)),
      ],
    ),
  );
}
