import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design.dart';
import 'music_frame_native.dart'
    if (dart.library.js_interop) 'music_frame_web.dart';
import 'music_links.dart';

class MusicHub extends StatefulWidget {
  const MusicHub({super.key});
  @override
  State<MusicHub> createState() => _MusicHubState();
}

class _MusicHubState extends State<MusicHub> {
  final input = TextEditingController();
  MusicLink? item;
  MusicLink? playing;
  bool invalid = false;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void update(String text) {
    final parsed = MusicLink.parse(text);
    setState(() {
      if (parsed?.player != playing?.player) playing = null;
      item = parsed;
      invalid = parsed == null && MusicLink.looksLikeLink(text);
    });
  }

  void listen() {
    FocusScope.of(context).unfocus();
    setState(() => playing = item);
  }

  Future<void> open(Uri link) async {
    FocusScope.of(context).unfocus();
    if (playing != null) setState(() => playing = null);
    try {
      if (await launchUrl(
        link,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      )) {
        return;
      }
    } catch (_) {
      /* No available app or browser. */
    }
    if (mounted) {
      toast(
        context,
        'Chưa mở được liên kết. Hãy kiểm tra trình duyệt của bạn.',
      );
    }
  }

  Widget serviceTile(MusicService service) {
    final (icon, color) = switch (service) {
      MusicService.spotify => (
        Icons.graphic_eq_rounded,
        const Color(0xff07814a),
      ),
      MusicService.youtube => (
        Icons.smart_display_rounded,
        const Color(0xffdd2828),
      ),
      MusicService.youtubeMusic => (
        Icons.album_rounded,
        const Color(0xffbb254a),
      ),
    };
    final search = input.text.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: paper,
        borderRadius: radius(18),
        child: ListTile(
          shape: shape(18),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: .11),
            foregroundColor: color,
            child: Icon(icon),
          ),
          title: Text(service.label, style: ts(15, w: 800)),
          subtitle: Text(
            search ? 'Tìm bài trên ${service.label}' : 'Mở ${service.label}',
            style: ts(12, color: muted, w: 500),
          ),
          trailing: const Icon(
            Icons.open_in_new_rounded,
            size: 19,
            color: muted,
          ),
          onTap: () => open(service.search(input.text)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final parsed = item;
    final active = playing;
    return Scaffold(
      appBar: AppBar(titleSpacing: 0, title: const Text('Nghe nhạc')),
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(17, 10, 17, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: input,
                onChanged: update,
                onSubmitted: (_) {
                  if (parsed != null) listen();
                },
                autocorrect: false,
                enableSuggestions: false,
                maxLength: 2048,
                textInputAction: TextInputAction.done,
                style: ts(14, w: 500),
                decoration:
                    field(
                      'Tên bài hát hoặc liên kết',
                      Icons.search_rounded,
                    ).copyWith(
                      counterText: '',
                      suffixIcon: input.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Xóa',
                              onPressed: () {
                                input.clear();
                                update('');
                              },
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                    ),
              ),
              gap(14),
              if (invalid)
                Text(
                  'Liên kết chưa hỗ trợ. Hãy dùng link chia sẻ từ Spotify, YouTube hoặc YouTube Music.',
                  style: ts(14, color: danger, w: 600),
                )
              else if (parsed != null) ...[
                if (active == null)
                  FilledButton.icon(
                    onPressed: listen,
                    icon: const Icon(Icons.play_circle_fill_rounded),
                    label: const Text('Nghe trong A3'),
                  )
                else ...[
                  SizedBox(
                    height: active.compact
                        ? 160
                        : active.service == MusicService.spotify
                        ? 352
                        : 220,
                    child: MusicFrame(active, key: ValueKey(active.player)),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => playing = null),
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text('Đóng trình phát'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: () => open(parsed.link),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text('Mở ${parsed.service.label}'),
                ),
                gap(12),
                Text(
                  parsed.service == MusicService.spotify
                      ? 'Spotify có thể chỉ phát đoạn nghe thử. Mở Spotify để nghe đầy đủ.'
                      : 'Nếu video hạn chế phát nhúng, hãy mở bằng ${parsed.service.label}.',
                  style: ts(13, color: muted, h: 1.5),
                ),
              ] else ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    input.text.trim().isEmpty
                        ? 'Dán link để nghe trong A3, hoặc nhập tên bài rồi chọn nơi tìm.'
                        : 'Chọn nơi tìm bài hát',
                    style: ts(14, color: muted, w: 500, h: 1.55),
                  ),
                ),
                for (final service in MusicService.values) serviceTile(service),
              ],
              gap(16),
              const Divider(),
              gap(17),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.library_music_rounded,
                    size: 20,
                    color: blue,
                  ),
                  gap(10),
                  Expanded(
                    child: Text(
                      'Để ghép nhạc vào clip, chọn Thêm nhạc khi đăng. Bạn có thể dùng nhạc A3 hoặc tệp của mình. Link trực tuyến chỉ dùng để nghe.',
                      style: ts(13, color: muted, h: 1.55),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
