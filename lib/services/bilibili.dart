import 'dart:async';
import 'dart:io';

import '../core/links.dart';
import '../core/models.dart';
import '../core/transcript.dart';
import 'transport.dart';

class VideoPart {
  const VideoPart(this.page, this.cid, this.name, this.duration);
  final int page;
  final int cid;
  final String name;
  final int duration;
}

class BiliVideo {
  const BiliVideo(this.info, this.cid, this.parts, this.tracks);
  final VideoInfo info;
  final int cid;
  final List<VideoPart> parts;
  final List<Map> tracks;

  Map<String, String> get params => {'bvid': info.ref!.id, 'cid': '$cid'};
}

class Captions {
  const Captions(this.cues, this.language);
  final List<Cue> cues;
  final String language;
}

List<Map> _list(Object? raw) =>
    raw is List ? raw.whereType<Map>().toList() : [];

int _priority(Map sub) {
  final lang = '${sub['lan']}'.toLowerCase();
  final auto = lang.startsWith('ai-') || sub['ai_type'] == 1;
  if (lang.contains('zh') || lang.contains('cmn')) return auto ? 1 : 0;
  if (lang.contains('en')) return auto ? 3 : 2;
  return 4;
}

Uri? _mediaUrl(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw.startsWith('//') ? 'https:$raw' : raw);
  if (uri == null || !['http', 'https'].contains(uri.scheme)) return null;
  final https = uri.replace(scheme: 'https');
  return isPlatformHost(https) ? https : null;
}

class BiliClient {
  BiliClient(this.net);
  final VideoTransport net;

  Future<Map> _api(String path, Map<String, String> params) async {
    final response = await net.json(
      Uri.https('api.bilibili.com', path, params),
    );
    final code = response['code'];
    if (code != 0 || response['data'] is! Map) {
      throw BriefError(switch (code) {
        -404 || 62002 => '找不到这个视频，可能已下架。请检查链接。',
        -403 || 62012 || 62004 => '这个视频需要额外权限。请导入你有权使用的字幕或本地文件。',
        -412 || -352 || -509 => 'B 站暂时限制了请求，请稍后再试，或改用本地文件。',
        _ => 'B 站未能提供视频信息（$code）。可改用本地字幕或音视频。',
      });
    }
    return response['data'];
  }

  Future<BiliVideo> inspect(String input) async {
    final ref = await resolveVideo(input, net.redirect);
    final data = await _api(
      '/x/web-interface/view',
      ref.id.startsWith('BV') ? {'bvid': ref.id} : {'aid': ref.id.substring(2)},
    );
    final bvid = data['bvid'];
    if (bvid is! String || !VideoRef(bvid).valid) {
      throw const BriefError('无效的视频信息。');
    }
    final parts = <VideoPart>[];
    for (final item in _list(data['pages'])) {
      if (item['cid'] is! int || item['page'] is! int) continue;
      parts.add(
        VideoPart(
          item['page'],
          item['cid'],
          cleanLine('${item["part"] ?? ""}'),
          ((item['duration'] as num?) ?? 0).round() * 1000,
        ),
      );
    }
    if (parts.isEmpty && data['cid'] is int) {
      parts.add(
        VideoPart(
          1,
          data['cid'],
          '',
          ((data['duration'] as num?) ?? 0).round() * 1000,
        ),
      );
    }
    final part = parts.where((v) => v.page == ref.page).firstOrNull;
    if (part == null) throw BriefError('视频没有第 ${ref.page} P，请检查链接中的 p 参数。');
    final title = cleanLine('${data["title"] ?? "B 站视频"}');
    final author = data['owner'] is Map
        ? cleanLine('${data['owner']['name'] ?? ''}')
        : '';
    final info = VideoInfo(
      title: parts.length > 1 ? '$title · P${part.page} ${part.name}' : title,
      by: author,
      ref: VideoRef(bvid, page: part.page),
      duration: part.duration,
    );
    return BiliVideo(
      info,
      part.cid,
      parts,
      data['subtitle'] is Map && data['cid'] == part.cid
          ? _list(data['subtitle']['list'])
          : [],
    );
  }

  /// An empty anonymous subtitle list is common. It is distinct from a
  /// permission to read private subtitles. Only publicly returned URLs are used.
  Future<Captions?> captions(BiliVideo video) async {
    final tracks = [...video.tracks];
    try {
      final player = await _api('/x/player/v2', video.params);
      if (player['subtitle'] is Map) {
        tracks.addAll(_list(player['subtitle']['subtitles']));
      }
    } on Cancelled {
      rethrow;
    } on Object {
      /* The public audio route may still be available. */
    }
    tracks.sort((a, b) => _priority(a).compareTo(_priority(b)));
    final seen = <Uri>{};
    for (final track in tracks) {
      final url = _mediaUrl(track['subtitle_url']);
      if (url == null || !seen.add(url)) continue;
      try {
        final cues = biliCues(await net.json(url));
        return Captions(
          cues,
          cleanLine('${track['lan_doc'] ?? track['lan'] ?? '字幕'}'),
        );
      } on Cancelled {
        rethrow;
      } on Object {
        /* Try another public track. */
      }
      if (seen.length >= 6) break;
    }
    return null;
  }

  Future<List<Uri>> audioTracks(BiliVideo video) async {
    final data = await _api('/x/player/playurl', {
      ...video.params,
      'fnval': '16',
      'qn': '16',
      'fourk': '0',
    });
    if (data['is_preview'] == 1 || data['is_preview'] == true) {
      throw const BriefError('B 站只提供了试看内容，请导入完整的本地文件。');
    }
    final dash = data['dash'];
    final audio = _list(dash is Map ? dash['audio'] : null)
      ..removeWhere((a) => !'${a["codecs"]}'.startsWith('mp4a'))
      ..sort(
        (a, b) => ((a['bandwidth'] ?? 0) as num).compareTo(b['bandwidth'] ?? 0),
      );
    final urls = <Uri>{};
    for (final track in audio) {
      final backups = track['backupUrl'] ?? track['backup_url'];
      for (final value in [
        track['baseUrl'] ?? track['base_url'],
        if (backups is List) ...backups,
      ]) {
        final uri = _mediaUrl(value);
        if (uri != null) urls.add(uri);
      }
    }
    if (urls.isEmpty) throw const BriefError('未取得公开字幕或可用音轨。请导入自己的字幕、音频或视频文件。');
    return urls.take(4).toList();
  }

  Future<void> download(List<Uri> urls, File target, Progress progress) async {
    for (final url in urls) {
      try {
        await net.audio(url, target, progress);
        return;
      } on Cancelled {
        rethrow;
      } on FileSystemException {
        rethrow;
      } on Object {
        if (url == urls.last) rethrow;
      }
    }
  }
}
