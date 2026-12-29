import 'models.dart';
import 'transcript.dart';
import 'links.dart';

String _escape(String input) =>
    cleanLine(input)
        .replaceAllMapped(RegExp(r'[\\`*_~<>\[\]#!|]'), (m) => '\\${m[0]}');
String _plain(String text) => cleanLine(
  text.replaceAllMapped(RegExp(r'\\([\\`*_~<>\[\]#!|])'), (m) => m[1]!),
);

String markdown(Note note) {
  final ref = note.video.ref;
  final body = StringBuffer()
    ..writeln('# ${_escape(note.video.title)}')
    ..writeln()
    ..writeln('<!-- BiliBrief 1 -->');
  if (ref != null) body.writeln('[打开 B 站视频](${ref.link()})');
  if (note.video.by.isNotEmpty) body.writeln('作者　${_escape(note.video.by)}');
  body
    ..writeln()
    ..writeln('## 一句话结论')
    ..writeln()
    ..writeln('> ${_escape(note.summary.lead)}')
    ..writeln()
    ..writeln('## 核心要点')
    ..writeln();
  for (final point in note.summary.points) {
    body.writeln('- ${_escape(point)}');
  }
  if (note.hasTimes && note.summary.timeline.isNotEmpty) {
    body
      ..writeln()
      ..writeln('## 时间轴')
      ..writeln();
    for (final entry in note.summary.timeline) {
      final time = timestamp(entry.ms);
      final mark = ref != null ? '[$time](${ref.link(entry.ms)})' : '`$time`';
      body.writeln('- $mark ${_escape(entry.text)}');
    }
  }
  body
    ..writeln()
    ..writeln('---')
    ..writeln('拾帧 · ${_escape(note.summary.engine)}');
  return body.toString();
}

/// Deliberately parse our visible, self-contained export rather than running
/// an HTML renderer or opening arbitrary links from an imported document.
Note importMarkdown(String raw) {
  const error = BriefError('请选择由拾帧导出的 Markdown 笔记。');
  if (raw.length > 2 * 1024 * 1024) throw error;
  final lines = raw.replaceFirst('\uFEFF', '').split(RegExp(r'\r?\n'));
  if (!lines.first.startsWith('# ') ||
      !lines.contains('<!-- BiliBrief 1 -->')) {
    throw error;
  }
  final title = _plain(lines.first.substring(2));
  String by = '', lead = '', section = '';
  VideoRef? ref;
  final points = <String>[];
  final timeline = <Highlight>[];
  for (final line in lines.skip(1)) {
    if (line.startsWith('## ')) {
      section = line;
      continue;
    }
    if (line == '---') break;
    if (section.isEmpty && line.startsWith('[打开 B 站视频](')) {
      final m = RegExp(r'^\[打开 B 站视频\]\(([^)]+)\)$').firstMatch(line);
      if (m == null) throw error;
      final uri = Uri.tryParse(m[1]!);
      if (uri == null || (ref = refFromUrl(uri)) == null) throw error;
    } else if (section.isEmpty && line.startsWith('作者　')) {
      by = _plain(line.substring(3));
    } else if (section == '## 一句话结论' && line.startsWith('> ')) {
      lead = _plain(line.substring(2));
    } else if (section == '## 核心要点' && line.startsWith('- ')) {
      points.add(_plain(line.substring(2)));
    } else if (section == '## 时间轴' && line.startsWith('- ')) {
      final m = RegExp(r'^- (?:\[([\d:]+)\]\([^)]+\)|`([\d:]+)`) (.+)$')
          .firstMatch(line);
      if (m == null) throw error;
      final time = parseTime(m[1] ?? m[2]!);
      if (time == null ||
          time > maxVideoMs ||
          timeline.isNotEmpty && time < timeline.last.ms) {
        throw error;
      }
      timeline.add(Highlight(time, _plain(m[3]!)));
    }
  }
  if (title.isEmpty ||
      lead.isEmpty ||
      points.isEmpty ||
      points.length > 100 ||
      timeline.length > 500) {
    throw error;
  }
  return Note(
    id: Note.newId(),
    video: VideoInfo(title: title, by: by, ref: ref),
    summary: Summary(
      lead: lead,
      points: points,
      timeline: timeline,
      engine: '导入笔记',
    ),
    source: 'Markdown',
    created: DateTime.now(),
    hasTimes: timeline.isNotEmpty,
  );
}
