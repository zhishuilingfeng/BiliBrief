import 'dart:io';

import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/services/bilibili.dart';
import 'package:bilibrief/services/transport.dart';

/// Opt-in smoke test, never run in CI. The optional second argument saves an
/// authorized public speech track to a new file for local integration tests.
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    throw ArgumentError(
      'dart run tool/check_video.dart <Bilibili URL> [new.m4a]',
    );
  }
  final token = CancelToken();
  final transport = BiliHttp(token);
  final api = BiliClient(transport);
  try {
    final v = await api.inspect(args[0]);
    stdout.writeln(
      '${v.info.title} · ${timestamp(v.info.duration)} · ${v.parts.length} P',
    );
    final track = await api.captions(v);
    if (track != null) {
      stdout.writeln('${track.language}: ${track.cues.length} cues');
      return;
    }
    final urls = await api.audioTracks(v);
    stdout.writeln('Available audio sources: ${urls.length}');
    if (args.length == 2) {
      final file = File(args[1]);
      await file.create(exclusive: true);
      var last = 0;
      await api.download(urls, file, (label, value) {
        if (value != null && (value * 10).floor() > last) {
          last = (value * 10).floor();
          stdout.writeln(label);
        }
      });
      stdout.writeln('Received ${await file.length()} bytes');
    }
  } finally {
    transport.close();
  }
}
