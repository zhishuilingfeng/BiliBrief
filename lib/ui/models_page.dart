import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../services/models.dart';
import 'styles.dart';

class ModelsPage extends StatelessWidget {
  const ModelsPage({
    super.key,
    required this.store,
    required this.chosen,
    required this.choose,
    required this.download,
    required this.remove,
    required this.install,
    required this.cpu,
    required this.toggle,
  });
  final ModelStore store;
  final Model? chosen;
  final ValueChanged<Model?> choose;
  final ValueChanged<Model> download, remove;
  final VoidCallback install;
  final bool cpu;
  final ValueChanged<bool> toggle;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return PageBody(
      narrow: true,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '本机模型',
            style: context.t.headlineSmall!.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '总结和转写在这台设备上运行。模型首次下载后可离线使用。用 B 站链接时仍需联网读取视频内容。',
            style: TextStyle(color: c.onSurfaceVariant, height: 1.7),
          ),
          const SizedBox(height: 20),
          for (final m in Model.values) ...[
            if (m == Model.speech) ...[
              ListTile(
                onTap: () => choose(null),
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  chosen == null ? IconsB.checkCircle : IconsB.circle,
                  color: c.primary,
                ),
                title: const Text('原句摘录'),
                subtitle: const Text('不使用生成模型，按原文提取重点'),
              ),
              const SizedBox(height: 16),
              const Subhead('没有字幕时'),
              const SizedBox(height: 12),
            ],
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: corners,
                border: Border.all(
                  color: m == chosen ? c.primary : c.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.nameTag,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        if (chosen == m)
                          Icon(IconsB.checkCircle, color: c.primary),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${m.label} · ${m.footprint} · ${store.installed(m)
                          ? "已安装"
                          : store.stored(m) > 0
                          ? "已下载 ${formatBytes(store.stored(m))}"
                          : "未下载"}',
                      style: TextStyle(color: c.onSurfaceVariant, height: 1.6),
                    ),
                    if (m == Model.quality) ...[
                      const SizedBox(height: 6),
                      Text(
                        '推荐电脑处理长视频。手机内存有限时，请选轻量或标准总结。',
                        style: TextStyle(
                          color: c.onSurfaceVariant,
                          height: 1.55,
                          fontSize: 13,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (chosen != m && m != Model.speech)
                          TextButton(
                            onPressed: () => choose(m),
                            child: const Text('设为默认'),
                          ),
                        if (!store.installed(m))
                          TextButton.icon(
                            onPressed: () => download(m),
                            icon: const Icon(IconsB.downloadSimple, size: 17),
                            label: Text(store.stored(m) > 0 ? '继续下载' : '下载'),
                          ),
                        if (store.stored(m) > 0)
                          TextButton(
                            onPressed: () => remove(m),
                            child: const Text('移除'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (!Platform.isAndroid)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('仅用 CPU 总结'),
              subtitle: const Text('显卡不兼容时可开启'),
              value: cpu,
              onChanged: toggle,
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: install,
            icon: const Icon(IconsB.folderOpen),
            label: const Text('导入模型'),
          ),
          const SizedBox(height: 12),
          Text(
            '从其他设备复制下列原始文件后，逐个导入。程序会核对每个文件的 SHA-256。',
            style: TextStyle(
              color: c.onSurfaceVariant,
              height: 1.6,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          SelectableText(
            catalog.values.expand((v) => v).map((f) => f.file).join('\n'),
            style: const TextStyle(fontSize: 13, height: 1.75),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: '拾帧 · BiliBrief',
              ),
              child: const Text('开源组件许可'),
            ),
          ),
        ],
      ),
    );
  }
}
