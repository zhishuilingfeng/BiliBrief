import 'package:material_ui/material_ui.dart';

import 'icons.dart';
export 'icons.dart';

const corners = BorderRadius.all(Radius.circular(14));
const tiny = BorderRadius.all(Radius.circular(9));

ThemeData briefTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final palette =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff006b58),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xff89deca) : const Color(0xff006450),
        onPrimary: dark ? const Color(0xff003a2f) : Colors.white,
        primaryContainer: dark
            ? const Color(0xff183d35)
            : const Color(0xffe2f4ed),
        onPrimaryContainer: dark
            ? const Color(0xffb5f1e1)
            : const Color(0xff064b3d),
        surface: dark ? const Color(0xff151b1b) : Colors.white,
        surfaceContainerLow: dark
            ? const Color(0xff1b2323)
            : const Color(0xfff6f8f8),
        onSurface: dark ? const Color(0xffedf4f2) : const Color(0xff172421),
        onSurfaceVariant: dark
            ? const Color(0xffb9c9c6)
            : const Color(0xff566660),
        outlineVariant: dark
            ? const Color(0xff33413e)
            : const Color(0xffe0e7e4),
      );
  return ThemeData(
    colorScheme: palette,
    useMaterial3: true,
    scaffoldBackgroundColor: palette.surface,
    fontFamilyFallback: const [
      'Microsoft YaHei UI',
      'Microsoft YaHei',
      'PingFang SC',
      'Noto Sans CJK SC',
    ],
    dividerTheme: DividerThemeData(
      color: palette.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(40, 48),
        shape: const RoundedRectangleBorder(borderRadius: tiny),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          fontFamilyFallback: [
            'Microsoft YaHei UI',
            'Microsoft YaHei',
            'PingFang SC',
            'Noto Sans CJK SC',
          ],
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size.square(46),
        shape: const RoundedRectangleBorder(borderRadius: tiny),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceContainerLow,
      hintStyle: TextStyle(color: palette.onSurfaceVariant, fontSize: 14),
      border: const OutlineInputBorder(
        borderRadius: tiny,
        borderSide: BorderSide.none,
      ),
    ),
    tooltipTheme: const TooltipThemeData(
      waitDuration: Duration(milliseconds: 400),
    ),
  );
}

extension Paints on BuildContext {
  ColorScheme get c => Theme.of(this).colorScheme;
  TextTheme get t => Theme.of(this).textTheme;
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(color: context.c.primary, borderRadius: tiny),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Icon(IconsB.video, color: context.c.onPrimary, size: 23),
        ),
      ),
      const SizedBox(width: 11),
      const Text(
        '拾帧',
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 21,
          letterSpacing: 1,
        ),
      ),
      const SizedBox(width: 8),
      Text(
        'BiliBrief',
        style: TextStyle(
          color: context.c.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class PageBody extends StatelessWidget {
  const PageBody(this.child, {super.key, this.narrow = false});
  final Widget child;
  final bool narrow;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final x = box.maxWidth < 520 ? 20.0 : 44.0;
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(x, box.maxWidth < 520 ? 22 : 40, x, 60),
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: narrow ? 690 : 800),
            child: child,
          ),
        ),
      );
    },
  );
}

class Subhead extends StatelessWidget {
  const Subhead(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: context.t.titleMedium!.copyWith(
      fontWeight: FontWeight.w700,
      fontSize: 17,
    ),
  );
}

Future<bool> ask(
  BuildContext context,
  String title,
  String message,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Text(message, style: const TextStyle(height: 1.65)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
