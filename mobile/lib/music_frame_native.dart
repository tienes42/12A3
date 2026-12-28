import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'design.dart';
import 'music_links.dart';

class MusicFrame extends StatefulWidget {
  const MusicFrame(this.item, {super.key});
  final MusicLink item;
  @override
  State<MusicFrame> createState() => _MusicFrameState();
}

class _MusicFrameState extends State<MusicFrame> {
  WebViewController? controller;
  bool failed = false;

  @override
  void dispose() {
    // Stop the iframe immediately even if the platform view outlives the route.
    controller
        ?.runJavaScript('document.querySelector("iframe")?.remove()')
        .catchError((Object _) {});
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    setup();
  }

  Future<void> setup() async {
    try {
      final item = widget.item;
      const demo = String.fromEnvironment('A3_EMULATOR');
      final base = Platform.isAndroid && demo.isNotEmpty
          ? 'https://com.tienes.lop12a3.demo/'
          : 'https://com.tienes.lop12a3/';
      final view = WebViewController();
      await view.setJavaScriptMode(JavaScriptMode.unrestricted);
      await view.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            if (!request.isMainFrame ||
                request.url == base ||
                request.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onWebResourceError: (e) {
            if (mounted && e.isForMainFrame == true) {
              setState(() => failed = true);
            }
          },
        ),
      );
      if (!mounted) return;
      setState(() => controller = view);
      final src = const HtmlEscape().convert(item.player.toString());
      await view.loadHtmlString(
        '''<!doctype html><html><head>
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body,iframe{margin:0;border:0;width:100%;height:100%;display:block;background:#101d38}</style>
</head><body><iframe title="${item.service.label}" allow="${item.allow}" src="$src" allowfullscreen></iframe></body></html>''',
        baseUrl: base,
      );
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Center(
        child: Text(
          'Hãy mở bằng ${widget.item.service.label}.',
          style: ts(14, w: 600),
        ),
      );
    }
    if (controller == null) return const Busy();
    return WebViewWidget(controller: controller!);
  }
}
