import 'dart:math';

import 'models.dart';

/// A chapter boundary always comes from an input cue. Long untimed paragraphs
/// are split for context budgeting without interpolating any timestamps.
class Section {
  const Section(this.ms, this.text);
  final int ms;
  final String text;
}

List<Section> divide(List<Cue> cues, {int budget = 1700, int? desired}) {
  final atoms = <Section>[];
  var total = 0;
  for (final cue in cues) {
    final text = cleanLine(cue.text);
    if (text.isEmpty) continue;
    for (final sentence in text.split(RegExp(r'(?<=[。！？!?；])'))) {
      var rest = sentence.trim();
      final limit = min(450, budget);
      while (rest.isNotEmpty) {
        var end = min(limit, rest.length);
        if (end < rest.length && (rest.codeUnitAt(end) & 0xfc00) == 0xdc00) {
          end--;
        }
        final part = rest.substring(0, end).trim();
        if (part.isNotEmpty) {
          atoms.add(Section(cue.start, part));
          total += part.length + 1;
        }
        rest = rest.substring(end).trimLeft();
      }
    }
  }
  if (atoms.isEmpty) throw const BriefError('没有可用于总结的内容。');
  final wanted =
      desired ?? (total < 90 ? 1 : (total / 480).ceil().clamp(3, 10));
  final target = min(budget, max(35, (total / wanted).ceil()));
  final out = <Section>[];
  var start = atoms.first.ms;
  var text = StringBuffer();
  for (final atom in atoms) {
    final full = text.length + 1 + atom.text.length > budget;
    final enough =
        text.length >= target * 0.85 &&
        text.length + atom.text.length > target * 1.12;
    if (text.isNotEmpty && (full || enough && out.length < wanted - 1)) {
      out.add(Section(start, text.toString()));
      start = atom.ms;
      text = StringBuffer();
    }
    if (text.isNotEmpty) text.write(' ');
    text.write(atom.text);
  }
  if (text.isNotEmpty) out.add(Section(start, text.toString()));
  return out;
}

String shorten(String text, int limit) {
  final s = cleanLine(text);
  if (s.length <= limit) return s;
  final safe = String.fromCharCodes(s.runes.take(limit - 1));
  final stop = max(safe.lastIndexOf('。'), safe.lastIndexOf('，'));
  return stop > safe.length * 0.6 ? '${safe.substring(0, stop)}…' : '$safe…';
}

final _words = RegExp(r'[a-zA-Z0-9]+|[\u3400-\u9fff]+');
final _filler = RegExp(r'三连|别忘了点赞|欢迎关注|关注我们|下期再见|感谢观看|一键关注|大家好[，。]?我是|订阅频道');
final _significant = RegExp(r'因此|所以|核心|首先|其次|关键|注意|需要|建议|总结|最后|具体|例如|\d+[%％]');

Set<String> _terms(String line) {
  final tokens = <String>{};
  for (final word in _words.allMatches(line.toLowerCase())) {
    final w = word[0]!;
    if (w.codeUnitAt(0) < 128) {
      if (w.length > 1) tokens.add(w);
      continue;
    }
    for (var i = 1; i < w.length; i++) {
      tokens.add(w.substring(i - 1, i + 1));
    }
  }
  return tokens;
}

double similarity(String a, String b) {
  if (a == b) return 1;
  final x = _terms(a), y = _terms(b);
  if (x.isEmpty || y.isEmpty) return 0;
  return x.intersection(y).length / sqrt(x.length * y.length);
}

/// A transparent, download-free alternative. Rank real sentences by shared
/// topic terms, downweight intros/outros and avoid near-duplicate highlights.
String representative(String text) {
  final sentences = text
      .split(RegExp(r'(?<=[。！？!?；])|\s+(?=[\u3400-\u9fff])'))
      .map((v) => v.trim())
      .where((v) => v.length >= 6)
      .toList();
  if (sentences.isEmpty) return shorten(text, 95);
  final tokens = sentences.map(_terms).toList();
  final count = <String, int>{};
  for (final bag in tokens) {
    for (final t in bag) {
      count[t] = (count[t] ?? 0) + 1;
    }
  }
  var best = 0;
  var score = double.negativeInfinity;
  for (var i = 0; i < sentences.length; i++) {
    final line = sentences[i];
    final topic = tokens[i].fold<double>(0, (s, t) => s + log(count[t]!));
    final value =
        topic / sqrt(max(1, tokens[i].length)) +
        (_significant.hasMatch(line) ? 1.3 : 0) -
        (_filler.hasMatch(line) ? 4 : 0) +
        min(line.length, 38) / 48 -
        min(i * 0.04, 0.35);
    if (value > score) {
      score = value;
      best = i;
    }
  }
  return shorten(sentences[best], 95);
}

List<Highlight> uniqueMoments(List<Highlight> all, {int limit = 12}) {
  final items = <Highlight>[];
  for (final item in all) {
    if (items.isNotEmpty && items.last.ms == item.ms) continue;
    if (items.isNotEmpty && similarity(items.last.text, item.text) > 0.84) {
      continue;
    }
    items.add(item);
  }
  if (items.length <= limit) return items;
  return [
    for (var i = 0; i < limit; i++)
      items[(i * (items.length - 1) / (limit - 1)).round()],
  ];
}

Summary extract(List<Cue> cues, {required bool timed}) {
  final sections = divide(cues, desired: 6);
  final moments = uniqueMoments([
    for (final section in sections)
      Highlight(section.ms, representative(section.text)),
  ]);
  final candidates = timed
      ? moments.map((h) => h.text)
      : sections.map((s) => representative(s.text));
  final selected = <String>[];
  for (final text in candidates) {
    if (selected.every((prev) => similarity(prev, text) < 0.65)) {
      selected.add(text);
    }
    if (selected.length >= 6) break;
  }
  final lead = representative(selected.join('。'));
  return Summary(
    lead: lead,
    points: selected,
    timeline: timed ? moments : [],
    engine: '原句摘录',
  );
}
