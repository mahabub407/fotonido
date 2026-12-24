// Runs one backup, from the app or from the background. Handles finding the computer
// again if its address changed.
import 'dart:convert';
import 'dart:io';

import 'api.dart';
import 'discovery.dart';
import 'engine.dart';

/// Settings saved on the phone.
class PhoneSettings {
  PhoneSettings({this.computer, this.chargingOnly = true, this.keepDays = 30, this.lang = ''});
  ComputerInfo? computer;
  bool chargingOnly;
  int keepDays;
  String lang; // '' = follow the phone
  String lastMessage = '';
  int lastRun = 0;

  Map<String, dynamic> toJson() => {
        'computer': computer?.toJson(),
        'chargingOnly': chargingOnly,
        'keepDays': keepDays,
        'lang': lang,
        'lastMessage': lastMessage,
        'lastRun': lastRun,
      };

  static PhoneSettings fromJson(Map<String, dynamic> j) => PhoneSettings(
        computer: j['computer'] == null
            ? null
            : ComputerInfo.fromJson((j['computer'] as Map).cast<String, dynamic>()),
        chargingOnly: j['chargingOnly'] as bool? ?? true,
        keepDays: (j['keepDays'] as num?)?.toInt() ?? 30,
        lang: j['lang'] as String? ?? '',
      )
        ..lastMessage = j['lastMessage'] as String? ?? ''
        ..lastRun = (j['lastRun'] as num?)?.toInt() ?? 0;
}

/// Where the phone keeps its two small files.
class PhoneFiles {
  PhoneFiles(this.dir);
  final Directory dir;
  File get settingsFile => File('${dir.path}/settings.json');
  File get savedFile => File('${dir.path}/backed-up.json');

  Future<PhoneSettings> loadSettings() async {
    try {
      return PhoneSettings.fromJson(jsonDecode(await settingsFile.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      return PhoneSettings();
    }
  }

  Future<void> saveSettings(PhoneSettings s) async {
    await dir.create(recursive: true);
    final tmp = File('${settingsFile.path}.tmp');
    await tmp.writeAsString(jsonEncode(s.toJson()), flush: true);
    await tmp.rename(settingsFile.path);
  }
}

/// Opens a link to the saved computer. If it doesn't answer at its old address, looks for
/// it on the home network and saves the new address.
Future<ComputerLink?> connect(PhoneSettings s, PhoneFiles files, {bool search = true}) async {
  final c = s.computer;
  if (c == null) return null;
  var link = ComputerLink.forComputer(c);
  try {
    await link.hello(timeout: const Duration(seconds: 5));
    return link;
  } on ApiException catch (e) {
    link.close();
    if (!search || (!e.isNetwork && e.kind != 'wrong_computer')) rethrow;
  }
  final newHost = await findComputer(c.fingerprint, c.port, c.host);
  if (newHost == null) return null;
  s.computer = c.copyWith(host: newHost);
  await files.saveSettings(s);
  link = ComputerLink.forComputer(s.computer!);
  return link;
}

/// One complete backup run.
Future<RunResult> backupOnce({
  required PhoneSettings settings,
  required PhoneFiles files,
  required PhotoSource source,
  ProgressCallback? onProgress,
  Duration? timeLimit,
  void Function(BackupEngine)? onEngine,
}) async {
  ComputerLink? link;
  try {
    link = await connect(settings, files);
  } on ApiException catch (e) {
    return RunResult(0, 0, 0, e.notPaired ? StopReason.notPaired : StopReason.other, e.message);
  }
  if (link == null) return RunResult(0, 0, 0, StopReason.offline);
  final saved = SavedList(files.savedFile);
  await saved.load();
  final engine = BackupEngine(source: source, link: link, saved: saved);
  onEngine?.call(engine);
  try {
    final r = await engine.run(onProgress: onProgress, timeLimit: timeLimit);
    settings.lastRun = DateTime.now().millisecondsSinceEpoch;
    await files.saveSettings(settings);
    return r;
  } finally {
    link.close();
  }
}

/// Stops the app and the background job from backing up at the same time.
class RunLock {
  RunLock(this.files);
  final PhoneFiles files;
  File get _f => File('${files.dir.path}/running.lock');

  Future<bool> acquire() async {
    try {
      if (await _f.exists()) {
        final age = DateTime.now().difference(await _f.lastModified());
        if (age < const Duration(minutes: 12)) return false; // someone else is running
      }
      await files.dir.create(recursive: true);
      await _f.writeAsString('${DateTime.now().millisecondsSinceEpoch}', flush: true);
      return true;
    } catch (_) {
      return true;
    }
  }

  /// Keeps the lock fresh during a long run.
  Future<void> touch() async {
    try {
      await _f.setLastModified(DateTime.now());
    } catch (_) {}
  }

  Future<void> release() async {
    try {
      await _f.delete();
    } catch (_) {}
  }
}
