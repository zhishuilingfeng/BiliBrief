import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;

import '../core/models.dart';

enum Model {
  small('轻量总结', 'Qwen2.5 0.5B'),
  standard('标准总结', 'Qwen2.5 1.5B'),
  quality('精细总结', 'Qwen3 4B'),
  speech('语音转写', 'SenseVoice Small');

  const Model(this.label, this.nameTag);
  final String label;
  final String nameTag;
  List<ModelFile> get files => catalog[this]!;
  int get size => files.fold(0, (a, b) => a + b.bytes);
  String get footprint => formatBytes(size);
}

String formatBytes(int n) => n >= 1000000000
    ? '${(n / 1e9).toStringAsFixed(2)} GB'
    : '${(n / 1e6).toStringAsFixed(n < 10000000 ? 1 : 0)} MB';

class ModelFile {
  const ModelFile(this.file, this.bytes, this.digest, this.urls);
  final String file;
  final int bytes;
  final String digest;
  final List<String> urls;
}

const _asr =
    'csukuangfj/sherpa-onnx-sense-voice-zh-en-ja-ko-yue-2024-07-17/resolve/main';
const _small = 'qwen2.5-0.5b-instruct-q4_k_m.gguf';
const _standard = 'qwen2.5-1.5b-instruct-q4_k_m.gguf';
const _quality = 'Qwen3-4B-Instruct-2507-Q4_K_M.gguf';

const catalog = {
  Model.small: [
    ModelFile(
      _small,
      491400032,
      '74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db',
      [
        'https://www.modelscope.cn/models/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/master/$_small',
        'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/$_small',
      ],
    ),
  ],
  Model.standard: [
    ModelFile(
      _standard,
      1117320736,
      '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e',
      [
        'https://www.modelscope.cn/models/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/master/$_standard',
        'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/$_standard',
      ],
    ),
  ],
  Model.quality: [
    ModelFile(
      _quality,
      2497281120,
      '3605803b982cb64aead44f6c1b2ae36e3acdb41d8e46c8a94c6533bc4c67e597',
      [
        'https://www.modelscope.cn/models/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/master/$_quality',
        'https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/$_quality',
      ],
    ),
  ],
  Model.speech: [
    ModelFile(
      'model.int8.onnx',
      239233841,
      'c71f0ce00bec95b07744e116345e33d8cbbe08cef896382cf907bf4b51a2cd51',
      [
        'https://hf-mirror.com/$_asr/model.int8.onnx',
        'https://huggingface.co/$_asr/model.int8.onnx',
      ],
    ),
    ModelFile(
      'tokens.txt',
      315894,
      'f449eb28dc567533d7fa59be34e2abca8784f771850c78a47fb731a31429a1dc',
      [
        'https://hf-mirror.com/$_asr/tokens.txt',
        'https://huggingface.co/$_asr/tokens.txt',
      ],
    ),
  ],
};

Future<String> _digest(String name) async =>
    (await sha256.bind(File(name).openRead()).first).toString();

class ModelStore {
  ModelStore(this.root, {HttpClient Function()? newClient})
    : _newClient = newClient ?? HttpClient.new;
  final Directory root;
  final HttpClient Function() _newClient;
  final _verified = <String, DateTime>{};

  File local(ModelFile entry) => File(path.join(root.path, entry.file));
  File partial(ModelFile entry) => File('${local(entry).path}.part');
  String modelPath(Model model) => local(model.files.first).path;

  Model defaultWriter({required bool desktop}) {
    if (!desktop) return Model.small;
    return installed(Model.quality) ? Model.quality : Model.standard;
  }

  bool installed(Model m) => m.files.every(
    (f) => local(f).existsSync() && local(f).lengthSync() == f.bytes,
  );
  int stored(Model model) => model.files.fold(
    0,
    (n, e) =>
        n +
        (local(e).existsSync() ? local(e).lengthSync() : 0) +
        (partial(e).existsSync() ? partial(e).lengthSync() : 0),
  );

  Future<void> remove(Model m) async {
    for (final entry in m.files) {
      for (final file in [local(entry), partial(entry)]) {
        if (await file.exists()) await file.delete();
        _verified.remove(file.path);
      }
    }
  }

  Future<bool> _valid(File file, ModelFile entry) async {
    if (!await file.exists() || await file.length() != entry.bytes) {
      return false;
    }
    final stamp = await file.lastModified();
    if (_verified[file.path] == stamp) return true;
    final name = file.path;
    final hash = await Isolate.run(() => _digest(name));
    if (hash != entry.digest) return false;
    _verified[name] = stamp;
    return true;
  }

