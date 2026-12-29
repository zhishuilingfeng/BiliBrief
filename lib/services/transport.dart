import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/models.dart';

const _browser =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
const _timeout = Duration(seconds: 30);

bool isPlatformHost(Uri u) {
  if (u.scheme != 'https' || u.userInfo.isNotEmpty || u.hasPort) return false;
  const hosts = [
    'bilibili.com',
    'bilivideo.com',
    'bilivideo.cn',
    'hdslb.com',
    'b23.tv',
    'bili2233.cn',
  ];
  return hosts.any((h) => u.host == h || u.host.endsWith('.$h'));
}

abstract interface class VideoTransport {
  Future<Map<String, dynamic>> json(Uri url);
  Future<Uri> redirect(Uri url);
  Future<void> audio(Uri url, File target, Progress progress);
}

/// One client per task. No browser cookies, imported tokens, or server proxy.
class BiliHttp implements VideoTransport {
  BiliHttp(this.token) {
    token.onCancel(close);
  }

  final CancelToken token;
  final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = _browser;
  void close() {
    token.remove(close);
    _client.close(force: true);
  }

  Future<HttpClientResponse> _get(Uri initial, {bool follow = true}) async {
    var uri = initial;
    for (var hops = 0; hops <= 4; hops++) {
      token.check();
      if (!isPlatformHost(uri)) throw const BriefError('链接指向非 B 站域名，已停止读取。');
      final request = await _client.getUrl(uri).timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.refererHeader,
        'https://www.bilibili.com/',
      );
      final response = await request.close().timeout(_timeout);
      if (!follow) return response;
      if (response.isRedirect) {
        final to = response.headers.value('location');
        await response.listen(null).cancel();
        if (to == null) break;
        uri = uri.resolve(to);
        continue;
      }
      if (response.statusCode != 200) {
        await response.listen(null).cancel();
        throw BriefError(
          'B 站请求失败（HTTP ${response.statusCode}）。稍后再试，或导入已有字幕或音视频。',
        );
      }
      return response;
    }
    throw const BriefError('链接重定向过多，请复制视频原链接。');
  }

  @override
  Future<Uri> redirect(Uri url) async {
    final response = await _get(url, follow: false);
    final to = response.headers.value('location');
    await response.listen(null).cancel();
    if (!response.isRedirect || to == null) {
      throw const BriefError('无法解析短链接，请复制完整视频网址。');
    }
    return url.resolve(to);
  }

  @override
  Future<Map<String, dynamic>> json(Uri url) async {
    final response = await _get(url);
    final data = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(_timeout)) {
      token.check();
      if (data.length + chunk.length > 8 * 1024 * 1024) {
        throw const BriefError('字幕或视频信息过大。');
      }
      data.add(chunk);
    }
    final obj = jsonDecode(utf8.decode(data.takeBytes()));
    if (obj is! Map<String, dynamic>) throw const FormatException('无法读取 B 站数据');
    return obj;
  }

  @override
  Future<void> audio(Uri url, File target, Progress progress) async {
    final response = await _get(url);
    final total = response.contentLength;
    const maxSize = 512 * 1024 * 1024;
    if (total > maxSize) {
      await response.listen(null).cancel();
      throw const BriefError('音轨超过 512 MB。请选择更短的分 P，或直接导入字幕。');
    }
    final sink = target.openWrite();
    var n = 0;
    try {
      await sink.addStream(
        response.timeout(_timeout).map((chunk) {
          token.check();
          n += chunk.length;
          if (n > maxSize) throw const BriefError('音轨超过 512 MB。');
          progress(
            '读取音轨 · ${(n / 1048576).toStringAsFixed(1)} MB',
            total > 0 ? n / total : null,
          );
          return chunk;
        }),
      );
      if (n == 0 || total > 0 && n != total) {
        throw const BriefError('音轨不完整，请重试。');
      }
    } finally {
      await sink.close();
    }
  }
}
