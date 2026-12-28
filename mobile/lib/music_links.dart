enum MusicService {
  spotify('Spotify', 'open.spotify.com'),
  youtube('YouTube', 'www.youtube.com'),
  youtubeMusic('YouTube Music', 'music.youtube.com');

  const MusicService(this.label, this.host);
  final String label, host;

  Uri search(String text) {
    final q = text.trim();
    if (q.isEmpty) return Uri.https(host, '/');
    return switch (this) {
      spotify => Uri(scheme: 'https', host: host, pathSegments: ['search', q]),
      youtube => Uri.https(host, '/results', {'search_query': q}),
      youtubeMusic => Uri.https(host, '/search', {'q': q}),
    };
  }
}

class MusicLink {
  const MusicLink._(
    this.service,
    this.link,
    this.player, {
    this.compact = false,
  });
  final MusicService service;
  final Uri link, player;
  final bool compact;
  String get allow =>
      'autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture';

  static bool looksLikeLink(String text) => RegExp(
    r'^(?:[a-z][a-z0-9+.-]*:|//|(?:[a-z0-9-]+\.)+[a-z]{2,}/)',
    caseSensitive: false,
  ).hasMatch(text.trim());

  static MusicLink? parse(String text) {
    final input = text.trim();
    if (input.isEmpty ||
        input.length > 2048 ||
        RegExp(r'[\s\\]').hasMatch(input)) {
      return null;
    }
    try {
      final uri = Uri.tryParse(
        input.contains('://') ? input : 'https://$input',
      );
      if (uri == null ||
          !{'http', 'https'}.contains(uri.scheme) ||
          uri.hasPort ||
          uri.userInfo.isNotEmpty) {
        return null;
      }
      final parts = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (parts.isEmpty) return null;
      if (uri.host == 'open.spotify.com') {
        if (RegExp(r'^intl-[a-z]{2}(-[a-z]{2})?$').hasMatch(parts.first)) {
          parts.removeAt(0);
        }
        if (parts.firstOrNull == 'embed') parts.removeAt(0);
        if (parts.length != 2 ||
            !{
              'track',
              'album',
              'playlist',
              'artist',
              'show',
              'episode',
            }.contains(parts[0]) ||
            !RegExp(r'^[A-Za-z0-9]{22}$').hasMatch(parts[1])) {
          return null;
        }
        final path = parts.join('/');
        return MusicLink._(
          MusicService.spotify,
          Uri.https(uri.host, '/$path'),
          Uri.https(uri.host, '/embed/$path'),
          compact: {'track', 'episode'}.contains(parts[0]),
        );
      }
      if (!{
        'youtu.be',
        'youtube.com',
        'www.youtube.com',
        'm.youtube.com',
        'music.youtube.com',
        'www.youtube-nocookie.com',
      }.contains(uri.host)) {
        return null;
      }
      final service = uri.host == 'music.youtube.com'
          ? MusicService.youtubeMusic
          : MusicService.youtube;
      final params = uri.queryParameters;
      final short = uri.host == 'youtu.be';
      if (!short &&
          (parts.singleOrNull == 'playlist' ||
              parts.join('/') == 'embed/videoseries')) {
        final list = params['list'] ?? '';
        if (!RegExp(r'^[a-zA-Z0-9_-]{10,100}$').hasMatch(list)) return null;
        return MusicLink._(
          service,
          Uri.https(service.host, '/playlist', {'list': list}),
          Uri.https('www.youtube.com', '/embed/videoseries', {
            'list': list,
            'playsinline': '1',
          }),
        );
      }
      final id = short
          ? parts.singleOrNull
          : switch (parts) {
              ['watch'] => params['v'],
              ['shorts' || 'embed' || 'live', final value] => value,
              _ => null,
            };
      if (id == null || !RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id)) {
        return null;
      }
      return MusicLink._(
        service,
        Uri.https(service.host, '/watch', {'v': id}),
        Uri.https('www.youtube.com', '/embed/$id', {'playsinline': '1'}),
      );
    } on FormatException {
      return null;
    }
  }
}
