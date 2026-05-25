import 'dart:convert';

import 'package:flutter_lyric/core/lyric_model.dart'
    show LyricModel, LyricLine, LyricWord, LyricTag;

abstract class LyricParse {
  bool isMatch(String mainLyric);

  static LyricModel parse(
    String mainLyric, {
    String? translationLyric,
    List<LyricParse>? parsers,
  }) {
    return (parsers ??
            [
              LrcParser(),
              KrcParser(),
              YrcParser(),
              QrcParser(),
              FallbackParser()
            ])
        .firstWhere((parser) => parser.isMatch(mainLyric))
        .parseRaw(mainLyric, translationLyric: translationLyric);
  }

  /// 解析主歌词，可选传入副歌词文本
  LyricModel parseRaw(String mainLyric, {String? translationLyric});

  /// 解析标签，返回 Map，不是标签返回 null
  LyricTag? _extractTag(String line) {
    final match = RegExp(r'^\[(\D*?):(.*?)\]').firstMatch(line);
    if (match == null) return null;
    return LyricTag(tag: match.group(1)!, value: match.group(2)!);
  }
}

class LrcLine {
  final List<Duration> durations;
  final String text;
  LrcLine({required this.durations, required this.text});

  @override
  String toString() {
    return 'LrcLine(durations: $durations, text: $text)';
  }
}

class Pair<T, U> {
  final T first;
  final U second;
  Pair({required this.first, required this.second});
  @override
  String toString() {
    return 'Pair(first: $first, second: $second)';
  }
}

class LrcParser extends LyricParse {
  @override
  bool isMatch(String mainLyric) {
    return RegExp(
      r'^\[(\d{1,}):(\d{2})(?:\.(\d{1,}))?\]',
      multiLine: true,
    ).hasMatch(mainLyric);
  }

  @override
  LyricModel parseRaw(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final lines = <LyricLine>[];
    // 提取翻译歌词
    var translationMap = extractTranslationMap(translationLyric);
    for (var line in mainLyric.split('\n')) {
      // 提取标签内容
      final tagInfo = _extractTag(line);
      if (tagInfo != null) {
        final tag = tagInfo;
        idTags[tag.tag] = tag.value;
        continue;
      }
      final lineInfo = extractLine(line);
      if (lineInfo != null) {
        final lrcLine = lineInfo;
        for (var duration in lrcLine.durations) {
          lines.add(
            LyricLine(
              start: duration,
              text: lrcLine.text,
              translation: translationMap[duration.inMilliseconds],
            ),
          );
        }
      }
    }
    lines.sort((a, b) => a.start.compareTo(b.start));
    return LyricModel(lines: lines, tags: idTags);
  }

  static Map<int, String> extractTranslationMap(String? translationLyric) {
    // 提取翻译歌词
    var translationMap = <int, String>{};
    for (var line in translationLyric?.split('\n') ?? []) {
      final lineInfo = LrcParser.extractLine(line);
      if (lineInfo != null) {
        final lrcLine = lineInfo;
        //剔除无效歌词
        if (['', '//'].contains(lrcLine.text)) continue;
        for (var duration in lrcLine.durations) {
          translationMap[duration.inMilliseconds] = lrcLine.text;
        }
      }
    }
    return translationMap;
  }

  static String? findTranslation(
    Map<int, String> translationMap,
    int ms,
    int tolerance,
  ) {
    var t = translationMap[ms];
    if (t != null) {
      return t;
    }
    for (var i = 1; i <= tolerance; i++) {
      if (translationMap[ms - i] != null) {
        return translationMap[ms - i];
      }
      if (translationMap[ms + i] != null) {
        return translationMap[ms + i];
      }
    }
    return null;
  }

  static LrcLine? extractLine(String line) {
    final regexp = RegExp(
      r'\[(\d{1,}):(\d{2})(?:\.(\d{1,}))?\]',
      multiLine: true,
    );
    final matches = regexp.allMatches(line);
    if (matches.isEmpty) return null;
    final durations = <Duration>[];
    for (var match in matches) {
      final minutes = match.group(1);
      final seconds = match.group(2);
      var milliseconds = match.group(3) ?? '0';
      if (milliseconds.length > 3) {
        milliseconds = milliseconds.substring(0, 3);
      }
      Duration duration = Duration(
        minutes: int.parse(minutes!),
        seconds: int.parse(seconds!),
        milliseconds: int.parse(milliseconds.padRight(3, '0')),
      );
      durations.add(duration);
      line = line.replaceAll(match.group(0)!, '');
    }
    return LrcLine(durations: durations, text: line);
  }
}

