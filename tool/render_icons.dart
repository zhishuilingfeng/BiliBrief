// Run with flutter test --no-pub tool/render_icons.dart when updating branding.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:bilibrief/ui/icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

Future<img.Image> draw(int size, {bool square = false}) async {
  final s = size.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final box = ui.Rect.fromLTWH(0, 0, s, s);
  final shape = ui.RRect.fromRectAndRadius(
    box,
    ui.Radius.circular(square ? 0 : s * 0.225),
  );
  canvas.drawRRect(shape, ui.Paint()..color = const ui.Color(0xff006450));
  final glyph =
      ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center))
        ..pushStyle(
          ui.TextStyle(
            fontFamily: 'Phosphor',
            fontSize: s * 0.76,
            color: const ui.Color(0xffffffff),
          ),
        )
        ..addText(String.fromCharCode(IconsB.video.codePoint));
  final label = glyph.build()..layout(ui.ParagraphConstraints(width: s));
  canvas.drawParagraph(label, ui.Offset(0, (s - label.height) * 0.5));
  label.dispose();
  final picture = recorder.endRecording();
  final raster = await picture.toImage(size, size);
  final data = await raster.toByteData(
    format: ui.ImageByteFormat.rawStraightRgba,
  );
  raster.dispose();
  picture.dispose();
  final icon = img.Image.fromBytes(
    width: size,
    height: size,
    bytes: data!.buffer,
    numChannels: 4,
  );
  return square ? icon.convert(numChannels: 3) : icon;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('generate launch assets', () async {
    await (FontLoader(
      'Phosphor',
    )..addFont(rootBundle.load('assets/icons/Phosphor.ttf'))).load();
    const root = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
    final spec = jsonDecode(await File('$root/Contents.json').readAsString());
    for (final row in spec['images']) {
      final size =
          double.parse(row['size'].split('x').first) *
          int.parse(row['scale'][0]);
      final image = await draw(size.round(), square: true);
      await File('$root/${row["filename"]}').writeAsBytes(img.encodePng(image));
    }
    const folders = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    for (final item in folders.entries) {
      final image = await draw(item.value);
      await File('android/app/src/main/res/mipmap-${item.key}/ic_launcher.png')
          .writeAsBytes(img.encodePng(image));
    }
    final ico = img.IcoEncoder().encodeImages([
      for (final size in [16, 24, 32, 48, 64, 128, 256]) await draw(size),
    ]);
    await File('windows/runner/resources/app_icon.ico').writeAsBytes(ico);
  });
}
