import 'models.dart';

final _url = RegExp(
  r'''https?://[^\s<>“”"'，。、！？；（）【】]+''',
  caseSensitive: false,
);
final _bare = RegExp(
  r'^(bv[A-Za-z0-9]{10}|av[1-9]\d{0,17})(?:[?&]p=(\d+))?$',
  caseSensitive: false,
);
const _sites = {
  'bilibili.com',
  'www.bilibili.com',
  'm.bilibili.com',
  'b23.tv',
  'bili2233.cn',
};

bool isBiliLink(Uri uri) =>
    (uri.scheme == 'https' || uri.scheme == 'http') &&
    !uri.hasPort &&
    uri.userInfo.isEmpty &&
    _sites.contains(uri.host);

String _canonical(String raw) =>
    (raw.toLowerCase().startsWith('bv') ? 'BV' : 'av') + raw.substring(2);

VideoRef _ref(String id, String? p) {
  final parsed = VideoRef(
    _canonical(id),
    page: p == null ? 1 : int.tryParse(p) ?? 0,
  );
  if (!parsed.valid) throw const BriefError('视频编号或分 P 无效。');
  return parsed;
}

VideoRef? refFromUrl(Uri uri) {
  if (!isBiliLink(uri)) return null;
  final path = uri.pathSegments.where((v) => v.isNotEmpty).toList();
  if (uri.host == 'b23.tv' || uri.host == 'bili2233.cn') {
    if (path.length == 1 && _bare.hasMatch(path[0])) {
      return _ref(path[0], uri.queryParameters['p']);
    }
    return null;
  }
  if (path.length < 2 || path.first != 'video' || !_bare.hasMatch(path[1])) {
    return null;
  }
  return _ref(path[1], uri.queryParameters['p']);
}

typedef Redirect = Future<Uri> Function(Uri uri);
Future<VideoRef> resolveVideo(String raw, Redirect follow) async {
  final text = raw.trim();
  if (text.isEmpty || text.length > 4096) {
    throw const BriefError('请粘贴 B 站视频链接、分享内容或 BV 号。');
  }
  final bare = _bare.firstMatch(text);
  if (bare != null) return _ref(bare[1]!, bare[2]);
  final source =
      text.startsWith(RegExp(r'^(?:(?:www|m)\.)?bilibili\.com/|^b23\.tv/'))
      ? 'https://$text'
      : text;
  for (final match in _url.allMatches(source)) {
    final input = match[0]!.replaceFirst(RegExp(r'[)\].,;]+$'), '');
    var uri = Uri.tryParse(input);
    if (uri == null || !isBiliLink(uri)) continue;
    for (var i = 0; i <= 4; i++) {
      if (uri == null || !isBiliLink(uri)) {
        throw const BriefError('短链接指向站外，已停止访问。');
      }
      final ref = refFromUrl(uri);
      if (ref != null) return ref;
      if (i == 4 || (uri.host != 'b23.tv' && uri.host != 'bili2233.cn')) break;
      if (!RegExp(r'^/[A-Za-z0-9_-]{2,64}/?$').hasMatch(uri.path)) break;
      uri = await follow(Uri.https(uri.host, uri.path));
    }
  }
  throw const BriefError('请使用 B 站普通视频链接、b23.tv 短链或 BV 号。暂不支持直播和番剧。');
}
