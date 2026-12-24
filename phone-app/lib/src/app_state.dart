// What the screens show, and the actions behind their buttons.
import 'dart:async';
import 'dart:io';

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'background.dart';
import 'backup_service.dart';
import 'engine.dart';
import 'photos.dart';
import 'text.dart';

class AppState extends ChangeNotifier {
  late PhoneFiles files;
  PhoneSettings settings = PhoneSettings();
  final PhoneLibrary library = PhoneLibrary();
  bool loaded = false;
  bool running = false;
  Progress? progress;
  RunResult? lastResult;
  String problem = '';
  int safe = 0;
  int total = 0;
  BackupEngine? _engine;
  Locale _device = const Locale('en');
  T t = T.english(const {});
  bool get paired => settings.computer != null;
  String get computerName => settings.computer?.name ?? '';

  Future<void> load(Locale device) async {
    _device = device;
    files = PhoneFiles(await getApplicationSupportDirectory());
    settings = await files.loadSettings();
    await T.loadLanguageList();
    t = await T.load(settings.lang, device);
    final saved = SavedList(files.savedFile);
    await saved.load();
    safe = saved.items.length;
    loaded = true;
    notifyListeners();
  }

  /// [lang] is a language code, or '' to follow the phone.
  Future<void> setLang(String lang) async {
    settings.lang = lang;
    t = await T.load(lang, _device);
    await files.saveSettings(settings);
    notifyListeners();
  }

  /// The phone's language changed while the app was open.
  Future<void> deviceLocaleChanged(Locale device) async {
    _device = device;
    if (settings.lang.isEmpty) {
      t = await T.load('', device);
      notifyListeners();
    }
  }

  Future<void> setChargingOnly(bool v) async {
    settings.chargingOnly = v;
    await files.saveSettings(settings);
    await Background.schedule(chargingOnly: v);
    notifyListeners();
  }

  Future<void> setKeepDays(int d) async {
    settings.keepDays = d;
    await files.saveSettings(settings);
    notifyListeners();
  }

  /// Pairs with the computer from the QR code. Returns an error message, or '' if it worked.
  Future<String> pair(PairCode code, String phoneName) async {
    final link = ComputerLink(code.host, code.port, code.fingerprint);
    try {
      final token = await link.pair(code.secret, phoneName, Platform.isIOS ? 'ios' : 'android');
      final hello = await link.hello();
      settings.computer = ComputerInfo(
        host: code.host,
        port: code.port,
        fingerprint: code.fingerprint,
        name: (hello['computer'] as String?) ?? code.computerName,
        token: token,
        deviceName: phoneName,
      );
      await files.saveSettings(settings);
      // A different computer means a fresh list of what is backed up.
      final saved = SavedList(files.savedFile);
      saved.items.clear();
      await saved.save();
      safe = 0;
      notifyListeners();
      return '';
    } on ApiException catch (e) {
      if (e.isNetwork) return t('cantReach');
      if (e.kind == 'wrong_computer') return t('wrongComputer');
      return e.message;
    } finally {
      link.close();
    }
  }

  Future<void> disconnect() async {
    settings.computer = null;
    await files.saveSettings(settings);
    await Background.cancel();
    lastResult = null;
    problem = '';
    notifyListeners();
  }

  void stop() => _engine?.cancel();

  Future<void> backupNow() async {
    if (running || !paired) return;
    final lock = RunLock(files);
    if (!await lock.acquire()) {
      problem = t('checking');
      notifyListeners();
      return;
    }
    running = true;
    problem = '';
    progress = Progress()..stage = Stage.checking;
    notifyListeners();
    var lastTick = DateTime.now();
    try {
      lastResult = await backupOnce(
        settings: settings,
        files: files,
        source: library,
        onEngine: (e) => _engine = e,
        onProgress: (p) {
          progress = p;
          safe = p.safe;
          total = p.total;
          if (DateTime.now().difference(lastTick).inSeconds >= 30) {
            lastTick = DateTime.now();
            lock.touch();
          }
          notifyListeners();
        },
      );
      safe = lastResult!.safe > 0 ? lastResult!.safe : safe;
      total = lastResult!.total > 0 ? lastResult!.total : total;
      problem = _problemText(lastResult!);
    } catch (e) {
      problem = e.toString();
    } finally {
      running = false;
      _engine = null;
      await lock.release();
      await PhoneLibrary.cleanUp();
      notifyListeners();
    }
  }

  String _problemText(RunResult r) {
    switch (r.reason) {
      case StopReason.none:
      case StopReason.cancelled:
        return '';
      case StopReason.offline:
        return t('offline', {'computer': computerName});
      case StopReason.notPaired:
        return t('notPaired');
      case StopReason.diskFull:
        return t('diskFull');
      case StopReason.wrongComputer:
        return t('wrongComputer');
      case StopReason.other:
        return r.message;
    }
  }

  /// Step 1 of freeing space: find photos the computer has just re-checked.
  Future<(BackupEngine, ComputerLink, List<LocalAsset>, int)?> findFreeable() async {
    final link = await connect(settings, files);
    if (link == null) {
      problem = t('offline', {'computer': computerName});
      notifyListeners();
      return null;
    }
    final saved = SavedList(files.savedFile);
    await saved.load();
    final engine = BackupEngine(source: library, link: link, saved: saved);
    final (list, bytes) = await engine.findSafeToRemove(keepDays: settings.keepDays);
    return (engine, link, list, bytes);
  }
}
