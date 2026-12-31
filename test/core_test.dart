import 'dart:io';
import 'dart:typed_data';

import 'package:bilibrief/core/example.dart';
import 'package:bilibrief/core/links.dart';
import 'package:bilibrief/core/markdown.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/core/outline.dart';
import 'package:bilibrief/core/transcript.dart';
import 'package:bilibrief/services/library.dart';
import 'package:bilibrief/services/speech.dart';
import 'package:bilibrief/services/transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Uri> never(Uri uri) => throw StateError('unexpected network request');
  test('BV, av and selected multi-part links', () async {
    expect((await resolveVideo('BV1zx411g7gq', never)).id, 'BV1zx411g7gq');
    expect(
      const VideoRef('BV1zx411g7gq').link().toString(),
      'https://www.bilibili.com/video/BV1zx411g7gq/',
    );
    expect((await resolveVideo('AV170001', never)).id, 'av170001');
    final v = await resolveVideo(
      '【课程】 https://m.bilibili.com/video/BV1zx411g7gq/?p=3&from=share，打开',
      never,
    );
    expect(
      v.link(62500).toString(),
      'https://www.bilibili.com/video/BV1zx411g7gq/?p=3&t=62',
    );
  });
  test('short link uses only Bilibili origins', () async {
    final v = await resolveVideo(
      'https://b23.tv/Abc',
      (u) async =>
          Uri.parse('https://www.bilibili.com/video/BV1zx411g7gq/?p=7'),
    );
    expect(v.page, 7);
    await expectLater(
      resolveVideo(
        'https://b23.tv/Abc',
        (u) async => Uri.parse('https://host.invalid/video/BV1zx411g7gq/'),
      ),
      throwsA(isA<BriefError>()),
    );
    for (final url in [
      'https://127.0.0.1/video/BV1zx411g7gq',
      'https://evilbilibili.com/video/av1',
      'https://www.bilibili.com@localhost',
      'file:///C:/data',
    ]) {
      expect(isPlatformHost(Uri.parse(url)), isFalse);
      await expectLater(resolveVideo(url, never), throwsA(isA<BriefError>()));
    }
  });
  test('SRT timestamps are not rounded and VTT settings are ignored', () {
    final s = parseTranscript(
      '\ufeff1\r\n00:00:01,328 --> 00:00:03,420\r\n<i>中文</i>\r\n第二行',
    );
    expect(s.cues.single.start, 1328);
    expect(s.cues.single.text, '中文 第二行');
    expect(
      parseTranscript('WEBVTT\n\n00:09.000 --> 00:13.000 align:left\n一')
          .cues
          .first
          .end,
      13000,
    );
    expect(parseTime('02:13:59.1'), 8039100);
    expect(parseTime('00:70:44'), isNull);
    expect(timestamp(8090100), '02:14:50');
  });
  test('untimed text has no fabricated timeline', () {
    final raw = parseTranscript('今天讨论本地推理。隐私需要可验证的实现。');
    expect(raw.hasTimes, isFalse);
    expect(extract(raw.cues, timed: raw.hasTimes).timeline, isEmpty);
  });
  test('Bilibili JSON filters empty cues and merges adjacent repetitions', () {
    final result = biliCues({
      'body': [
        {'from': 1, 'to': 2, 'content': '一句'},
        {'from': 0, 'to': 1, 'content': '一句'},
        {'from': 3, 'to': 4, 'content': '  '},
      ],
    });
    expect(result.single.end, 2000);
    expect(result.first.start, 0);
  });
  test('long transcripts preserve start offsets through splitting', () {
    final s = divide(
      List.generate(
        500,
        (n) => Cue(n * 1000, n * 1000 + 900, '这是第 $n 个句子，请核对。'),
      ),
    );
    expect(s.every((v) => v.text.length <= 1700 && v.ms % 1000 == 0), isTrue);
    expect(s.last.text, contains('499'));
  });
  test('Markdown can be reimported and preserves the video page', () {
    final sample = sampleNote();
    final note = Note(
      id: Note.newId(),
      video: const VideoInfo(
        title: '方法 [附图] *',
        ref: VideoRef('BV1zx411g7gq', page: 2),
      ),
      summary: sample.summary,
      created: DateTime.now(),
      source: '字幕',
    );
    final data = markdown(note);
    final read = importMarkdown(data);
    expect(read.video.title, note.video.title);
    expect(read.summary.lead, note.summary.lead);
    expect(read.summary.points, note.summary.points);
    expect(
      read.video.ref!.link(read.summary.timeline.last.ms).query,
      'p=2&t=56',
    );
    expect(
      () => importMarkdown(data.replaceAll('www.bilibili.com', 'example.com')),
      throwsA(isA<BriefError>()),
    );
    expect(importMarkdown(markdown(sample)).summary.timeline.length, 4);
  });
  test('downmix and resample 44.1k without cumulative clock drift', () {
    final input = Int16List(44100 * 2);
    for (var i = 0; i < input.length; i += 2) {
      input[i] = 16384;
    }
    final output = resample(input.buffer.asUint8List(), 44100, 2);
    expect(output.length, 16000);
    expect(output.last, closeTo(0.25, 0.001));
  });
  test('local shelf tolerates a corrupt entry, persists and deletes', () async {
    final dir = await Directory.systemTemp.createTemp('brief-test-');
    addTearDown(() => dir.delete(recursive: true));
    final store = Shelf(dir);
    final note = importMarkdown(markdown(sampleNote()));
    await store.save(note);
    await File('${dir.path}/bad.json').writeAsString('not json');
    expect((await store.read()).single.id, note.id);
    expect(store.unreadable, 1);
    await store.delete(note);
    expect(await store.read(), isEmpty);
  });
}
