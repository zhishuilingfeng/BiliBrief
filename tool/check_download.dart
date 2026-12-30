import 'dart:io';

import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/services/models.dart';

/// Opt-in online check. Only fetch the small tokenizer, then retry with a
/// partial file to exercise both Range and servers that ignore Range.
Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('bilibrief-tokenizer-');
  try {
    final store = ModelStore(dir);
    final entry = Model.speech.files.last;
    Future<void> run() async {
      await store.fetch(entry, CancelToken(), (_) {}, () {});
      if (await store.local(entry).length() != entry.bytes) {
        throw StateError('Incomplete file');
      }
    }

    await run();
    final bytes = await store.local(entry).readAsBytes();
    await store.partial(entry).writeAsBytes(bytes.sublist(0, 20000));
    await store.local(entry).delete();
    await run();
    stdout.writeln('Verified ${entry.file} and resume (${entry.bytes} bytes)');
  } finally {
    await dir.delete(recursive: true);
  }
}