  Future<void> ensure(Model model, CancelToken token, Progress progress) async {
    await root.create(recursive: true);
    var offset = 0;
    for (final item in model.files) {
      token.check();
      final output = local(item);
      progress('校验 ${model.nameTag}', null);
      if (!await _valid(output, item)) {
        if (await output.exists()) {
          await output.delete();
          throw const BriefError('模型校验未通过。请重新下载模型。');
        }
        await fetch(item, token, (n) {
          final completed = n + offset;
          progress(
            '下载 ${model.nameTag} · ${formatBytes(completed)} / ${model.footprint}',
            completed / model.size,
          );
        }, () => progress('校验 ${model.nameTag}', null));
      }
      token.check();
      offset += item.bytes;
    }
  }

  Future<void> fetch(
    ModelFile item,
    CancelToken token,
    void Function(int) onBytes,
    void Function() checking,
  ) async {
    final tmp = partial(item);
    final client = _newClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = false;
    void abort() => client.close(force: true);
    token.onCancel(abort);
    try {
      for (final url in item.urls) {
        token.check();
        try {
          var start = await tmp.exists() ? await tmp.length() : 0;
          if (start > item.bytes) {
            await tmp.delete();
            start = 0;
          }
          if (start < item.bytes) {
            var uri = Uri.parse(url);
            for (var hop = 0; hop <= 6; hop++) {
              token.check();
              if (uri.scheme != 'https' || uri.userInfo.isNotEmpty) {
                throw const BriefError('模型下载地址无效。');
              }
              final req = await client
                  .getUrl(uri)
                  .timeout(const Duration(seconds: 30));
              req.followRedirects = false;
              req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
              if (start > 0) {
                req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-');
              }
              final response = await req.close().timeout(
                const Duration(seconds: 45),
              );
              if (response.isRedirect && hop < 6) {
                final next = response.headers.value('location');
                await response.listen(null).cancel();
                if (next == null) throw const BriefError('下载地址已失效。');
                uri = uri.resolve(next);
                continue;
              }
              final range = response.headers.value(
                HttpHeaders.contentRangeHeader,
              );
              if (response.statusCode == 200) {
                start = 0; // The origin ignored Range. Truncate instead of appending.
              } else if (response.statusCode != 206 ||
                  range != 'bytes $start-${item.bytes - 1}/${item.bytes}') {
                await response.listen(null).cancel();
                throw const BriefError('模型下载未完成。');
              }
              if (response.contentLength >= 0 &&
                  start + response.contentLength != item.bytes) {
                await response.listen(null).cancel();
                throw const BriefError('模型大小与预期不符。');
              }
              final sink = tmp.openWrite(
                mode: start > 0 ? FileMode.append : FileMode.write,
              );
              try {
                await sink.addStream(
                  response.timeout(const Duration(seconds: 45)).map((chunk) {
                    token.check();
                    start += chunk.length;
                    if (start > item.bytes) throw const BriefError('模型文件过大。');
                    onBytes(start);
                    return chunk;
                  }),
                );
              } finally {
                await sink.close();
              }
              break;
            }
          }
          token.check();
          if (start != item.bytes) throw const BriefError('模型下载中断。');
          checking();
          if (!await _valid(tmp, item)) {
            await tmp.delete();
            throw const BriefError('模型校验未通过，未加载此文件。');
          }
          token.check();
          final finalPath = local(item).path;
          await tmp.rename(finalPath);
          _verified[finalPath] = _verified.remove(tmp.path)!;
          return;
        } on Cancelled {
          rethrow;
        } on FileSystemException {
          rethrow;
        } on Object {
          token.check();
          if (url == item.urls.last) {
            throw const BriefError('模型下载失败。已保留可续传的部分，请检查网络或用「导入模型」安装。');
          }
        }
      }
    } finally {
      token.remove(abort);
      abort();
    }
  }

  /// Only the exact published weights are accepted, including offline imports.
  Future<ModelFile> installFile(
    File input,
    CancelToken token,
    Progress progress,
  ) async {
    await root.create(recursive: true);
    final size = await input.length();
    final candidate = catalog.values
        .expand((items) => items)
        .where((e) => e.bytes == size)
        .firstOrNull;
    if (candidate == null) throw const BriefError('文件大小不匹配，请选择模型页列出的原始文件。');
    final tmp = File('${local(candidate).path}.import');
    var copied = 0;
    try {
      final sink = tmp.openWrite();
      try {
        await sink.addStream(
          input.openRead().map((chunk) {
            token.check();
            copied += chunk.length;
            progress('导入 ${candidate.file}', copied / size);
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      progress('核对文件完整性', null);
      if (!await _valid(tmp, candidate)) throw const BriefError('文件校验不匹配，未安装。');
      token.check();
      final dest = local(candidate);
      await tmp.rename(dest.path);
      _verified[dest.path] = _verified.remove(tmp.path)!;
      final part = partial(candidate);
      if (await part.exists()) await part.delete();
      return candidate;
    } finally {
      if (await tmp.exists()) await tmp.delete();
    }
  }
}
