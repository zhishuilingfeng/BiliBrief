import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/example.dart';
import '../core/models.dart';
import '../core/transcript.dart';
import '../services/decoder.dart';
import '../services/library.dart';
import '../services/models.dart';
import '../services/task.dart';
import 'compose.dart';
import 'models_page.dart';
import 'reader.dart';
import 'styles.dart';

class Workspace extends StatefulWidget {
  const Workspace({super.key, required this.root});
  final Directory root;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  final input = TextEditingController();
  final drawerKey = GlobalKey<ScaffoldState>();
  late final shelf = Shelf(Directory(p.join(widget.root.path, 'notes')));
  late final store = ModelStore(Directory(p.join(widget.root.path, 'models')));
  late final settings = File(p.join(widget.root.path, 'settings.json'));
  late final scratch = Directory(p.join(widget.root.path, 'temp'));
  List<Note> notes = [];
  Note? active;
  bool showModels = false, cpu = false, ready = false;
  Model? model;
  CancelToken? task;
  String status = '', search = '';
  double? progress;
  final changes = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      model = store.defaultWriter(desktop: Platform.isWindows);
      if (await settings.exists()) {
        try {
          final json = jsonDecode(await settings.readAsString());
          model = switch (json['model']) {
            'small' => Model.small,
            'standard' => Model.standard,
            'quality' => Model.quality,
            'extract' => null,
            _ => model,
          };
          cpu = json['cpu'] == true;
        } on Object {
          /* Ignore damaged preferences, retain the library. */
        }
      }
      if (Platform.isAndroid) {
        native.setMethodCallHandler((call) async {
          if (mounted && call.method == 'shared') _shared(call.arguments);
        });
        final value = await native.invokeMethod<String>('shared');
        if (mounted && value != null) _shared(value);
      }
      notes = await shelf.read();
      if (shelf.unreadable > 0) {
        notice('有 ${shelf.unreadable} 篇笔记暂时无法读取，原文件已保留');
      }
      if (await scratch.exists()) {
        await for (final folder in scratch.list(followLinks: false)) {
          if (folder is Directory &&
              p.basename(folder.path).startsWith('audio-') &&
              DateTime.now()
                      .difference((await folder.stat()).modified)
                      .inHours >=
                  12) {
            await folder.delete(recursive: true);
          }
        }
      }
    } on Object {
      notice('读取本机数据时出现问题。请检查存储空间。');
    }
    if (mounted) setState(() => ready = true);
  }

  void _shared(String value) {
    input.text = value;
    if (task == null) open();
  }

  void _prefs() {
    try {
      settings.writeAsStringSync(
        jsonEncode({'model': model?.name ?? 'extract', 'cpu': cpu}),
        flush: true,
      );
    } on Object {
      notice('偏好设置未能保存');
    }
  }

  @override
  void dispose() {
    task?.cancel();
    if (Platform.isAndroid) native.setMethodCallHandler(null);
    input.dispose();
    super.dispose();
  }

  void notice(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(s), behavior: SnackBarBehavior.floating),
      );
  }

  void open({Note? note, bool models = false}) {
    drawerKey.currentState?.closeDrawer();
    if (task != null) return;
    setState(() {
      active = note;
      showModels = models;
    });
  }

  void _tick(String s, double? f) {
    if (!mounted || task == null || task!.cancelled) return;
    if (f != null && f < 1 && changes.elapsedMilliseconds < 100) return;
    changes.reset();
    setState(() {
      status = s;
      progress = f?.clamp(0.0, 1.0);
    });
  }

  Future<bool> _consent(Model m) async {
    if (!mounted) return false;
    final asr = m == Model.speech;
    return ask(
      context,
      asr ? '需要本机转写' : '准备本机总结',
      '需要下载 ${m.nameTag}（${m.footprint}）。${asr ? "没有可用字幕时，将用此模型识别音频。" : "模型只在当前设备上生成笔记。"}\n\n下载来源为 ${asr ? "HF Mirror 或 Hugging Face" : "ModelScope 或 Hugging Face"}。建议使用 Wi-Fi，字幕和音频不会发送给模型站点。',
      '下载并继续',
    );
  }

  Future<void> _run(Future<Note?> Function(BriefTask job) action) async {
    if (task != null || !ready) return;
    final cancel = CancelToken();
    setState(() {
      task = cancel;
      status = '准备中';
      progress = null;
    });
    final job = BriefTask(
      store,
      scratch,
      cancel,
      _tick,
      _consent,
      selected: model,
      cpuOnly: cpu,
    );
    try {
      final result = await action(job);
      cancel.check();
      if (result != null) {
        await shelf.save(result);
        if (!mounted) return;
        notes.insert(0, result);
        input.clear();
        active = result;
        showModels = false;
      }
    } on Object catch (e) {
      if (!cancel.cancelled && e is! Cancelled && mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('暂时无法完成'),
            content: Text(
              friendlyError(e),
              style: const TextStyle(height: 1.65),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('返回'),
              ),
            ],
          ),
        );
      }
    } finally {
      if (mounted) setState(() => task = null);
    }
  }

  Future<void> _pick({bool install = false}) async {
    try {
      final f = await FilePicker.pickFile(
        dialogTitle: install ? '导入模型' : '导入媒体、字幕或笔记',
      );
      if (f == null || !mounted) return;
      final suffix = f.extension?.toLowerCase();
      final path = f.path;
      final temp = path == null
          ? await Directory.systemTemp.createTemp('brief-import-')
          : null;
      try {
        final file = File(path ?? p.join(temp!.path, 'input'));
        if (path == null) {
          await f.readAsByteStream().cast<List<int>>().pipe(file.openWrite());
        }
        if (!mounted) return;
        if (install) {
          await _run((job) async {
            final item = await store.installFile(file, job.token, _tick);
            notice('已导入 ${item.file}');
            return null;
          });
        } else {
          var url = '';
          if (['txt', 'srt', 'vtt', 'json'].contains(suffix) &&
              input.text.trim().isNotEmpty &&
              await ask(
                context,
                '关联输入框中的视频？',
                '选择关联会向 B 站查询视频信息，让字幕时间点可以跳回原视频。取消则仅导入本地文稿。',
                '关联视频',
              )) {
            url = input.text;
          }
          await _run((job) => job.fromFile(file, f.name, link: url));
        }
      } finally {
        if (temp != null && await temp.exists()) {
          await temp.delete(recursive: true);
        }
      }
    } on Object {
      notice('无法打开文件，请确认文件可在本机读取。');
    }
  }

  Future<void> _delete(Note note) async {
    if (!await ask(context, '删除这篇笔记？', '笔记和保存的文稿会从本机移除。已导出的文件不受影响。', '删除')) {
      return;
    }
    try {
      await shelf.delete(note);
      if (mounted) {
        setState(() {
          active = null;
          notes.remove(note);
        });
      }
    } on Object {
      notice('无法删除该笔记');
    }
  }

  Future<void> _remove(Model m) async {
    if (!await ask(
      context,
      '移除 ${m.nameTag}？',
      '将释放 ${formatBytes(store.stored(m))}。下次使用需重新下载，不影响已生成的笔记。',
      '移除',
    )) {
      return;
    }
    await _run((job) async {
      await store.remove(m);
      return null;
    });
  }

  Widget _side(BuildContext context) {
    final items = notes
        .where(
          (n) => '${n.video.title} ${n.video.by} ${n.summary.lead}'
              .toLowerCase()
              .contains(search.toLowerCase()),
        )
        .toList();
    return Material(
      color: context.c.surfaceContainerLow,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(padding: EdgeInsets.only(left: 6), child: Brand()),
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: task == null ? () => open() : null,
                icon: const Icon(IconsB.plus, size: 19),
                label: const Text('新建笔记'),
              ),
              const SizedBox(height: 26),
              Text(
                '本地笔记  ${notes.length}',
                style: TextStyle(
                  fontSize: 13,
                  color: context.c.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (notes.isNotEmpty)
                TextFormField(
                  initialValue: search,
                  onChanged: (s) => setState(() => search = s),
                  decoration: InputDecoration(
                    hintText: '搜索笔记',
                    fillColor: context.c.surface,
                    prefixIcon: const Icon(IconsB.magnifyingGlass, size: 18),
                  ),
                ),
              const SizedBox(height: 10),
              Expanded(
                child: items.isEmpty
                    ? Text(
                        notes.isEmpty ? '生成的笔记会保存在这里。' : '没有匹配的笔记',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.c.onSurfaceVariant,
                        ),
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (ctx, i) {
                          final n = items[i];
                          return Material(
                            color: active == n
                                ? context.c.primaryContainer
                                : Colors.transparent,
                            borderRadius: tiny,
                            child: ListTile(
                              shape: const RoundedRectangleBorder(
                                borderRadius: tiny,
                              ),
                              onTap: () => open(note: n),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              title: Text(
                                n.video.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${n.created.month} 月 ${n.created.day} 日  ·  ${n.source}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const Divider(),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(IconsB.slidersHorizontal),
                title: const Text('本机模型'),
                onTap: task == null ? () => open(models: true) : null,
                selected: showModels,
                shape: const RoundedRectangleBorder(borderRadius: tiny),
                selectedTileColor: context.c.primaryContainer,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _view() {
    if (!ready || task != null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(26),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(IconsB.waveform, size: 54, color: context.c.primary),
                const SizedBox(height: 22),
                Text(
                  ready ? status : '打开笔记库',
                  style: context.t.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                LinearProgressIndicator(
                  value: progress,
                  borderRadius: tiny,
                  minHeight: 6,
                ),
                const SizedBox(height: 14),
                Text(
                  progress != null
                      ? '${(progress! * 100).round()}%'
                      : '处理时请让应用保持在前台',
                  style: TextStyle(color: context.c.onSurfaceVariant),
                ),
                if (task != null)
                  TextButton(
                    onPressed: task!.cancelled
                        ? null
                        : () {
                            task!.cancel();
                            setState(() {
                              status = '正在取消';
                              progress = null;
                            });
                          },
                    child: const Text('取消'),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    if (showModels) {
      return ModelsPage(
        store: store,
        chosen: model,
        choose: (m) {
          setState(() => model = m);
          _prefs();
        },
        download: (m) => _run((job) async {
          await job.prepare(m);
          notice('${m.nameTag} 已就绪');
          return null;
        }),
        remove: _remove,
        install: () => _pick(install: true),
        cpu: cpu,
        toggle: (v) {
          setState(() => cpu = v);
          _prefs();
        },
      );
    }
    final n = active;
    if (n != null) {
      return Reader(
        n,
        key: ValueKey(n.id),
        notice: notice,
        remove: n.id == 'example' ? null : () => _delete(n),
        retry: n.cues.isEmpty
            ? null
            : () => _run(
                (job) => job.finish(
                  n.video,
                  Transcript(n.cues, hasTimes: n.hasTimes),
                  n.source,
                ),
              ),
      );
    }
    return Compose(
      input: input,
      run: () => _run((job) => job.fromVideo(input.text)),
      pick: () => _pick(),
      settings: () => open(models: true),
      sample: () => open(note: sampleNote()),
      model: model,
      installed: model == null || store.installed(model!),
      notice: notice,
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final back = active != null || showModels;
    return PopScope(
      canPop: !back && task == null,
      onPopInvokedWithResult: (done, _) {
        if (!done && task == null) open();
      },
      child: Scaffold(
        key: drawerKey,
        drawerEnableOpenDragGesture: task == null,
        drawer: wide ? null : Drawer(child: _side(context)),
        body: Row(
          children: [
            if (wide) ...[
              SizedBox(width: 270, child: _side(context)),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              child: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 26 : 10,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          if (!wide)
                            IconButton(
                              onPressed: task == null
                                  ? () => drawerKey.currentState?.openDrawer()
                                  : null,
                              icon: const Icon(IconsB.list),
                              tooltip: '笔记库',
                            ),
                          if (back)
                            IconButton(
                              onPressed: task == null ? () => open() : null,
                              icon: const Icon(IconsB.arrowLeft),
                              tooltip: '返回新建笔记',
                            ),
                          if (!wide && !back)
                            const Expanded(
                              child: FittedBox(
                                alignment: Alignment.centerLeft,
                                fit: BoxFit.scaleDown,
                                child: Brand(),
                              ),
                            )
                          else
                            Expanded(
                              child: Text(
                                showModels
                                    ? '模型设置'
                                    : active == null
                                    ? '工作台'
                                    : '阅读笔记',
                                style: TextStyle(
                                  color: context.c.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (wide) ...[
                            Icon(
                              IconsB.lockKey,
                              size: 16,
                              color: context.c.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '仅在本机处理',
                              style: TextStyle(
                                color: context.c.onSurfaceVariant,
                                fontSize: 13,
                              ),
                            ),
                          ] else
                            IconButton(
                              onPressed: task == null
                                  ? () => open(models: true)
                                  : null,
                              icon: const Icon(IconsB.slidersHorizontal),
                              tooltip: '本机模型',
                            ),
                        ],
                      ),
                    ),
                    const Divider(),
                    Expanded(child: _view()),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