class QrcParser extends LyricParse {
  @override
  bool isMatch(String mainLyric) {
    return RegExp(
      r'^\[\d{1,},(\d{1,})?\]',
      multiLine: true,
    ).hasMatch(mainLyric);
  }

  @override
  LyricModel parseRaw(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final match = RegExp(r'LyricContent=([\s\S]*)"\/>').firstMatch(mainLyric);

    // 提取翻译歌词
    var translationMap = LrcParser.extractTranslationMap(translationLyric);

    final lyricContent = match?.group(1) ?? mainLyric;
    final lineRegExp = RegExp(r'(\[\d+,\d+\])?(.*?)(\(\d+,\d+\))');
    final lines = <LyricLine>[];
    for (var line in lyricContent.split('\n')) {
      // 提取标签内容
      final tagInfo = _extractTag(line);
      if (tagInfo != null) {
        final tag = tagInfo;
        idTags[tag.tag] = tag.value;
        continue;
      }
      Duration startTime = Duration.zero;
      Duration endTime = Duration.zero;
      String text = '';
      final matchs = lineRegExp.allMatches(line);
      if (matchs.isEmpty) continue;
      final words = <LyricWord>[];
      for (var match in matchs) {
        final totalTime = match.group(1);
        if (totalTime?.isNotEmpty ?? false) {
          final time = extractTime(totalTime!);
          startTime = time.first;
          endTime = time.first + time.second;
        }
        final wordText = match.group(2) ?? '';
        text += wordText;

        final time = extractTime(match.group(3)!);
        words.add(
          LyricWord(
            text: wordText,
            start: time.first,
            end: time.first + time.second,
          ),
        );
      }
      LyricLine lyricLine = LyricLine(
        start: startTime,
        end: endTime,
        text: text,
        words: words,
        translation: LrcParser.findTranslation(
          translationMap,
          startTime.inMilliseconds,
          10,
        ),
      );
      lines.add(lyricLine);
    }
    return LyricModel(lines: lines, tags: idTags);
  }

  Pair<Duration, Duration> extractTime(String time) {
    final timeRegExp = RegExp(r'.(\d+),(\d+).');
    final timeMatch = timeRegExp.firstMatch(time);
    final start = timeMatch!.group(1)!;
    final duration = timeMatch.group(2)!;
    return Pair(
      first: Duration(milliseconds: int.parse(start)),
      second: Duration(milliseconds: int.parse(duration)),
    );
  }
}

class YrcParser extends LyricParse {
  static final RegExp _lineTimeRegExp = RegExp(
    r'^\[(\d+),(\d+)(?:,\d+)?\](.*)$',
  );
  static final RegExp _wordTimeRegExp = RegExp(
    r'[\(<](\d+),(\d+)(?:,\d+)?[\)>]([^\(<]*)',
  );

  @override
  bool isMatch(String mainLyric) {
    final trimmed = mainLyric.trimLeft();
    if (trimmed.startsWith('{')) {
      return RegExp(r'^\{"t":\d+', multiLine: true).hasMatch(trimmed);
    }

    return RegExp(
      r'^\[\d+,\d+(?:,\d+)?\].*(?:\(\d+,\d+,\d+\)|<\d+,\d+,\d+>)',
      multiLine: true,
    ).hasMatch(mainLyric);
  }

  @override
  LyricModel parseRaw(String mainLyric, {String? translationLyric}) {
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];

    for (final rawLine in mainLyric.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final jsonLine = _parseJsonLine(line, translationMap);
      if (jsonLine != null) {
        lines.add(jsonLine);
        continue;
      }

      final timedLine = _parseTimedLine(line, translationMap);
      if (timedLine != null) {
        lines.add(timedLine);
      }
    }

