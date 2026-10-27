import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const krc = '[1000,1000]<0,400,0>你<400,600,0>好';
  const yrc = '[1000,1000](1000,400,0)你(1400,600,0)好';
  const qrc = '[1000,1000]你(1000,400)好(1400,600)';

  test('KRC is detected before YRC and uses line-relative word times', () {
    expect(KrcParser().canParse(krc), isTrue);
    expect(KrcParser().canParse(yrc), isFalse);
    expect(KrcParser().canParse(qrc), isFalse);
    expect(QrcParser().canParse(krc), isFalse);
    final document = LyricDocument.parse(krc);
    final line = document.lines.single;
    expect(line.text, '你好');
    expect(line.start.inMilliseconds, 1000);
    expect(line.end!.inMilliseconds, 2000);
    expect(line.words!.map((word) => word.start.inMilliseconds), [1000, 1400]);
    expect(line.words!.map((word) => word.end!.inMilliseconds), [1400, 2000]);
  });

  test('KRC keeps tags, offset, spaces, ordering and translation tolerance',
      () {
    final document = KrcParser().parse(
      '[ti:测试]\n[ar:歌手]\n[offset:50]\n'
      '[2000,500]<0,500,0>后\n'
      '  [1000,1000]<0,400,0>Hello <400,600,0>world\n',
      translationLyric: '[00:01.050]你好',
    );
    expect(document.title, '测试');
    expect(document.artist, '歌手');
    expect(document.offset.inMilliseconds, 50);
    expect(document.lines.map((line) => line.text), ['Hello world', '后']);
    expect(document.lines.first.translation, '你好');
    expect(document.lines.first.words!.first.text, 'Hello ');
    expect(document.lines.last.translation, isNull);
  });

  test('KRC skips invalid and empty lines', () {
    final document = KrcParser().parse(
      'invalid\n[500,500]无时间\n[700,500]<0,500,0>\n$krc',
    );
    expect(document.lines.single.text, '你好');
  });

  test('YRC keeps absolute word times and extended line headers', () {
    final document = LyricDocument.parse(
      '  [1000,1000,0](1000,400,0)你(1400,600,0)好',
      translation: '[00:01.050]Hello',
    );
    final line = document.lines.single;
    expect(line.text, '你好');
    expect(line.words!.map((word) => word.start.inMilliseconds), [1000, 1400]);
    expect(line.end!.inMilliseconds, 2000);
    expect(line.translation, 'Hello');
  });

  test('YRC keeps explicitly parsed angle-bracket absolute times', () {
    final line = YrcParser()
        .parse(
          '[1000,1000,0]<1000,400,0>你<1400,600,0>好',
        )
        .lines
        .single;
    expect(line.text, '你好');
    expect(line.words!.map((word) => word.start.inMilliseconds), [1000, 1400]);
  });

  test('YRC skips empty syllables and empty-only timed lines', () {
    expect(LyricDocument.parse('[1000,1000](1000,1000,0)').lines, isEmpty);
    final line = LyricDocument.parse(
      '[1000,1000](1000,400,0)(1400,600,0)好',
    ).lines.single;
    expect(line.text, '好');
    expect(line.words!.single.start.inMilliseconds, 1400);
  });

  test('YRC detects JSON-only credits and skips malformed entries', () {
    final document = LyricDocument.parse(
      '{"t":2000,"c":[{"tx":"作曲: "},{"tx":"乙"}]}\n'
      '{"t":1000,"c":[{"tx":"作词: "},{"tx":"甲"}]}\n'
      '{"t":0,"c":false}\n{bad json}',
      translation: '[00:01.050]Lyrics: A',
    );
    expect(document.lines.map((line) => line.text), ['作词: 甲', '作曲: 乙']);
    expect(document.lines.first.translation, 'Lyrics: A');
    expect(document.lines.first.words, isNull);
  });
}
