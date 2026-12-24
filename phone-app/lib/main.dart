// Keep My Photos: free photo backup from your phone to your own computer.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'src/app_state.dart';
import 'src/background.dart';
import 'src/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Background.init();
  final app = AppState();
  final lang = ui.PlatformDispatcher.instance.locale.languageCode;
  app.load(lang);
  runApp(KeepMyPhotosApp(app: app));
}

class KeepMyPhotosApp extends StatelessWidget {
  const KeepMyPhotosApp({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Keep My Photos',
      debugShowCheckedModeBanner: false,
      theme: appTheme(),
      home: Root(app: app),
    );
  }
}
