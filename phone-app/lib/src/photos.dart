// The phone's photo library, through the photo_manager plugin.
import 'dart:io';

import 'package:photo_manager/photo_manager.dart';

import 'engine.dart';

class PhoneLibrary implements PhotoSource {
  final Map<String, AssetEntity> _entities = {};

  /// Asks for permission to read photos. Returns true if we may read at least some.
  static Future<bool> askPermission() async {
    final state = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
      ),
    );
    return state.hasAccess;
  }

  /// True if the user gave access to only some photos (iPhone and Android 14+).
  static Future<bool> isLimited() async {
    final state = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
      ),
    );
    return state == PermissionState.limited;
  }

  @override
  Future<List<LocalAsset>> list() async {
    _entities.clear();
    final paths = await PhotoManager.getAssetPathList(onlyAll: true, type: RequestType.common);
    if (paths.isEmpty) return [];
    final all = paths.first;
    final count = await all.assetCountAsync;
    final out = <LocalAsset>[];
    const page = 500;
    for (var start = 0; start < count; start += page) {
      final list = await all.getAssetListRange(start: start, end: start + page > count ? count : start + page);
      for (final e in list) {
        _entities[e.id] = e;
        var cloudOnly = false;
        if (Platform.isIOS) {
          cloudOnly = !await e.isLocallyAvailable(isOrigin: true);
        }
        out.add(LocalAsset(
          id: e.id,
          name: e.title ?? '',
          size: 0, // not known without opening the file on iPhone; the engine measures it
          modified: e.modifiedDateTime.millisecondsSinceEpoch,
          taken: e.createDateTime.millisecondsSinceEpoch,
          inCloudOnly: cloudOnly,
        ));
      }
    }
    out.sort((a, b) => b.taken.compareTo(a.taken));
    return out;
  }

  @override
  Future<File?> file(LocalAsset a) async {
    final e = _entities[a.id] ?? await AssetEntity.fromId(a.id);
    return e?.originFile;
  }

  @override
  Future<List<String>> delete(List<LocalAsset> assets) async {
    final entities = <AssetEntity>[];
    for (final a in assets) {
      final e = _entities[a.id] ?? await AssetEntity.fromId(a.id);
      if (e != null) entities.add(e);
    }
    if (entities.isEmpty) return [];
    // On Android 11 and newer, photos go to the phone's own trash for 30 days.
    // On iPhone they go to "Recently Deleted". Either way the phone asks first.
    if (Platform.isAndroid) {
      try {
        return await PhotoManager.editor.android.moveToTrash(entities);
      } catch (_) {
        // Android 10 and older have no trash: the phone asks, then deletes.
      }
    }
    return await PhotoManager.editor.deleteWithIds([for (final e in entities) e.id]);
  }

  /// Removes temporary copies the plugin makes on iPhone.
  static Future<void> cleanUp() => PhotoManager.clearFileCache();
}
