// Backups while the app is closed.
// Android: WorkManager runs us about every hour on Wi-Fi (and while charging, if chosen).
// iPhone: iOS decides when, usually at night while charging; it may be rare.
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:workmanager/workmanager.dart';

import 'backup_service.dart';
import 'photos.dart';

const _taskName = 'fotonido-backup';
const iosTaskId = 'io.github.mahabub407.fotonido.backup';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await Background.runOnce();
    } catch (_) {
      // Nothing to show; the next run tries again.
    }
    if (Platform.isIOS) {
      // iOS processing tasks run once; ask for the next one.
      final files = PhoneFiles(await getApplicationSupportDirectory());
      final s = await files.loadSettings();
      if (s.computer != null) await Background.schedule(chargingOnly: s.chargingOnly);
    }
    return true;
  });
}

class Background {
  static Future<void> init() async {
    await Workmanager().initialize(callbackDispatcher);
  }

  static Future<void> schedule({required bool chargingOnly}) async {
    if (Platform.isAndroid) {
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        frequency: const Duration(hours: 1),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
        constraints: Constraints(
          networkType: NetworkType.unmetered, // Wi-Fi, never mobile data
          requiresCharging: chargingOnly,
          requiresBatteryNotLow: true,
          requiresStorageNotLow: false,
          requiresDeviceIdle: false,
        ),
      );
    } else if (Platform.isIOS) {
      await Workmanager().registerProcessingTask(
        iosTaskId,
        _taskName,
        initialDelay: const Duration(minutes: 30),
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresCharging: chargingOnly,
        ),
      );
    }
  }

  static Future<void> cancel() => Workmanager().cancelAll();

  /// One background run. Never asks for anything: if permission is missing, it just stops.
  static Future<void> runOnce() async {
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
      ),
    );
    if (!state.hasAccess) return;
    final files = PhoneFiles(await getApplicationSupportDirectory());
    final settings = await files.loadSettings();
    if (settings.computer == null) return;
    final lock = RunLock(files);
    if (!await lock.acquire()) return;
    try {
      var last = DateTime.now();
      await backupOnce(
        settings: settings,
        files: files,
        source: PhoneLibrary(),
        // Android stops background work after 10 minutes; the next run carries on.
        timeLimit: const Duration(minutes: 8),
        onProgress: (_) {
          if (DateTime.now().difference(last).inSeconds > 30) {
            last = DateTime.now();
            lock.touch();
          }
        },
      );
    } finally {
      await lock.release();
      await PhoneLibrary.cleanUp();
    }
  }
}
