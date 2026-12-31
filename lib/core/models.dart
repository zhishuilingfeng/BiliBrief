import 'dart:convert';

/// Only canonical Bilibili IDs can appear in notes or leave the app as links.
class VideoRef {
  const VideoRef(this.id, {this.page = 1});
  static final _id = RegExp(r'^(?:BV[A-Za-z0-9]{10}|av[1-9]\d{0,17})$');

  final String id;
  final int page;

  bool get valid => _id.hasMatch(id) && page > 0 && page <= 10000;

  Uri link([int? ms]) {
    if (!valid) throw const BriefError('视频编号或分 P 无效。');
    if (page == 1 && ms == null) {
      return Uri.https('www.bilibili.com', '/video/$id/');
    }
    return Uri.https('www.bilibili.com', '/video/$id/', {
      if (page > 1) 'p': '$page',
      if (ms != null) 't': '${ms.clamp(0, 86400000) ~/ 1000}',
    });
  }

  Map<String, dynamic> toJson() => {'id': id, 'page': page};
  factory VideoRef.fromJson(Map<String, dynamic> data) {
    final ref = VideoRef(data['id'] as String, page: data['page'] as int);
    if (!ref.valid) throw const FormatException('视频编号无效');
    return ref;
  }
}

class Cue {
  const Cue(this.start, this.end, this.text);

  /// Milliseconds in the original video, never a model prediction.
  final int start;
  final int end;
  final String text;
  List<Object> toJson() => [start, end, text];
  factory Cue.fromJson(List<dynamic> data) {
    final cue = Cue(data[0] as int, data[1] as int, data[2] as String);
    if (cue.start < 0 || cue.end < cue.start || cue.end > 86400000) {
      throw const FormatException('片段时间无效');
    }
    return cue;
  }
}

class VideoInfo {
  const VideoInfo({
    required this.title,
    this.by = '',
    this.duration = 0,
    this.ref,
  });
  final String title;
  final String by;
  final int duration;
  final VideoRef? ref;
  Map<String, dynamic> toJson() => {
    'title': title,
    'by': by,
    'duration': duration,
    'ref': ref?.toJson(),
  };
  factory VideoInfo.fromJson(Map<String, dynamic> data) => VideoInfo(
    title: data['title'] as String,
    by: data['by'] as String,
    duration: data['duration'] as int,
    ref: data['ref'] == null ? null : VideoRef.fromJson(data['ref']),
  );
}

class Highlight {
  const Highlight(this.ms, this.text);
  final int ms;
  final String text;
  List<Object> toJson() => [ms, text];
  factory Highlight.fromJson(List<dynamic> data) =>
      Highlight(data[0] as int, data[1] as String);
}

class Summary {
  const Summary({
    required this.lead,
    required this.points,
    required this.timeline,
    required this.engine,
  });
  final String lead;
  final List<String> points;
  final List<Highlight> timeline;
  final String engine;
  Map<String, dynamic> toJson() => {
    'lead': lead,
    'points': points,
    'timeline': timeline.map((item) => item.toJson()).toList(),
    'engine': engine,
  };
  factory Summary.fromJson(Map<String, dynamic> data) => Summary(
    lead: data['lead'] as String,
    points: List<String>.from(data['points']),
    timeline: (data['timeline'] as List)
        .map((e) => Highlight.fromJson(e))
        .toList(),
    engine: data['engine'] as String,
  );
}

class Note {
  const Note({
    required this.id,
    required this.video,
    required this.summary,
    required this.source,
    required this.created,
    this.cues = const [],
    this.hasTimes = true,
  });
  final String id;
  final VideoInfo video;
  final Summary summary;
  final String source;
  final DateTime created;
  final List<Cue> cues;
  final bool hasTimes;

  static String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  String encode() => jsonEncode({
    'version': 1,
    'id': id,
    'video': video.toJson(),
    'summary': summary.toJson(),
    'source': source,
    'created': created.toIso8601String(),
    'cues': cues.map((c) => c.toJson()).toList(),
    'hasTimes': hasTimes,
  });

  factory Note.decode(String json) {
    final data = jsonDecode(json) as Map<String, dynamic>;
    if (data['version'] != 1 ||
        !RegExp(r'^\d{12,20}$').hasMatch(data['id'] as String)) {
      throw const FormatException('无法识别笔记版本');
    }
    return Note(
      id: data['id'],
      video: VideoInfo.fromJson(data['video']),
      summary: Summary.fromJson(data['summary']),
      source: data['source'],
      created: DateTime.parse(data['created']),
      hasTimes: data['hasTimes'],
      cues: (data['cues'] as List).map((e) => Cue.fromJson(e)).toList(),
    );
  }
}

String timestamp(int ms) {
  final total = ms.clamp(0, 86400000) ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return [
    if (total >= 3600) two(total ~/ 3600),
    two(total ~/ 60 % 60),
    two(total % 60),
  ].join(':');
}

String cleanLine(String text) => text
    .replaceAll(RegExp(r'[\x00-\x1f\x7f\u200b\ufeff]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class BriefError implements Exception {
  const BriefError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Cancelled implements Exception {
  const Cancelled();
}

class CancelToken {
  bool _cancelled = false;
  final _callbacks = <void Function()>{};
  bool get cancelled => _cancelled;
  void check() {
    if (cancelled) throw const Cancelled();
  }

  void onCancel(void Function() cb) {
    check();
    _callbacks.add(cb);
  }

  void remove(void Function() cb) => _callbacks.remove(cb);
  void cancel() {
    if (cancelled) return;
    _cancelled = true;
    for (final cb in _callbacks.toList()) {
      cb();
    }
    _callbacks.clear();
  }
}

typedef Progress = void Function(String status, double? fraction);
