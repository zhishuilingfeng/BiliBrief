import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/models.dart';
import 'styles.dart';

class Compose extends StatelessWidget {
  const Compose({
    super.key,
    required this.input,
    required this.run,
    required this.pick,
    required this.settings,
    required this.sample,
    required this.model,
    required this.installed,
    required this.notice,
  });
  final TextEditingController input;
  final VoidCallback run, pick, settings, sample;
  final Model? model;
  final bool installed;
  final ValueChanged<String> notice;
  @override
  Widget build(BuildContext context) => PageBody(
    narrow: true,
    LayoutBuilder(
      builder: (ctx, box) {
        final small = box.maxWidth < 480;
        final c = ctx.c;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: small ? 0 : 22),
            Align(
              alignment: Alignment.centerLeft,
              child: CustomPaint(
                size: const Size(95, 32),
                painter: _Wave(c.primary),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '新建视频笔记',
              style: ctx.t.headlineMedium!.copyWith(
                fontSize: small ? 26 : 33,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '从 B 站视频中提取结论、要点和时间轴。',
              style: TextStyle(
                fontSize: 15,
                height: 1.6,
                color: c.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 26),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: c.outlineVariant),
                borderRadius: corners,
                color: c.surface,
                boxShadow: [
                  BoxShadow(
                    color: c.primary.withValues(alpha: 0.055),
                    offset: const Offset(0, 6),
                    blurRadius: 25,
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: input,
                      keyboardType: TextInputType.url,
                      minLines: 2,
                      maxLines: 4,
                      maxLength: 4096,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => run(),
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
                        filled: false,
                        counterText: '',
                        hintText: '粘贴 B 站链接、分享文案或 BV 号',
                        hintMaxLines: 2,
                        semanticCounterText: '',
                        suffixIcon: ValueListenableBuilder(
                          valueListenable: input,
                          builder: (_, v, child) => v.text.isEmpty
                              ? const SizedBox.shrink()
                              : IconButton(
                                  tooltip: '清空输入',
                                  onPressed: input.clear,
                                  icon: const Icon(IconsB.x, size: 18),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            final data = await Clipboard.getData(
                              Clipboard.kTextPlain,
                            );
                            if (!ctx.mounted) return;
                            final value = data?.text?.trim() ?? '';
                            if (value.isEmpty) {
                              notice('剪贴板里没有文字');
                              return;
                            }
                            input.text = value;
                          },
                          icon: const Icon(IconsB.clipboardText, size: 19),
                          label: const Text('粘贴'),
                        ),
                        FilledButton.icon(
                          onPressed: run,
                          label: Text(model == null ? '提取原句' : '开始总结'),
                          icon: const Icon(IconsB.arrowRight, size: 18),
                          iconAlignment: IconAlignment.end,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: settings,
                style: TextButton.styleFrom(
                  foregroundColor: c.onSurfaceVariant,
                ),
                icon: const Icon(IconsB.cpu, size: 17),
                label: Text(
                  model == null
                      ? '原句摘录 · 无需模型'
                      : '${model!.nameTag} · ${installed ? "已就绪" : "首次需下载"}',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Divider(),
            const SizedBox(height: 16),
            _Action(
              icon: IconsB.folderOpen,
              title: '导入本地文件',
              sub: '音视频、字幕、文稿或已导出的 Markdown 笔记',
              onTap: pick,
            ),
            const SizedBox(height: 6),
            _Action(
              icon: IconsB.bookOpenText,
              title: '试读示例笔记',
              sub: '合上书，试着讲一遍 · 01:29',
              onTap: sample,
            ),
          ],
        );
      },
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final IconData icon;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: tiny,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: context.c.surfaceContainerLow,
              borderRadius: tiny,
            ),
            child: Icon(icon, color: context.c.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  sub,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: context.c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Icon(IconsB.caretRight, size: 17, color: context.c.onSurfaceVariant),
        ],
      ),
    ),
  );
}

class _Wave extends CustomPainter {
  _Wave(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 19; i++) {
      final h = 2 + sin(i * 0.68).abs() * 12 * (1 - (i - 8).abs() / 15);
      paint.color = color.withValues(alpha: i > 13 ? 0.44 : 1);
      canvas.drawLine(
        Offset(2 + i * 5, 16 - h),
        Offset(2 + i * 5, 16 + h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Wave old) => color != old.color;
}
