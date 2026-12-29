import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../core/models.dart';
import '../core/transcript.dart';

const asrRate = 16000;

/// An interleaved, signed 16-bit little-endian PCM file. Decode once on
/// the device, then read only a bounded window from disk at a time.
class PcmAudio {
  const PcmAudio(this.path, this.rate, this.channels);
  final String path;
  final int rate;
  final int channels;
}

/// Area resampling averages all source samples covered by a 16 kHz frame.
/// Fractional weights preserve timing at non-integral ratios such as 44.1 kHz.
Float32List resample(Uint8List bytes, int rate, int channels) {
  final pcm = Int16List.view(
    bytes.buffer,
    bytes.offsetInBytes,
    bytes.length ~/ 2,
  );
  final frames = pcm.length ~/ channels;
  final length = frames * asrRate ~/ rate;
  final result = Float32List(length);
  final ratio = rate / asrRate;
  for (var i = 0; i < length; i++) {
    final left = i * ratio, right = (i + 1) * ratio;
    var value = 0.0;
    for (var k = left.floor(); k < right && k < frames; k++) {
      var mono = 0;
      for (var c = 0; c < channels; c++) {
        mono += pcm[k * channels + c];
      }
      value += mono * (min(right, k + 1.0) - max(left, k.toDouble()));
    }
    result[i] = value / (32768 * channels * ratio);
  }
  return result;
}

/// Select a low-energy 120 ms pause near the end of a recognition window.
/// Every frame after the cut is re-read as part of the next window.
int breakAt(Float32List s) {
  if (s.length < 16 * asrRate) return s.length;
  const width = asrRate * 12 ~/ 100;
  var best = s.length;
  var minimum = double.infinity;
  for (int i = asrRate * 10; i + width < s.length; i += width ~/ 3) {
    var sum = 0.0;
    for (var j = i; j < i + width; j += 4) {
      sum += s[j] * s[j];
    }
    final score = (sum + 0.0001) * (2 - i / s.length);
    if (score < minimum) {
      minimum = score;
      best = i + width ~/ 2;
    }
  }
  return best;
}

Future<List<Cue>> transcribe({
  required PcmAudio pcm,
  required String model,
  required String tokens,
  required String cancelFile,
  required Progress progress,
  required CancelToken cancel,
}) async {
  cancel.check();
  final receive = ReceivePort();
  final sub = receive.listen((message) {
    final item = message as (int, int);
    progress(
      '本机转写 · ${timestamp(item.$1)} / ${timestamp(item.$2)}',
      item.$1 / item.$2,
    );
  });
  try {
    final cues = await _start(pcm, model, tokens, cancelFile, receive.sendPort);
    cancel.check();
    if (cues.isEmpty) throw const BriefError('没有识别出清晰的语音。请检查音轨，或改用字幕。');
    return normalizeCues(cues);
  } finally {
    await sub.cancel();
    receive.close();
  }
}

// Keep the isolate boundary free of UI callbacks and native library instances.
Future<List<Cue>> _start(
  PcmAudio audio,
  String model,
  String tokens,
  String stop,
  SendPort port,
) => Isolate.run(() => _recognize(audio, model, tokens, stop, port));

List<Cue> _recognize(
  PcmAudio audio,
  String model,
  String tokens,
  String stop,
  SendPort port,
) {
  final rate = audio.rate, channels = audio.channels;
  if (rate < 8000 || rate > 192000 || channels < 1 || channels > 8) {
    throw const BriefError('不支持该音轨的采样率或声道数。');
  }
  final bytesPerFrame = channels * 2;
  final file = File(audio.path);
  final frames = file.lengthSync() ~/ bytesPerFrame;
  final ms = frames * 1000 ~/ rate;
  if (ms < 200) throw const BriefError('音频太短，无法转写。');
  if (ms > maxVideoMs) throw const BriefError('目前每次可转写 6 小时以内的音视频。');
  if (Platform.isWindows) {
    // System32 may contain an older ONNX Runtime than the one our C API needs.
    final packaged = File(Platform.resolvedExecutable).parent.path;
    final source = sherpa.resolveSherpaOnnxPathSync();
    final folder = File('$packaged\\onnxruntime.dll').existsSync()
        ? packaged
        : source;
    if (folder == null) throw const BriefError('语音组件缺失，请解压整个 Windows 发行包。');
    DynamicLibrary.open('$folder\\onnxruntime.dll');
    sherpa.initBindings(folder);
  } else {
    sherpa.initBindings();
  }
  final recognizer = sherpa.OfflineRecognizer(
    sherpa.OfflineRecognizerConfig(
      model: sherpa.OfflineModelConfig(
        senseVoice: sherpa.OfflineSenseVoiceModelConfig(
          model: model,
          language: 'auto',
          useInverseTextNormalization: true,
        ),
        tokens: tokens,
        numThreads: Platform.numberOfProcessors.clamp(1, 4),
        debug: false,
      ),
    ),
  );
  final output = <Cue>[];
  final flag = File(stop);
  try {
    final input = file.openSync();
    try {
      var offset = 0;
      while (offset < frames) {
        if (flag.existsSync()) throw const Cancelled();
        port.send((offset * 1000 ~/ rate, ms));
        final requested = min(frames - offset, rate * 20);
        input.setPositionSync(offset * bytesPerFrame);
        final bytes = input.readSync(requested * bytesPerFrame);
        final window = resample(bytes, rate, channels);
        if (window.length < asrRate ~/ 5) break;
        final cut = offset + requested == frames
            ? window.length
            : breakAt(window);
        final from = offset * 1000 ~/ rate;
        offset += cut == window.length
            ? requested
            : (cut * rate / asrRate).round();
        final chunk = Float32List.sublistView(window, 0, cut);
        var power = 0.0;
        for (int i = 0; i < cut; i += 5) {
          power += chunk[i] * chunk[i];
        }
        if (power * 5 / cut < 1e-8) continue;
        final stream = recognizer.createStream();
        try {
          stream.acceptWaveform(samples: chunk, sampleRate: asrRate);
          recognizer.decode(stream);
          final text = cleanLine(
            recognizer
                .getResult(stream)
                .text
                .replaceAll(RegExp(r'<\|[^|]+\|>'), ''),
          );
          if (text.isNotEmpty) {
            output.add(Cue(from, offset * 1000 ~/ rate, text));
          }
        } finally {
          stream.free();
        }
      }
    } finally {
      input.closeSync();
    }
  } finally {
    recognizer.free();
  }
  return output;
}
