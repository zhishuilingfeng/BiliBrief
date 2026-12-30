import 'dart:io';

import 'package:path/path.dart' as p;

import '../core/markdown.dart';
import '../core/models.dart';
import 'models.dart';
import 'task.dart';

/// Batch entry point for the packaged Windows runner. Never downloads model
/// files, edits a user's source file, or replaces an existing note.
Future<int> runCommand(Directory root, List<String> args) async {
  void log(String line) {
    try {
      stderr.writeln(line);
    } on FileSystemException {
      /* The GUI build may have no console. */
    }
  }

  const writers = <String, Model?>{
    '--light': Model.small,
    '--standard': Model.standard,
    '--quality': Model.quality,
    '--extract': null,
  };
  final flags = args.skip(2).toSet();
  final selected = flags.where(writers.containsKey);
  if (args.length < 2 ||
      !args[1].toLowerCase().endsWith('.md') ||
      selected.length > 1 ||
      flags.any((v) => v != '--cpu' && !writers.containsKey(v))) {
    log(
      'bilibrief --summarize <URL|file> <new.md> [--light|--standard|--quality|--extract] [--cpu]',
    );
    return 64;
  }
  final target = File(args[1]).absolute;
  if (await target.exists() || !await target.parent.exists()) return 73;
  final token = CancelToken();
  final store = ModelStore(Directory(p.join(root.path, 'models')));
  final job = BriefTask(
    store,
    Directory(p.join(root.path, 'temp')),
    token,
    (s, f) {
      if (f == null) log(s);
    },
    (model) async => throw BriefError('请先在本机模型页安装 ${model.nameTag}。'),
    selected: selected.isEmpty
        ? store.defaultWriter(desktop: true)
        : writers[selected.single],
    cpuOnly: flags.contains('--cpu'),
  );
  try {
    final input = args.first;
    final file = File(input);
    final isVideo =
        input.startsWith('https://') ||
        input.startsWith('http://') ||
        RegExp(
          r'^(?:BV[0-9A-Za-z]{10}|av\d+)(?:\?p=\d+)?$',
          caseSensitive: false,
        ).hasMatch(input);
    if (!isVideo && !await file.exists()) return 66;
    final note = isVideo
        ? await job.fromVideo(input)
        : await job.fromFile(file.absolute, p.basename(input));
    await target.create(exclusive: true);
    await target.writeAsString(markdown(note), flush: true);
    return 0;
  } on Object catch (e) {
    log(friendlyError(e));
    return 1;
  }
}
