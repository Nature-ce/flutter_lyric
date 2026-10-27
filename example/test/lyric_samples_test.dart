import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_lyric_example/mock.dart' as samples;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fork KRC sample retains every line and word timing', () {
    final document = LyricDocument.parse(samples.krc);
    expect(document.title, '稻香');
    expect(document.artist, '周杰伦');
    final timedLines = samples.krc
        .split('\n')
        .where((line) => RegExp(r'^\[\d+,\d+\]').hasMatch(line));
    expect(document.lines.length, timedLines.length);
    final line = document.lines.firstWhere(
      (line) => line.start.inMilliseconds == 30802,
    );
    expect(line.text, '对这个世界如果');
    expect(line.words!.first.start.inMilliseconds, 30802);
    expect(line.words!.last.end!.inMilliseconds, 32612);
  });

  test('fork YRC samples retain all timed lines and JSON credits', () {
    for (final sample in [samples.yrc, samples.yrc2]) {
      final document = LyricDocument.parse(sample);
      final timedLines = sample
          .split('\n')
          .where((line) => RegExp(r'^\[\d+,\d+\]').hasMatch(line));
      expect(
        document.lines.where((line) => line.words != null).length,
        timedLines.length,
      );
      expect(
        document.lines.where((line) => line.words == null).length,
        sample == samples.yrc2 ? 4 : 0,
      );
    }
  });
}
