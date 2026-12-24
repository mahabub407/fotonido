// Keep My Photos: free photo backup from your phone to your own computer.
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'src/app_state.dart';
import 'src/background.dart';
import 'src/text.dart';
import 'src/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Background.init();
  final app = AppState();
  app.load(ui.PlatformDispatcher.instance.locale);
  ui.PlatformDispatcher.instance.onLocaleChanged = () => app.deviceLocaleChanged(ui.PlatformDispatcher.instance.locale);
  runApp(KeepMyPhotosApp(app: app));
}

class KeepMyPhotosApp extends StatelessWidget {
  const KeepMyPhotosApp({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final lang = T.languages.firstWhere((l) => l.code == app.t.lang, orElse: () => T.languages.first);
        return MaterialApp(
          title: 'Keep My Photos',
          debugShowCheckedModeBanner: false,
          theme: appTheme(),
          locale: lang.locale,
          supportedLocales: [for (final l in T.languages) l.locale],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Root(app: app),
        );
      },
    );
  }
}
