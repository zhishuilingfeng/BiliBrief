import 'dart:io';

import 'package:bilibrief/services/speech.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/services/models.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    throw ArgumentError(
      'dart run tool/check_speech.dart models/ mono16k.pcm [rate] [channels]',
    );
  }
  final store = ModelStore(Directory(args[0]));
  final file = File(args[1]);
  final text = await transcribe(
    pcm: PcmAudio(
      file.path,
      args.length > 2 ? int.parse(args[2]) : 16000,
      args.length > 3 ? int.parse(args[3]) : 1,
    ),
    model: store.modelPath(Model.speech),
    tokens: store.local(Model.speech.files.last).path,
    cancelFile: '${file.path}.cancel',
    cancel: CancelToken(),
    progress: (s, _) => stderr.writeln(s),
  );
  for (final c in text) {
    stdout.writeln('${timestamp(c.start)} ${c.text}');
  }
}
