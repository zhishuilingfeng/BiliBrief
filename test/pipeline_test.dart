import 'dart:io';

import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/core/outline.dart';
import 'package:bilibrief/services/bilibili.dart';
import 'package:bilibrief/services/models.dart';
import 'package:bilibrief/services/summarizer.dart';
import 'package:bilibrief/services/transport.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeVideo implements VideoTransport {
  final visited = <Uri>[];
  final downloads = <Uri>[];
  bool withSubtitles = true, preview = false;
  @override
  Future<Uri> redirect(Uri url) async =>
      Uri.parse('https://www.bilibili.com/video/BV1zx411g7gq/?p=2');

  @override
  Future<Map<String, dynamic>> json(Uri url) async {
    visited.add(url);
    switch (url.path) {
      case '/x/web-interface/view':
        return {
          'code': 0,
          'data': {
            'bvid': 'BV1zx411g7gq',
            'cid': 10,
            'title': '课程',
            'owner': {'name': '讲者'},
            'pages': [
              {'cid': 10, 'page': 1, 'part': '上', 'duration': 90},
              {'cid': 20, 'page': 2, 'part': '下', 'duration': 105},
            ],
            'subtitle': {
              'list': [
                {'lan': 'zh', 'subtitle_url': '//i.hdslb.com/first-page'},
              ],
            },
          },
        };
      case '/x/player/v2':
        return {
          'code': 0,
          'data': {
            'subtitle': {
              'subtitles': [
                if (withSubtitles) ...[
                  {'lan': 'zh', 'subtitle_url': 'https://invalid.example/path'},
                  {'lan': 'en', 'subtitle_url': '//i.hdslb.com/english'},
                  {'lan': 'ai-zh', 'subtitle_url': '//i.hdslb.com/auto'},
                  {
                    'lan': 'zh-Hans',
                    'lan_doc': '简体中文',
                    'subtitle_url': '//i.hdslb.com/manual',
                  },
                ],
              ],
            },
          },
        };
      case '/manual':
        return {
          'body': [
            {'from': 3.5, 'to': 6, 'content': '  第二节字幕  '},
          ],
        };
      case '/x/player/playurl':
        return {
          'code': 0,
          'data': {
            'is_preview': preview,
            'dash': {
              'audio': [
                {
                  'codecs': 'mp4a.40.2',
                  'bandwidth': 120000,
                  'baseUrl': 'https://cdn.bilivideo.cn/large',
                },
                {
                  'codecs': 'opus',
                  'bandwidth': 64000,
                  'baseUrl': 'https://cdn.bilivideo.cn/opus',
                },
                {
                  'codecs': 'mp4a.40.2',
                  'bandwidth': 80000,
                  'base_url': 'http://cdn.bilivideo.com/small',
                  'backup_url': [
                    'https://cdn.bilivideo.com.evil.invalid/fake',
                    '//alternate.bilivideo.com/backup',
                  ],
                },
              ],
            },
          },
        };
      default:
        throw StateError('Unexpected request to $url');
    }
  }

  @override
  Future<void> audio(Uri url, File target, Progress progress) async {
    downloads.add(url);
    if (url.path == '/small') throw const HttpException('expired');
    await target.writeAsString('ok');
  }
}

void main() {
  late Directory temp;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('brief-pipeline-');
  });
  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test(
    'selected page uses its own CID and human Chinese subtitles first',
    () async {
      final net = FakeVideo();
      final api = BiliClient(net);
      final v = await api.inspect('https://b23.tv/sample');
      expect(v.info.title, '课程 · P2 下');
      expect(v.info.duration, 105000);
      expect(v.cid, 20);
      expect(v.tracks, isEmpty);
      final track = await api.captions(v);
      expect(net.visited[1].queryParameters['cid'], '20');
      expect(net.visited.map((url) => url.path), [
        '/x/web-interface/view',
        '/x/player/v2',
        '/manual',
      ]);
      expect(track!.language, '简体中文');
      expect(track.cues.single.start, 3500);
      expect(track.cues.single.text, '第二节字幕');
      expect(net.downloads, isEmpty);
      await expectLater(
        api.inspect('BV1zx411g7gq?p=3'),
        throwsA(isA<BriefError>()),
      );
    },
  );

  test(
    'audio fallback selects small AAC, filters other hosts and retries',
    () async {
      final net = FakeVideo()..withSubtitles = false;
      final api = BiliClient(net);
      final v = await api.inspect('BV1zx411g7gq?p=2');
      expect(await api.captions(v), isNull);
      final urls = await api.audioTracks(v);
      expect(urls.map((u) => u.path), ['/small', '/backup', '/large']);
      expect(urls.every(isPlatformHost), isTrue);
      final target = File('${temp.path}/some.m4a');
      await api.download(urls, target, (_, _) {});
      expect(net.downloads.length, 2);
      expect(await target.readAsString(), 'ok');
      net.preview = true;
      await expectLater(api.audioTracks(v), throwsA(isA<BriefError>()));
    },
  );

  test(
    'balanced groups preserve middle and final material without duplicating it',
    () {
      final long = List.generate(16, (i) => Section(i * 1000, '$i'));
      final result = outlineBlocks(long, 5);
      expect(result.length, 5);
      expect(result.map((s) => s.split(' ').length), [3, 3, 3, 3, 4]);
      expect(result.join(' '), long.map((s) => s.text).join(' '));
      expect(outlineBlocks(long.take(2).toList(), 5), ['0', '1']);
      expect(outlineBlocks([], 5), isEmpty);
    },
  );

  test(
    'complete partial model is rechecked and installed without network',
    () async {
      const bytes = [1, 4, 9, 16, 25];
      final item = ModelFile(
        'test.bin',
        bytes.length,
        sha256.convert(bytes).toString(),
        ['https://example.invalid/test'],
      );
      final store = ModelStore(temp);
      await store.partial(item).writeAsBytes(bytes);
      await store.fetch(
        item,
        CancelToken(),
        (_) => fail('network used'),
        () {},
      );
      expect(await store.local(item).readAsBytes(), bytes);
      expect(await store.partial(item).exists(), isFalse);
      await store.partial(item).writeAsBytes(bytes.reversed.toList());
      await expectLater(
        store.fetch(item, CancelToken(), (_) {}, () {}),
        throwsA(isA<BriefError>()),
      );
      expect(await store.local(item).readAsBytes(), bytes);
      expect(await store.partial(item).exists(), isFalse);
    },
  );

  test(
    'cancelled or unrecognized model cannot replace an installed file',
    () async {
      final store = ModelStore(temp);
      final token = CancelToken();
      var calls = 0;
      token.onCancel(() => calls++);
      token.cancel();
      token.cancel();
      expect(calls, 1);
      await expectLater(
        store.ensure(Model.speech, token, (_, _) {}),
        throwsA(isA<Cancelled>()),
      );
      final file = await File('${temp.path}/invalid').writeAsString('bad data');
      await expectLater(
        store.installFile(file, CancelToken(), (_, _) {}),
        throwsA(isA<BriefError>()),
      );
      expect(store.installed(Model.speech), isFalse);
      expect(await file.readAsString(), 'bad data');
    },
  );
}
