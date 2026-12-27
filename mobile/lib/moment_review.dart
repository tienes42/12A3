import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lucide/flutter_lucide.dart';

import 'backend.dart';
import 'design.dart';

class MomentReview extends StatefulWidget {
  const MomentReview({super.key, required this.bytes, required this.publish});
  final Uint8List bytes;
  final Future<void> Function(String) publish;
  @override
  State<MomentReview> createState() => _MomentReviewState();
}

class _MomentReviewState extends State<MomentReview> {
  final caption = TextEditingController();
  bool sending = false;
  String? error;

  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (sending) return;
    FocusScope.of(context).unfocus();
    setState(() {
      sending = true;
      error = null;
    });
    try {
      await widget.publish(caption.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          sending = false;
          error = explain(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending,
    child: AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: const Color(0xff070c18),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) {
              final side = math.min(
                c.maxWidth - 24,
                math.max(196.0, c.maxHeight - 227),
              );
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(13, 7, 13, 10),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Chụp lại',
                              onPressed: sending
                                  ? null
                                  : () => Navigator.pop(context, false),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white12,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(LucideIcons.x),
                            ),
                            Expanded(
                              child: Text(
                                'Khoảnh khắc',
                                style: ts(18, color: Colors.white, w: 800),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            const SizedBox(width: 48),
                          ],
                        ),
                      ),
                      SizedBox.square(
                        dimension: side,
                        child: ClipRRect(
                          borderRadius: radius(math.min(40, side * .11)),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              PhotoView(widget.bytes),
                              const IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black45,
                                      ],
                                      stops: [.55, 1],
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 16,
                                left: 15,
                                right: 15,
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: side * .85,
                                    ),
                                    child: TextField(
                                      key: const ValueKey('momentCaption'),
                                      controller: caption,
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      minLines: 1,
                                      maxLength: 180,
                                      enabled: !sending,
                                      textCapitalization:
                                          TextCapitalization.sentences,
                                      textInputAction: TextInputAction.done,
                                      cursorColor: yellow,
                                      style: ts(
                                        15,
                                        color: Colors.white,
                                        w: 600,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Thêm chú thích…',
                                        hintStyle: ts(
                                          14,
                                          color: Colors.white,
                                          w: 600,
                                        ),
                                        filled: true,
                                        fillColor: Colors.black54,
                                        counterText: '',
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              horizontal: 15,
                                              vertical: 12,
                                            ),
                                        border: OutlineInputBorder(
                                          borderRadius: radius(26),
                                          borderSide: BorderSide.none,
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: radius(26),
                                          borderSide: BorderSide.none,
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: radius(26),
                                          borderSide: const BorderSide(
                                            color: yellow,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 15, 20, 17),
                        child: Column(
                          children: [
                            Text(
                              'Hiện 24 giờ trong Khoảnh khắc\nvà lưu vào Ảnh chung của lớp.',
                              textAlign: TextAlign.center,
                              style: ts(
                                13,
                                color: Colors.white70,
                                w: 500,
                                h: 1.6,
                              ),
                            ),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 9),
                                child: Text(
                                  error!,
                                  style: ts(13, color: const Color(0xffffacb5)),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            gap(17),
                            FilledButton.icon(
                              key: const ValueKey('sendMoment'),
                              onPressed: sending ? null : send,
                              style: FilledButton.styleFrom(
                                shape: const StadiumBorder(),
                                minimumSize: const Size(202, 56),
                                foregroundColor: ink,
                                backgroundColor: yellow,
                                disabledBackgroundColor: yellow,
                                disabledForegroundColor: ink,
                              ),
                              icon: sending
                                  ? const Busy(size: 19, color: ink)
                                  : const Icon(LucideIcons.send, size: 21),
                              label: Text(
                                sending ? 'Đang gửi…' : 'Gửi cho 12A3',
                                style: ts(16, w: 800),
                              ),
                            ),
                          ],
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
    ),
  );
}