    lines.sort((a, b) => a.start.compareTo(b.start));
    return LyricModel(lines: lines);
  }

  LyricLine? _parseJsonLine(String line, Map<int, String> translationMap) {
    if (!line.startsWith('{')) return null;

    try {
      final decoded = jsonDecode(line);
      if (decoded is! Map) return null;

      final t = decoded['t'];
      final content = decoded['c'];
      if (t is! num || content is! List) return null;

      final text = content
          .whereType<Map>()
          .map((item) => item['tx']?.toString() ?? '')
          .join();
      return LyricLine(
        start: Duration(milliseconds: t.toInt()),
        text: text,
        translation: LrcParser.findTranslation(translationMap, t.toInt(), 100),
      );
    } catch (_) {
      return null;
    }
  }

  LyricLine? _parseTimedLine(String line, Map<int, String> translationMap) {
    final lineMatch = _lineTimeRegExp.firstMatch(line);
    if (lineMatch == null) return null;

    final startMs = int.parse(lineMatch.group(1)!);
    final durationMs = int.parse(lineMatch.group(2)!);
    final content = lineMatch.group(3) ?? '';
    final words = <LyricWord>[];
    final text = StringBuffer();

    for (final match in _wordTimeRegExp.allMatches(content)) {
      final wordText = match.group(3) ?? '';
      if (wordText.isEmpty) continue;

      final wordStartMs = int.parse(match.group(1)!);
      final wordDurationMs = int.parse(match.group(2)!);
      text.write(wordText);
      words.add(
        LyricWord(
          text: wordText,
          start: Duration(milliseconds: wordStartMs),
          end: Duration(milliseconds: wordStartMs + wordDurationMs),
        ),
      );
    }

    final plainText = text.toString();
    if (plainText.isEmpty) return null;

    return LyricLine(
      start: Duration(milliseconds: startMs),
      end: Duration(milliseconds: startMs + durationMs),
      text: plainText,
      words: words,
      translation: LrcParser.findTranslation(translationMap, startMs, 100),
    );
  }
}

class KrcParser extends LyricParse {
  static final RegExp _lineTimeRegExp = RegExp(r'^\[(\d+),(\d+)\](.*)$');
  static final RegExp _wordTimeRegExp = RegExp(r'<(\d+),(\d+),(?:\d+)>([^<]*)');

  @override
  bool isMatch(String mainLyric) {
    final trimmed = mainLyric.trimLeft();
    return RegExp(
      r'^\[\d+,\d+\](?:<\d+,\d+,\d+>[^\n<]*)+$',
      multiLine: true,
    ).hasMatch(trimmed);
  }

  @override
  LyricModel parseRaw(String mainLyric, {String? translationLyric}) {
    final idTags = <String, String>{};
    final translationMap = LrcParser.extractTranslationMap(translationLyric);
    final lines = <LyricLine>[];

    for (final rawLine in mainLyric.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final tagInfo = _extractTag(line);
      if (tagInfo != null) {
        idTags[tagInfo.tag] = tagInfo.value;
        continue;
      }

      final timedLine = _parseTimedLine(line, translationMap);
      if (timedLine != null) {
        lines.add(timedLine);
      }
    }

    lines.sort((a, b) => a.start.compareTo(b.start));
    return LyricModel(lines: lines, tags: idTags);
  }

  LyricLine? _parseTimedLine(String line, Map<int, String> translationMap) {
    final lineMatch = _lineTimeRegExp.firstMatch(line);
    if (lineMatch == null) return null;

    final startMs = int.parse(lineMatch.group(1)!);
    final durationMs = int.parse(lineMatch.group(2)!);
    final content = lineMatch.group(3) ?? '';
    final words = <LyricWord>[];
    final text = StringBuffer();

    for (final match in _wordTimeRegExp.allMatches(content)) {
      final wordStartMs = int.parse(match.group(1)!);
      final wordDurationMs = int.parse(match.group(2)!);
      final wordText = match.group(3) ?? '';
      if (wordText.isEmpty) continue;

      text.write(wordText);
      words.add(
        LyricWord(
          text: wordText,
          start: Duration(milliseconds: startMs + wordStartMs),
          end: Duration(milliseconds: startMs + wordStartMs + wordDurationMs),
        ),
      );
    }

    final plainText = text.toString();
    if (plainText.isEmpty) return null;

    return LyricLine(
      start: Duration(milliseconds: startMs),
      end: Duration(milliseconds: startMs + durationMs),
      text: plainText,
      words: words,
      translation: LrcParser.findTranslation(translationMap, startMs, 100),
    );
  }
}

class FallbackParser extends LyricParse {
  @override
  bool isMatch(String mainLyric) {
    return true;
  }

  @override
  LyricModel parseRaw(String mainLyric, {String? translationLyric}) {
    return LyricModel(lines: []);
  }
}
