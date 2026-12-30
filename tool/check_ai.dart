import 'dart:convert';
import 'dart:io';

import 'package:bilibrief/core/example.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/core/transcript.dart';
import 'package:bilibrief/services/summarizer.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    throw ArgumentError(
      'dart run tool/check_ai.dart /path/to/model.gguf [cpu] [timecoded.txt]',
    );
  }
  final watch = Stopwatch()..start();
  final source = args.skip(1).where((s) => s != 'cpu').firstOrNull;
  final cues = source == null ? sampleCues : <Cue>[];
  if (source != null) {
    for (final line in await File(source).readAsLines()) {
      final i = line.indexOf(' ');
      if (i < 0) continue;
      final time = parseTime(line.substring(0, i));
      if (time == null) {
        throw const FormatException('Expected one timestamped line per cue.');
      }
      cues.add(Cue(time, time + 1, line.substring(i + 1)));
    }
  }
  final s =
      await LocalWriter(
        args.first,
        args.first.contains('Qwen3') ? 'Qwen3' : 'Qwen2.5',
        title: Platform.environment['BRIEF_TITLE'] ?? '',
        cpuOnly: args.contains('cpu'),
      ).write(
        cues,
        true,
        CancelToken(),
        (s, p) => stderr.writeln('$s ${watch.elapsed}'),
      );
  stdout.writeln(jsonEncode(s.toJson()));
  stdout.writeln(watch.elapsed);
}
