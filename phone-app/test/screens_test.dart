// Draws each screen at a small phone's size, in English and Bangla, and saves pictures in
// test/screens/. Run with --update-goldens to refresh them after changing a screen.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keepmyphotos/src/api.dart';
import 'package:keepmyphotos/src/app_state.dart';
import 'package:keepmyphotos/src/backup_service.dart';
import 'package:keepmyphotos/src/engine.dart';
import 'package:keepmyphotos/src/text.dart';
import 'package:keepmyphotos/src/ui.dart';
import 'package:material_ui/material_ui.dart';

class FakeApp extends AppState {
  int backups = 0;
  @override
  Future<void> backupNow() async => backups++;
}

Future<void> loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    final bytes = File('test/fonts/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

FakeApp makeApp({String lang = 'en', bool paired = true}) {
  final app = FakeApp()
    ..loaded = true
    ..settings = PhoneSettings(lang: lang);
  if (paired) {
    app.settings.computer = ComputerInfo(host: '192.168.1.20', port: 8766, fingerprint: 'a' * 64, name: 'Rina-PC');
    app.settings.lastRun = DateTime.now().subtract(const Duration(hours: 3)).millisecondsSinceEpoch;
  }
  return app;
}

Future<void> shot(WidgetTester tester, Widget w, String name) async {
  tester.view.physicalSize = const Size(720, 1480); // 360 x 740 at 2x, like a cheap Android phone
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: appTheme(), home: w));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400)); // let button colours finish changing
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('screens/$name.png'));
}

Future<(bool, bool)> allowed() async => (true, false);
Future<(bool, bool)> denied() async => (false, false);

void main() {
  setUpAll(() async {
    await loadFont('Roboto', ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
    await loadFont('MaterialIcons', ['MaterialIcons-Regular.otf']);
    await loadFont('Noto Sans Bengali', ['NotoSansBengali-Regular.ttf', 'NotoSansBengali-Bold.ttf']);
  });

  for (final lang in ['en', 'bn']) {
    testWidgets('welcome $lang', (t) async {
      await shot(t, Root(app: makeApp(lang: lang, paired: false)), '1-welcome-$lang');
    });

    testWidgets('connect $lang', (t) async {
      final code = PairCode.parse('http://192.168.1.20:8765/#k=x&fp=${'a' * 64}&s=8766&n=Rina-PC')!;
      await shot(t, NameScreen(app: makeApp(lang: lang, paired: false), code: code), '2-connect-$lang');
    });

    testWidgets('copying $lang', (t) async {
      final app = makeApp(lang: lang)
        ..running = true
        ..total = 3450
        ..safe = 3212
        ..progress = (Progress()
          ..stage = Stage.sending
          ..toSend = 238
          ..sent = 41
          ..current = 'IMG_20261223_184502.jpg'
          ..bytesToSend = 900000000
          ..bytesSent = 160000000);
      await shot(t, HomeScreen(app: app, accessCheck: allowed), '3-copying-$lang');
    });

    testWidgets('all safe $lang', (t) async {
      final app = makeApp(lang: lang)
        ..total = 3450
        ..safe = 3450;
      await shot(t, HomeScreen(app: app, accessCheck: allowed), '4-all-safe-$lang');
      expect(app.backups, 1, reason: 'opening the app starts a backup');
    });

    testWidgets('computer off $lang', (t) async {
      final app = makeApp(lang: lang)
        ..total = 3450
        ..safe = 3300;
      app.problem = app.t('offline', {'computer': 'Rina-PC'});
      await shot(t, HomeScreen(app: app, accessCheck: allowed), '5-computer-off-$lang');
    });
  }

  testWidgets('no photo permission', (t) async {
    final app = makeApp()
      ..total = 0
      ..safe = 0;
    await shot(t, HomeScreen(app: app, accessCheck: denied), '6-no-permission-en');
    expect(app.backups, 0, reason: 'no backup without permission');
  });

  testWidgets('settings', (t) async {
    await shot(t, SettingsScreen(app: makeApp()), '7-settings-en');
  });

  test('every word has a Bangla version', () {
    final en = T('en');
    // T falls back to English, so check the table directly.
    for (final key in ['welcomeTitle', 'backupNow', 'freeUp', 'offline', 'freeOffer', 'disconnectConfirm']) {
      expect(T('bn')(key), isNot(en(key)));
    }
  });
}
