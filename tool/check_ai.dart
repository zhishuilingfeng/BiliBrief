import 'dart:convert';
import 'dart:io';

import 'package:bilibrief/core/example.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/services/summarizer.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    throw ArgumentError(
      'dart run tool/check_ai.dart /path/to/model.gguf [cpu]',
    );
  }
  final watch = Stopwatch()..start();
  final s =
      await LocalWriter(
        args.first,
        'Qwen2.5',
        cpuOnly: args.contains('cpu'),
      ).write(
        sampleCues,
        true,
        CancelToken(),
        (s, p) => stderr.writeln('$s ${watch.elapsed}'),
      );
  stdout.writeln(jsonEncode(s.toJson()));
  stdout.writeln(watch.elapsed);
}
