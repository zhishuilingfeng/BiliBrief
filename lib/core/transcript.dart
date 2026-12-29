import 'dart:convert';
import 'dart:math';

import 'models.dart';

const maxTranscriptChars = 600000;
const maxSubtitleBytes = 8 * 1024 * 1024;
const maxVideoMs = 6 * 3600 * 1000;

class Transcript {
  const Transcript(this.cues, {this.hasTimes = true});
  final List<Cue> cues;
  final bool hasTimes;
}

final _clock = RegExp(r'^(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?:[.,](\d{1,3}))?$');

int? parseTime(String input) {
  final m = _clock.firstMatch(input.trim());
  if (m == null) return null;
  final h = int.parse(m[1] ?? '0'),
      minutes = int.parse(m[2]!),
      seconds = int.parse(m[3]!);
  if (minutes > 59 || seconds > 59) return null;
  return ((h * 60 + minutes) * 60 + seconds) * 1000 +
      int.parse((m[4] ?? '').padRight(3, '0'));
}

final _html = RegExp(r'<[^<>\r\n]{1,100}>');
final _ass = RegExp(r'\{\\[^}]{1,100}\}');
String captionText(String line) => cleanLine(
  line
      .replaceAll(_html, '')
      .replaceAll(_ass, '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&'),
);

List<Cue> normalizeCues(Iterable<Cue> input) {
  final cues =
      input
          .where(
            (c) =>
                c.start >= 0 &&
                c.start <= maxVideoMs &&
                c.end >= c.start &&
                c.end <= maxVideoMs + 60000 &&
                c.text.isNotEmpty,
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));
  final result = <Cue>[];
  var count = 0;
  for (final cue in cues) {
    if (result.isNotEmpty &&
        result.last.text == cue.text &&
        cue.start <= result.last.end + 150) {
      final prev = result.removeLast();
      result.add(Cue(prev.start, max(prev.end, cue.end), prev.text));
      continue;
    }
    count += cue.text.length;
    if (count > maxTranscriptChars || result.length >= 60000) {
      throw const BriefError('字幕过长，请分段后再导入。');
    }
    result.add(cue);
  }
  if (result.isEmpty) throw const BriefError('没有可读的字幕。请检查文件内容或换用音视频。');
  return result;
}

List<Cue> biliCues(Object? json) {
  final body = json is Map ? json['body'] : null;
  if (body is! List) throw const BriefError('未找到 B 站字幕正文。');
  final result = <Cue>[];
  for (final row in body) {
    if (row is! Map || row['content'] is! String) continue;
    final start = double.tryParse('${row["from"]}');
    final end = double.tryParse('${row["to"]}');
    if (start == null || end == null || !start.isFinite || !end.isFinite) {
      continue;
    }
    result.add(
      Cue(
        (start * 1000).round(),
        (end * 1000).round(),
        captionText(row['content']),
      ),
    );
  }
  return normalizeCues(result);
}

final _range = RegExp(r'^(\S+)\s*-->\s*(\S+)');
Transcript parseTranscript(String input, {String? extension}) {
  if (input.length > maxSubtitleBytes) throw const BriefError('字幕文件不能超过 8 MB。');
  final text = input
      .replaceFirst(RegExp(r'^\uFEFF'), '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .trim();
  if (text.startsWith('{') || extension == 'json') {
    try {
      return Transcript(biliCues(jsonDecode(text)));
    } on FormatException {
      throw const BriefError('JSON 字幕格式有误，请选择 B 站导出的字幕。');
    }
  }
  if (text.contains('-->') ||
      extension == 'srt' ||
      extension == 'vtt' ||
      text.startsWith('WEBVTT')) {
    final blocks = text.split(RegExp(r'\n[ \t]*\n+'));
    final result = <Cue>[];
    for (final block in blocks) {
      if (block.startsWith(RegExp(r'(?:NOTE|STYLE|REGION)(?:\s|$)'))) continue;
      final lines = block.split('\n');
      final i = lines.indexWhere((s) => s.contains('-->'));
      if (i < 0) continue;
      final m = _range.firstMatch(lines[i].trim());
      if (m == null) continue;
      final start = parseTime(m[1]!), end = parseTime(m[2]!);
      if (start == null || end == null || end < start) continue;
      result.add(Cue(start, end, captionText(lines.skip(i + 1).join(' '))));
    }
    return Transcript(normalizeCues(result));
  }
  final lines = text
      .split(RegExp(r'(?<=[。！？!?])|\n+'))
      .map(cleanLine)
      .where((s) => s.isNotEmpty);
  return Transcript(
    normalizeCues(lines.map((line) => Cue(0, 0, line))),
    hasTimes: false,
  );
}
