import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../core/models.dart';
import '../core/transcript.dart';
import '../core/markdown.dart';
import 'bilibili.dart';
import 'decoder.dart';
import 'models.dart';
import 'speech.dart';
import 'summarizer.dart';
import 'transport.dart';
import '../core/outline.dart';

String friendlyError(Object e) {
  if (e is BriefError) return e.message;
  if (e is TimeoutException ||
      e is SocketException ||
      e is HttpException ||
      e is HandshakeException) {
    return '网络连接中断。请检查网络，或换用本地字幕和音视频。';
  }
  if (e is FileSystemException) return '无法读写文件。请检查文件权限与可用空间。';
  if (e is FormatException) return '无法识别内容，请确认链接或 UTF-8 文件格式。';
  return '未能完成处理。请重新选择文件，或切换到轻量模型后重试。';
}

class BriefTask {
  BriefTask(
    this.models,
    this.scratch,
    this.token,
    this.progress,
    this.requestDownload, {
    required this.selected,
    this.cpuOnly = false,
  });
  final ModelStore models;
  final Directory scratch;
  final CancelToken token;
  final Progress progress;
  final Future<bool> Function(Model) requestDownload;
  final Model? selected;
  final bool cpuOnly;

  Future<void> prepare(Model model) async {
    token.check();
    if (!models.installed(model) && !await requestDownload(model)) {
      throw const Cancelled();
    }
    await models.ensure(model, token, progress);
  }

  Future<Note> finish(VideoInfo video, Transcript script, String source) async {
    token.check();
    final model = selected;
    late final Summary summary;
    if (model == null) {
      progress('从原文选取要点', null);
      summary = await _extract(script);
    } else {
      await prepare(model);
      try {
        summary = await LocalWriter(
          models.modelPath(model),
          model.nameTag,
          cpuOnly: cpuOnly,
          title: video.title,
        ).write(script.cues, script.hasTimes, token, progress);
      } on Object {
        token.check();
        throw const BriefError('本地模型未能完成总结。请在模型设置中改用 CPU、轻量模型，或选择原句摘录。');
      }
    }
    token.check();
    return Note(
      id: Note.newId(),
      video: video,
      summary: summary,
      source: source,
      created: DateTime.now(),
      cues: script.cues,
      hasTimes: script.hasTimes,
    );
  }

  static Future<Summary> _extract(Transcript script) =>
      Isolate.run(() => extract(script.cues, timed: script.hasTimes));

  Future<Note> fromVideo(String input) async {
    progress('读取 B 站视频信息', null);
    final net = BiliHttp(token);
    try {
      final client = BiliClient(net);
      final video = await client.inspect(input);
      token.check();
      progress('查找公开字幕', null);
      final track = await client.captions(video);
      token.check();
      if (track != null) {
        return await finish(
          video.info,
          Transcript(track.cues),
          '字幕 · ${track.language}',
        );
      }
      if (video.info.duration > maxVideoMs) {
        throw const BriefError('视频超过 6 小时，建议分段导入。');
      }
      progress('未取得字幕，准备本机转写', null);
      await prepare(Model.speech);
      final urls = await client.audioTracks(video);
      return await _withAudio((dir) async {
        final file = File(p.join(dir.path, 'track.m4a'));
        await client.download(urls, file, progress);
        return _recognize(file, dir, video.info);
      });
    } finally {
      net.close();
    }
  }

  Future<Note> fromFile(File file, String filename, {String link = ''}) async {
    final ext = p.extension(filename).toLowerCase().replaceFirst('.', '');
    final title = cleanLine(p.basenameWithoutExtension(filename));
    if (['md', 'srt', 'vtt', 'txt', 'json'].contains(ext)) {
      if (await file.length() > maxSubtitleBytes) {
        throw const BriefError('文本文件限 8 MB 以内。');
      }
      final text = await file.readAsString();
      if (ext == 'md') return importMarkdown(text);
      final transcript = parseTranscript(text, extension: ext);
      VideoInfo video = VideoInfo(
        title: title,
        duration: transcript.cues.last.end,
      );
      if (link.trim().isNotEmpty) {
        final net = BiliHttp(token);
        try {
          video = (await BiliClient(net).inspect(link)).info;
        } finally {
          net.close();
        }
      }
      return finish(video, transcript, '本地文稿');
    }
    if (![
      'mp4',
      'mov',
      'm4a',
      'm4s',
      'wav',
      'aac',
      'mp3',
      'mkv',
      'webm',
      'flac',
    ].contains(ext)) {
      throw const BriefError(
        '请导入音视频、SRT、VTT、TXT、B 站 JSON 字幕，或拾帧导出的 Markdown 笔记。',
      );
    }
    await prepare(Model.speech);
    return _withAudio((dir) => _recognize(file, dir, VideoInfo(title: title)));
  }

  Future<Note> _withAudio(Future<Note> Function(Directory) run) async {
    await scratch.create(recursive: true);
    final dir = await scratch.createTemp('audio-');
    final file = File(p.join(dir.path, 'cancel'));
    void stop() {
      try {
        file.createSync();
      } on FileSystemException {
        /* Already removed. */
      }
    }

    try {
      token.onCancel(stop);
      return await run(dir);
    } finally {
      token.remove(stop);
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  }

  Future<Note> _recognize(File file, Directory dir, VideoInfo info) async {
    token.check();
    progress('在本机解码音轨', null);
    final stop = p.join(dir.path, 'cancel');
    final pcm = await decodeMedia(
      file.path,
      p.join(dir.path, 'mono.pcm'),
      stop,
    );
    token.check();
    progress('加载语音模型', null);
    final cues = await transcribe(
      pcm: pcm,
      model: models.modelPath(Model.speech),
      tokens: models.local(Model.speech.files.last).path,
      cancelFile: stop,
      progress: progress,
      cancel: token,
    );
    await File(pcm.path).delete();
    if (p.dirname(file.path) == dir.path) await file.delete();
    final video = info.duration > 0
        ? info
        : VideoInfo(
            title: info.title,
            by: info.by,
            ref: info.ref,
            duration: cues.last.end,
          );
    return finish(video, Transcript(cues), '本机转写');
  }
}
