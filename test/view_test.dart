import 'dart:io';
import 'dart:ui' as ui;

import 'package:bilibrief/core/example.dart';
import 'package:bilibrief/core/models.dart';
import 'package:bilibrief/main.dart';
import 'package:bilibrief/ui/reader.dart';
import 'package:bilibrief/ui/workspace.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

const shot = String.fromEnvironment('BRIEF_SHOTS');
const font = String.fromEnvironment('BRIEF_FONT');
const target = ValueKey('frame');

Future<void> _capture(WidgetTester tester, String name) async {
  if (shot.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(target),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory(shot).create(recursive: true);
    await File('$shot/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    if (font.isNotEmpty) {
      final data = await File(font).readAsBytes();
      for (final family in ['Roboto', 'Microsoft YaHei UI', 'Ahem']) {
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(data)))).load();
      }
      await (FontLoader(
        'Phosphor',
      )..addFont(rootBundle.load('assets/icons/Phosphor.ttf'))).load();
    }
  });
  testWidgets('Check a linked video moment locally without opening Bilibili', (
    tester,
  ) async {
    final view = tester.view;
    view.devicePixelRatio = 1;
    view.physicalSize = const Size(320, 720);
    addTearDown(view.resetDevicePixelRatio);
    addTearDown(view.resetPhysicalSize);
    final sample = sampleNote();
    final note = Note(
      id: 'linked',
      video: const VideoInfo(
        title: '测试视频',
        ref: VideoRef('BV1zx411g7gq', page: 2),
      ),
      summary: sample.summary,
      source: '字幕',
      created: sample.created,
      cues: sample.cues,
    );
    await tester.pumpWidget(
      BriefApp(
        home: Scaffold(
          body: Reader(note, notice: (_) {}, remove: null, retry: null),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final verify = find.byTooltip('核对 00:31 原文');
    await tester.ensureVisible(verify);
    await tester.tap(verify);
    await tester.pumpAndSettle();
    expect(find.text('从头查看'), findsOneWidget);
    expect(find.textContaining('00:31    第二步是核对'), findsOneWidget);
    expect(find.textContaining('00:00    同一页笔记'), findsNothing);
    await tester.tap(find.text('从头查看'));
    await tester.pumpAndSettle();
    expect(find.textContaining('00:00    同一页笔记'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 390.0, 768.0, 1024.0, 1440.0]) {
    testWidgets('Compose, reader, original text and model settings at $width', (
      tester,
    ) async {
      final view = tester.view;
      view.devicePixelRatio = 1;
      view.physicalSize = Size(width, width < 500 ? 852 : 960);
      addTearDown(view.resetDevicePixelRatio);
      addTearDown(view.resetPhysicalSize);
      final dir = Directory.systemTemp.createTempSync('brief-ui-');
      addTearDown(() => dir.deleteSync(recursive: true));
      await tester.pumpWidget(
        RepaintBoundary(
          key: target,
          child: BriefApp(home: Workspace(root: dir)),
        ),
      );
      for (var n = 0; n < 30 && find.text('新建视频笔记').evaluate().isEmpty; n++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(find.text('新建视频笔记'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await _capture(tester, 'home-${width.toInt()}');
      await tester.ensureVisible(find.text('试读示例笔记'));
      await tester.tap(find.text('试读示例笔记'));
      await tester.pumpAndSettle();
      expect(find.text('一句话结论'), findsOneWidget);
      expect(find.text('导出 Markdown'), findsOneWidget);
      await _capture(tester, 'reader-${width.toInt()}');
      await tester.ensureVisible(find.text('00:31'));
      await tester.tap(find.text('00:31'));
      await tester.pumpAndSettle();
      expect(find.text('从头查看'), findsOneWidget);
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回新建笔记'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('首次需下载'));
      await tester.pumpAndSettle();
      expect(find.text('SenseVoice Small'), findsOneWidget);
      await _capture(tester, 'models-${width.toInt()}');
      expect(tester.takeException(), isNull);
    });
  }
}
