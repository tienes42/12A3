import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lop12a3/core.dart';
import 'package:lop12a3/main.dart';
import 'package:lop12a3/music_editor.dart';
import 'package:lop12a3/music_hub.dart';
import 'package:lop12a3/music_links.dart';
import 'package:lop12a3/music_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const id = 'a1234567890B9876543210';
  const v = 'abCd-1_2345';
  const list = 'PLyy4_t7-18923';
  final data = Uint8List.fromList([1, 2, 3]);
  final issue = throwsA(isA<UserIssue>());

  test(
    'Spotify accepts shared URLs and drops locale, referral and fragment',
    () {
      for (final type in [
        'track',
        'album',
        'playlist',
        'artist',
        'episode',
        'show',
      ]) {
        final parsed = MusicLink.parse(
          ' https://open.spotify.com/intl-vi/$type/$id?si=tag#1 ',
        )!;
        expect(parsed.service, MusicService.spotify);
        expect(parsed.link.toString(), 'https://open.spotify.com/$type/$id');
        expect(
          parsed.player.toString(),
          'https://open.spotify.com/embed/$type/$id',
        );
        expect(MusicLink.parse(parsed.player.toString())?.link, parsed.link);
        expect(parsed.compact, type == 'track' || type == 'episode');
      }
    },
  );

  test('YouTube video and playlist links keep only accepted media IDs', () {
    for (final url in [
      'youtu.be/$v',
      'https://youtube.com/watch?v=$v&si=tag',
      'https://www.youtube.com/shorts/$v',
      'm.youtube.com/live/$v',
      'www.youtube-nocookie.com/embed/$v',
      'music.youtube.com/watch?v=$v&list=$list',
    ]) {
      final parsed = MusicLink.parse(url)!;
      expect(
        parsed.player.toString(),
        'https://www.youtube.com/embed/$v?playsinline=1',
      );
      expect(parsed.link.queryParameters, {'v': v});
      expect(
        parsed.service,
        url.startsWith('music.')
            ? MusicService.youtubeMusic
            : MusicService.youtube,
      );
    }
    final playlist = MusicLink.parse(
      'music.youtube.com/playlist?list=$list&si=abc',
    )!;
    expect(
      playlist.link.toString(),
      'https://music.youtube.com/playlist?list=$list',
    );
    expect(
      MusicLink.parse(playlist.player.toString())?.player,
      playlist.player,
    );
  });

  test('Invalid hosts and malformed identifiers cannot become an iframe', () {
    for (final url in [
      '',
      'nhạc lớp',
      'http://youtube.com.example/watch?v=$v',
      'https://someone@youtube.com/watch?v=$v',
      'https://youtu.be:8855/$v',
      'open.spotify.com/intl-vi',
      'open.spotify.com/embed',
      'open.spotify.com/track/xx',
      'open.spotify.com/track/$id/extra',
      'youtube.com/watch?v=bad',
      'youtube.com/watch?v=%FF',
      'www.youtube.com/playlist?list=ab cd',
      'youtu.be/$v/extra',
      'youtu.be/%2F$v',
      'javascript:alert(1)',
      'ftp://youtu.be/$v',
      'https://youtu.be/$v?si='.padRight(2100, 'x'),
    ]) {
      expect(MusicLink.parse(url), isNull, reason: url);
    }
    expect(MusicLink.looksLikeLink('https://unknown.test/music'), isTrue);
    expect(MusicLink.looksLikeLink('Bài hát lớp mình'), isFalse);
  });

  test(
    'Service searches encode Vietnamese and punctuation as a single query',
    () {
      const title = 'Đường về / A&B #1?';
      expect(MusicService.spotify.search(title).pathSegments, [
        'search',
        title,
      ]);
      expect(MusicService.youtube.search(title).queryParameters, {
        'search_query': title,
      });
      expect(MusicService.youtubeMusic.search(' $title ').queryParameters, {
        'q': title,
      });
      for (final service in MusicService.values) {
        expect(service.search(' ').toString(), 'https://${service.host}/');
      }
    },
  );

  test('Duration, extension, input and post limits include exact bounds', () {
    for (final ext in audioExtensions) {
      expect(musicExtension('ten.bai.${ext.toUpperCase()}'), ext);
    }
    for (final filename in ['noext', 'track.wav.exe', '.ogg', 'mp3']) {
      expect(() => musicExtension(filename), issue);
    }
    for (final ms in [999, 300001]) {
      expect(() => MusicTrack('a', 'mp3', data, ms), issue);
    }
    expect(MusicTrack('a', 'mp3', data, 1000).lastStart, 0);
    expect(
      MusicTrack('a', 'mp3', Uint8List(maxMusicBytes), 300000).lastStart,
      299000,
    );
    expect(
      () => MusicTrack('a', 'wav', Uint8List(maxMusicBytes + 1), 1200),
      issue,
    );
    expect(() => MusicTrack('a', 'wav', Uint8List(0), 1200), issue);
    expect(() => checkedMix(Uint8List(0)), issue);
    expect(() => checkedMix(Uint8List(maxClipBytes + 1)), issue);
    expect(checkedMix(Uint8List(maxClipBytes)), hasLength(maxClipBytes));
    expect(musicTime(125698, precise: true), '2:05,6');
  });

  test(
    'The suggested song starts on a bar and fits the chosen duration',
    () async {
      expect(autoSong(6000), songs[1]);
      expect(autoSong(2400), songs.first);
      expect(autoSong(2857), songs.last);
      for (final song in songs) {
        final track = await song.load();
        expect(track.bytes.length, greaterThan(100000));
        expect(track.autoStart(6000), song.barMs(8));
        for (int duration = 1000; duration <= 30400; duration += 100) {
          final start = track.autoStart(duration);
          expect(start, isIn([0, song.barMs(4), song.barMs(8)]));
          expect(start + duration, lessThanOrEqualTo(track.durationMs));
        }
      }
      expect(MusicTrack('a', 'aac', data, 10000).autoStart(6000), 0);
    },
  );

  void small(WidgetTester t) {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  testWidgets('Music hub only shows a player button after a valid link', (
    t,
  ) async {
    small(t);
    await t.pumpWidget(const A3App(home: MusicHub()));
    await t.pumpAndSettle();
    final field = find.byType(TextField);
    expect(find.text('YouTube Music'), findsOneWidget);
    await t.enterText(field, 'mùa hạ');
    await t.pump();
    expect(find.text('Tìm bài trên Spotify'), findsOneWidget);
    await t.enterText(field, 'https://example.org/abc');
    await t.pump();
    expect(find.textContaining('Liên kết chưa hỗ trợ'), findsOneWidget);
    expect(find.text('Nghe trong A3'), findsNothing);
    await t.enterText(field, 'open.spotify.com/track/$id');
    await t.pump();
    expect(find.text('Nghe trong A3'), findsOneWidget);
    expect(find.text('Đóng trình phát'), findsNothing);
    await t.tap(find.byTooltip('Xóa'));
    await t.pump();
    expect(find.text('Nghe trong A3'), findsNothing);
    expect(t.takeException(), isNull);
  });

  // Load the real assets outside fake async for deterministic widget tests.
  late List<MusicTrack> tracks;
  setUpAll(() async {
    tracks = await Future.wait(songs.map((song) => song.load()));
  });
  MixedClip saved() => (
    video: Uint8List(5),
    settings: (track: tracks[0], startMs: 0, original: .65, bed: .55),
  );
  Future<void> setSlider(WidgetTester t, int index, double value) async {
    t.widget<Slider>(find.byType(Slider).at(index)).onChanged!(value);
    await t.pump();
  }

  FilledButton apply(WidgetTester t) =>
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Dùng nhạc'));

  testWidgets(
    'Rapid changes discard stale renders, always start with source bytes',
    (t) async {
      small(t);
      final calls = <MixSettings>[];
      final done = <Completer<Uint8List>>[];
      await t.pumpWidget(
        A3App(
          home: MusicEditor(
            source: data,
            clipMs: 6000,
            initial: saved(),
            render: (src, settings) {
              expectSync(src, same(data));
              calls.add(settings);
              final c = Completer<Uint8List>();
              done.add(c);
              return c.future;
            },
          ),
        ),
      );
      await t.pump();
      expect(apply(t).onPressed, isNotNull);
      await setSlider(t, 0, 1234);
      await t.pump(const Duration(milliseconds: 380));
      expect(calls.single.startMs, 1200);
      expect(apply(t).onPressed, isNull);
      await setSlider(t, 2, .4);
      await setSlider(t, 2, .81);
      await t.pump(const Duration(milliseconds: 380));
      expect(calls, hasLength(1));
      done.first.complete(Uint8List(4));
      await t.pump();
      expect(calls, hasLength(2));
      expect(calls.last.bed, .81);
      expect(apply(t).onPressed, isNull);
      done.last.complete(Uint8List(4));
      await t.pump();
      expect(apply(t).onPressed, isNotNull);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Failed render remains retryable after file picker cancel', (
    t,
  ) async {
    small(t);
    int calls = 0;
    await t.pumpWidget(
      A3App(
        home: MusicEditor(
          source: data,
          clipMs: 6000,
          initial: saved(),
          pick: () async => null,
          render: (src, settings) async {
            if (++calls == 1) throw const UserIssue('Thử lỗi ghép nhạc');
            return data;
          },
        ),
      ),
    );
    await setSlider(t, 1, .75);
    await t.pump(const Duration(milliseconds: 380));
    await t.pump();
    expect(find.text('Thử lại'), findsOneWidget);
    await t.tap(find.text('Chọn nhạc từ máy'));
    await t.pump();
    expect(find.text('Thử lại'), findsOneWidget);
    await t.tap(find.text('Thử lại'));
    await t.pump();
    expect(calls, 2);
    expect(apply(t).onPressed, isNotNull);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Muting both layers disables export, leaving during render is safe',
    (t) async {
      small(t);
      final pending = Completer<Uint8List>();
      int calls = 0;
      await t.pumpWidget(
        A3App(
          home: MusicEditor(
            source: data,
            clipMs: 6000,
            initial: saved(),
            render: (src, settings) {
              calls++;
              return pending.future;
            },
          ),
        ),
      );
      await setSlider(t, 1, 0);
      await setSlider(t, 2, 0);
      await t.pump(const Duration(milliseconds: 400));
      expect(calls, 0);
      expect(find.textContaining('Tăng tiếng gốc'), findsOneWidget);
      expect(apply(t).onPressed, isNull);
      await setSlider(t, 2, .9);
      await t.pump(const Duration(milliseconds: 400));
      expect(calls, 1);
      await t.pumpWidget(const SizedBox());
      pending.complete(data);
      await t.pump();
      expect(t.takeException(), isNull);
    },
  );
}
