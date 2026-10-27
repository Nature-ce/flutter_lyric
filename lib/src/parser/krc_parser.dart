import '../model/lyric_document.dart' show LyricDocument, LyricLine, LyricWord;

import 'lrc_parser.dart';
import 'lyric_parser.dart' show LyricParser;
import 'parser_utils.dart';

/// Parses decoded KRC text, whose word times are relative to each line's start.
class KrcParser extends LyricParser {
  static final _lineHeader = RegExp(r'^\[(\d+),(\d+)\](.*)$');
  static final _syllable = RegExp(r'<(\d+),(\d+),\d+>([^<]*)');

  @override
  bool canParse(String mainLyric) => RegExp(
        r'^\[\d+,\d+\](?:<\d+,\d+,\d+>[^\n<]*)+$',
        multiLine: true,
      ).hasMatch(mainLyric.trimLeft());

  @override
  LyricDocument parse(String mainLyric, {String? translationLyric}) {
    final tags = <String, String>{};
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];
    for (final rawLine in mainLyric.split('\n')) {
      final line = rawLine.trim();
      final tag = extractLyricTag(line);
      if (tag != null) {
        tags[tag.tag] = tag.value;
        continue;
      }
      final header = _lineHeader.firstMatch(line);
      if (header == null) continue;
      final startMs = int.parse(header.group(1)!);
      final durationMs = int.parse(header.group(2)!);
      final words = <LyricWord>[];
      final text = StringBuffer();
      for (final match in _syllable.allMatches(header.group(3)!)) {
        final wordText = match.group(3)!;
        if (wordText.isEmpty) continue;
        final wordStartMs = startMs + int.parse(match.group(1)!);
        final wordDurationMs = int.parse(match.group(2)!);
        text.write(wordText);
        words.add(LyricWord(
          text: wordText,
          start: Duration(milliseconds: wordStartMs),
          end: Duration(milliseconds: wordStartMs + wordDurationMs),
        ));
      }
      if (words.isEmpty) continue;
      lines.add(LyricLine(
        start: Duration(milliseconds: startMs),
        end: Duration(milliseconds: startMs + durationMs),
        text: text.toString(),
        words: words,
        translation: LrcParser.findTranslation(translationMap, startMs, 100),
      ));
    }
    return LyricDocument(lines: lines, tags: tags);
  }
}
