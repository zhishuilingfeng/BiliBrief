import 'dart:io';

import 'package:bilibrief/core/markdown.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/services/command.dart';
import 'package:bilibrief/services/models.dart';
import 'package:bilibrief/services/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory work;
  late ModelStore store;
  late BriefTask job;
  setUp(() async {
    work = await Directory.systemTemp.createTemp('offline-brief-');
    store = ModelStore(Directory('${work.path}/models'));
    job = BriefTask(
      store,
      Directory('${work.path}/audio'),
      CancelToken(),
      (_, _) {},
      (m) => fail('Unexpected download request for $m'),
      selected: null,
    );
  });
  tearDown(() async {
    await work.delete(recursive: true);
  });

  test(
    'offline SRT to Markdown to a new local note works without models',
    () async {
      final srt = File('docs/sample.srt');
      final first = await job.fromFile(srt, '合上书.srt');
      expect(first.video.title, '合上书');
      expect(first.summary.engine, '原句摘录');
      expect(first.cues.length, 8);
      final offsets = first.cues.map((c) => c.start).toSet();
      expect(
        first.summary.timeline.every((h) => offsets.contains(h.ms)),
        isTrue,
      );
      final target = File('${work.path}/带 到手机.md');
      await target.writeAsString(markdown(first));
      final second = await job.fromFile(target, '带 到手机.md');
      expect(second.video.title, '合上书');
      expect(second.summary.lead, first.summary.lead);
      expect(second.summary.points, first.summary.points);
      expect(
        second.summary.timeline.map((v) => v.ms),
        first.summary.timeline.map((v) => v.ms),
      );
      expect(second.cues, isEmpty);
      expect(await store.root.exists(), isFalse);
      expect(await job.scratch.exists(), isFalse);
    },
  );

  test(
    'Windows batch never clobbers a note and accepts spaces in paths',
    () async {
      final old = File('${work.path}/已有 笔记.md');
      await old.writeAsString('保留');
      final input = File('docs/sample.srt').absolute.path;
      expect(await runCommand(work, [input, old.path, '--extract']), 73);
      expect(await old.readAsString(), '保留');
      final fresh = File('${work.path}/新 笔记.md');
      expect(await runCommand(work, [input, fresh.path, '--extract']), 0);
      expect(
        importMarkdown(await fresh.readAsString()).summary.timeline,
        isNotEmpty,
      );
      expect(await store.root.exists(), isFalse);
    },
  );

  test('missing input and cancellation leave no files', () async {
    expect(
      await runCommand(work, [
        '${work.path}/missing.srt',
        '${work.path}/missing.md',
        '--extract',
      ]),
      66,
    );
    job.token.cancel();
    await expectLater(
      job.fromFile(File('docs/sample.srt'), 'sample.srt'),
      throwsA(isA<Cancelled>()),
    );
    expect(await work.list().isEmpty, isTrue);
  });

  test('mobile starts light and partial downloads can be removed', () async {
    expect(store.defaultWriter(desktop: false), Model.small);
    expect(store.defaultWriter(desktop: true), Model.standard);
    final pretend = Model.speech.files.last;
    await store.root.create(recursive: true);
    await store.partial(pretend).writeAsBytes([1, 2, 3]);
    expect(store.installed(Model.speech), isFalse);
    expect(store.stored(Model.speech), 3);
    await store.remove(Model.speech);
    expect(store.stored(Model.speech), 0);
    expect(Model.quality.size, greaterThan(Model.standard.size));
    expect(Model.standard.size, greaterThan(Model.small.size));
  });
}
