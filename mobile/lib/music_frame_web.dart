import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'music_links.dart';

class MusicFrame extends StatelessWidget {
  const MusicFrame(this.item, {super.key});
  final MusicLink item;
  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      final frame = element as web.HTMLIFrameElement;
      frame.style.border = '0';
      frame.style.width = '100%';
      frame.style.height = '100%';
      frame.title = 'Trình phát ${item.service.label}';
      frame.allow = item.allow;
      frame.referrerPolicy = 'strict-origin-when-cross-origin';
      frame.src = item.player.toString();
    },
  );
}
