import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import 'speech.dart';

const native = MethodChannel('io.github.zhishuilingfeng.bilibrief/device');
typedef _Native = Int32 Function(
  Pointer<Utf16>,
  Pointer<Utf16>,
  Pointer<Utf16>,
);
typedef _Dart = int Function(Pointer<Utf16>, Pointer<Utf16>, Pointer<Utf16>);

int _windows(String path, String dst, String stop) {
  final run = DynamicLibrary.executable().lookupFunction<_Native, _Dart>(
    'DecodeBriefAudio',
  );
  final a = path.toNativeUtf16(),
      b = dst.toNativeUtf16(),
      c = stop.toNativeUtf16();
  try {
    return run(a, b, c);
  } finally {
    malloc.free(a);
    malloc.free(b);
    malloc.free(c);
  }
}

Future<PcmAudio> decodeMedia(String path, String dst, String stop) async {
  final format = Platform.isWindows
      ? await Isolate.run(() => _windows(path, dst, stop))
      : await native.invokeMethod<int>('decode', {
              'input': path,
              'output': dst,
              'stop': stop,
            }) ??
            0;
  if (format <= 0) {
    throw const BriefError('未能解码音轨。请使用含有声音的 MP4、M4A、MP3 或 WAV 文件。');
  }
  return PcmAudio(dst, format ~/ 16, format % 16);
}
