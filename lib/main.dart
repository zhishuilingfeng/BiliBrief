import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'services/decoder.dart';
import 'ui/workspace.dart';
import 'ui/styles.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final root = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'BiliBrief'),
    );
    await root.create(recursive: true);
    if (Platform.isIOS &&
        await native.invokeMethod<bool>('localOnly', {'path': root.path}) !=
            true) {
      throw const FileSystemException(
        'Unable to exclude application data from backup',
      );
    }
    runApp(BriefApp(home: Workspace(root: root)));
  } on Object {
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
