import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/markdown.dart';
import '../core/models.dart';
import '../core/outline.dart';
import 'styles.dart';

class Reader extends StatelessWidget {
  const Reader(
    this.note, {
    super.key,
    required this.notice,
    required this.remove,
    required this.retry,
  });
  final Note note;
  final ValueChanged<String> notice;
  final VoidCallback? remove, retry;

  Future<void> _save() async {
    try {
      final name = shorten(
        note.video.title,
        55,
      ).replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      final result = await FilePicker.saveFile(
        fileName: '$name.md',
        dialogTitle: '导出 Markdown',
        bytes: utf8.encode(markdown(note)),
        mimeType: 'text/markdown',
        windowsOptions: const WindowsOptions(saveExtensions: ['md']),
      );
      if (result != null) notice('已导出 Markdown，可在另一台设备上导入');
    } on Object {
      notice('导出失败，请检查保存位置或用复制功能。');
    }
  }

  Future<void> _open(BuildContext context, int ms) async {
    final ref = note.video.ref;
    if (ref != null) {
      try {
        if (await launchUrl(
          ref.link(ms),
          mode: LaunchMode.externalApplication,
        )) {
          return;
        }
      } on Object {
        /* see below */
      }
      notice('未能打开 B 站，已复制视频链接');
      await Clipboard.setData(ClipboardData(text: ref.link(ms).toString()));
    } else if (note.cues.isNotEmpty) {
      _text(context, ms);
    }
  }

  void _text(BuildContext context, int ms) {
    final index = note.cues.indexWhere((c) => c.start >= ms);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _Transcript(note, maxIndex: index < 0 ? 0 : index),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = note.summary;
    return PageBody(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            note.video.title,
            style: context.t.headlineSmall!.copyWith(
              height: 1.4,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            [
              if (note.video.by.isNotEmpty) note.video.by,
              if (note.video.duration > 0) timestamp(note.video.duration),
              note.source,
              if (s.engine != note.source) s.engine,
            ].join('  ·  '),
            style: TextStyle(
              height: 1.55,
              color: c.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                icon: const Icon(IconsB.copy, size: 18),
                label: const Text('复制笔记'),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: markdown(note)));
                  notice('已复制笔记');
                },
              ),
              TextButton.icon(
                onPressed: _save,
                icon: const Icon(IconsB.export, size: 18),
                label: const Text('导出 Markdown'),
              ),
              if (note.cues.isNotEmpty)
                TextButton.icon(
                  onPressed: () => _text(context, 0),
                  icon: const Icon(IconsB.article, size: 18),
                  label: const Text('原文'),
                ),
              if (retry != null)
                IconButton(
                  onPressed: retry,
                  icon: const Icon(IconsB.arrowsClockwise, size: 20),
                  tooltip: '用当前模型重新总结',
                ),
              if (remove != null)
                IconButton(
                  onPressed: remove,
                  tooltip: '删除笔记',
                  icon: const Icon(IconsB.trash, size: 19),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: c.primaryContainer,
              borderRadius: corners,
            ),
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '一句话结论',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
                const SizedBox(height: 10),
                SelectableText(
                  s.lead,
                  style: TextStyle(
                    color: c.onPrimaryContainer,
                    fontSize: 18,
                    height: 1.65,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          const Subhead('核心要点'),
          const SizedBox(height: 10),
          for (final (i, point) in s.points.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      '${i + 1}'.padLeft(2, '0'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: c.primary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: SelectableText(
                      point,
                      style: const TextStyle(height: 1.75, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
          if (s.timeline.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 25),
            const Subhead('时间轴'),
            const SizedBox(height: 5),
            Text(
              note.video.ref != null
                  ? note.cues.isEmpty
                        ? '点击时间跳到 B 站对应片段'
                        : '点击时间回看视频，点击右侧图标核对原文'
                  : note.cues.isEmpty
                  ? '保留自原笔记的时间标记'
                  : '点击时间查看对应原文',
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
            ),
            const SizedBox(height: 12),
            for (final h in s.timeline)
              InkWell(
                borderRadius: tiny,
                onTap: note.video.ref != null || note.cues.isNotEmpty
                    ? () => _open(context, h.ms)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: c.primaryContainer,
                          borderRadius: tiny,
                        ),
                        child: Text(
                          timestamp(h.ms),
                          style: TextStyle(
                            color: c.primary,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          h.text,
                          style: const TextStyle(fontSize: 15, height: 1.7),
                        ),
                      ),
                      if (note.video.ref != null && note.cues.isNotEmpty)
                        IconButton(
                          tooltip: '核对 ${timestamp(h.ms)} 原文',
                          icon: const Icon(IconsB.article, size: 19),
                          color: c.onSurfaceVariant,
                          onPressed: () => _text(context, h.ms),
                        ),
                    ],
                  ),
                ),
              ),
          ],
          if (s.engine.startsWith('Qwen'))
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                '本机 AI 生成，重要信息请核对原文。',
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

class _Transcript extends StatefulWidget {
  const _Transcript(this.note, {required this.maxIndex});
  final Note note;
  final int maxIndex;
  @override
  State<_Transcript> createState() => _TranscriptState();
}

class _TranscriptState extends State<_Transcript> {
  String query = '';
  late bool fromHere = widget.maxIndex > 0;
  @override
  Widget build(BuildContext context) {
    final items = widget.note.cues
        .skip(fromHere ? widget.maxIndex : 0)
        .where((c) => c.text.toLowerCase().contains(query.toLowerCase()))
        .toList();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 18,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .76,
        child: Column(
          children: [
            Row(
              children: [
                const Expanded(child: Subhead('原文')),
                if (fromHere)
                  TextButton(
                    onPressed: () => setState(() => fromHere = false),
                    child: const Text('从头查看'),
                  ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '关闭',
                  icon: const Icon(IconsB.x),
                ),
              ],
            ),
            TextField(
              onChanged: (s) => setState(() {
                query = s;
                fromHere = false;
              }),
              decoration: const InputDecoration(
                hintText: '搜索原文',
                prefixIcon: Icon(IconsB.magnifyingGlass),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('没有找到匹配的内容'))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (ctx, i) {
                        final cue = items[i];
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: SelectableText(
                            '${widget.note.hasTimes ? "${timestamp(cue.start)}    " : ""}${cue.text}',
                            style: const TextStyle(fontSize: 16, height: 1.7),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
