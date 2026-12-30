import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'services/decoder.dart';
import 'services/command.dart';
import 'ui/workspace.dart';
import 'ui/styles.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const [
      'Phosphor Icons',
    ], await rootBundle.loadString('assets/icons/LICENSE'));
  });
  try {
    final portable = Directory(
      p.join(File(Platform.resolvedExecutable).parent.path, 'BiliBrief-data'),
    );
    final root = Platform.isWindows && await portable.exists()
        ? portable
        : Directory(
            p.join((await getApplicationSupportDirectory()).path, 'BiliBrief'),
          );
    await root.create(recursive: true);
    if (Platform.isWindows && args.isNotEmpty && args.first == '--summarize') {
      final code = await runCommand(root, args.skip(1).toList());
      exit(code);
    }
    if (Platform.isIOS &&
        await native.invokeMethod<bool>('localOnly', {'path': root.path}) !=
            true) {
      throw const FileSystemException(
        'Unable to exclude application data from backup',
      );
    }
    runApp(BriefApp(home: Workspace(root: root)));
  } on Object {
    if (Platform.isWindows && args.firstOrNull == '--summarize') exit(1);
    runApp(
      const BriefApp(
        home: Scaffold(body: Center(child: Text('无法打开本地存储，请检查可用空间后重新启动。'))),
      ),
    );
  }
}

class BriefApp extends StatelessWidget {
  const BriefApp({super.key, required this.home});
  final Widget home;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '拾帧 · BiliBrief',
    debugShowCheckedModeBanner: false,
    locale: const Locale('zh', 'CN'),
    supportedLocales: const [Locale('zh', 'CN')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: briefTheme(Brightness.light),
    darkTheme: briefTheme(Brightness.dark),
    home: home,
  );
}
