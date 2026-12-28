import 'package:flutter/services.dart';

import 'core.dart';

const maxMusicBytes = 16 * 1024 * 1024;
const maxMusicMs = 300000;
const audioExtensions = ['mp3', 'm4a', 'aac', 'wav'];
const tooLargeMusic = UserIssue('Chọn tệp nhạc tối đa 16 MiB.');

String musicTime(int ms, {bool precise = false}) {
  final s = ms ~/ 1000;
  final decimal = precise ? ',${ms % 1000 ~/ 100}' : '';
  return '${s ~/ 60}:${two(s % 60)}$decimal';
}

class Soundtrack {
  const Soundtrack(this.title, this.asset, this.mood, this.bpm);
  final String title, asset, mood;
  final int bpm;
  int get durationMs => (64 * 60000 / bpm).round();
  int barMs(int bars) => (bars * 240000 / bpm).round();

  Future<MusicTrack> load() async {
    final data = await rootBundle.load('assets/music/$asset.mp3');
    return MusicTrack(
      title,
      'mp3',
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      durationMs,
      song: this,
    );
  }
}

const songs = [
  Soundtrack('Tan trường', 'tan-truong', 'Trong trẻo', 100),
  Soundtrack('Bắt nhịp', 'bat-nhip', 'Sôi động', 124),
  Soundtrack('Mây giấy', 'may-giay', 'Thư giãn', 84),
];

// Pick a tempo that ends close to a downbeat. Use whole beats to break ties.
Soundtrack autoSong(int clipMs) {
  double error(Soundtrack song) {
    final beats = clipMs * song.bpm / 60000;
    return (beats - (beats / 4).round() * 4).abs() +
        .25 * (beats - beats.round()).abs();
  }

  return songs.reduce((a, b) => error(a) <= error(b) ? a : b);
}

String musicExtension(String name) {
  final ext = name.split('.').last.toLowerCase();
  if (!name.contains('.') || !audioExtensions.contains(ext)) {
    throw const UserIssue('Chọn tệp MP3, M4A, AAC hoặc WAV.');
  }
  return ext;
}

class MusicTrack {
  MusicTrack(
    this.name,
    this.extension,
    this.bytes,
    this.durationMs, {
    this.song,
  }) {
    if (bytes.length > maxMusicBytes) throw tooLargeMusic;
    if (bytes.isEmpty ||
        !audioExtensions.contains(extension) ||
        durationMs < 1000 ||
        durationMs > maxMusicMs) {
      throw const UserIssue('Chọn bản nhạc dài từ 1 giây đến 5 phút.');
    }
  }
  final String name, extension;
  final Uint8List bytes;
  final int durationMs;
  final Soundtrack? song;
  int get lastStart => durationMs - 1000;
  int autoStart(int clipMs) {
    if (song == null) return 0;
    // Start on the second phrase when there's room for the whole clip.
    for (final bar in [8, 4]) {
      final ms = song!.barMs(bar);
      if (durationMs - ms >= clipMs && ms <= lastStart) return ms;
    }
    return 0;
  }
}

typedef MixSettings = ({
  MusicTrack track,
  int startMs,
  double original,
  double bed,
});
typedef MixedClip = ({MixSettings settings, Uint8List video});

Uint8List checkedMix(Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const UserIssue('Chưa ghép được nhạc. Hãy chọn bài khác.');
  }
  if (bytes.length > maxClipBytes) {
    throw const UserIssue(
      'Clip ghép nhạc vượt 4,5 MiB. Hãy chọn clip ngắn hơn hoặc bỏ nhạc.',
    );
  }
  return bytes;
}
