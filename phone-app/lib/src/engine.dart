// The backup itself: which photos to send, sending them in pieces that can resume, and the
// safe "free up space" step. No Flutter widgets here, so it can be tested on a computer
// against the real computer app.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'api.dart';

/// A photo or video on the phone.
class LocalAsset {
  LocalAsset({
    required this.id,
    required this.name,
    required this.size,
    required this.modified,
    required this.taken,
    this.inCloudOnly = false,
  });
  final String id;
  final String name;
  final int size; // bytes; 0 if not known until the file is opened
  final int modified; // Unix milliseconds
  final int taken; // Unix milliseconds
  final bool inCloudOnly; // iPhone: original is only in iCloud
}

/// Where photos come from. On the phone this is the photo library; in tests, a folder.
abstract class PhotoSource {
  /// All photos and videos, newest first.
  Future<List<LocalAsset>> list();

  /// The original file. May be null if the photo was deleted in the meantime.
  Future<File?> file(LocalAsset a);

  /// Deletes photos from the phone (the phone asks the user to confirm).
  /// Returns the ids that were really deleted.
  Future<List<String>> delete(List<LocalAsset> assets);
}

/// What the phone remembers about one backed-up photo.
class Saved {
  Saved(this.sha256, this.size, this.modified);
  final String sha256;
  final int size;
  final int modified;
  Map<String, dynamic> toJson() => {'h': sha256, 's': size, 'm': modified};
  static Saved fromJson(Map<String, dynamic> j) =>
      Saved(j['h'] as String, (j['s'] as num).toInt(), (j['m'] as num).toInt());
}

/// The list of photos this phone has backed up, kept in a small file on the phone.
class SavedList {
  SavedList(this.file);
  final File file;
  final Map<String, Saved> items = {};
  int lastBackup = 0;

  Future<void> load() async {
    items.clear();
    if (!await file.exists()) return;
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      lastBackup = (j['lastBackup'] as num?)?.toInt() ?? 0;
      (j['items'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
        items[k] = Saved.fromJson((v as Map).cast<String, dynamic>());
      });
    } catch (_) {
      // A damaged list only means we ask the computer again; nothing is lost.
      items.clear();
    }
  }

  Future<void> save() async {
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode({
      'lastBackup': lastBackup,
      'items': items.map((k, v) => MapEntry(k, v.toJson())),
    }), flush: true);
    await tmp.rename(file.path);
  }

  bool has(LocalAsset a) {
    final s = items[a.id];
    return s != null && s.modified == a.modified && (a.size == 0 || s.size == a.size);
  }
}

enum Stage { idle, checking, sending, done }

class Progress {
  Stage stage = Stage.idle;
  int total = 0; // photos on the phone
  int safe = 0; // photos known to be on the computer
  int toSend = 0;
  int sent = 0;
  String current = '';
  int bytesSent = 0;
  int bytesToSend = 0;
}

/// Why a run stopped early.
enum StopReason { none, cancelled, offline, notPaired, diskFull, wrongComputer, other }

class RunResult {
  RunResult(this.sent, this.safe, this.total, this.reason, [this.message = '']);
  final int sent;
  final int safe;
  final int total;
  final StopReason reason;
  final String message;
  bool get complete => reason == StopReason.none;
}

typedef ProgressCallback = void Function(Progress p);

class BackupEngine {
  BackupEngine({
    required this.source,
    required this.link,
    required this.saved,
    this.chunkSize = 4 * 1024 * 1024,
    this.skipCloudOnly = true,
  });

  final PhotoSource source;
  final ComputerLink link;
  final SavedList saved;
  final int chunkSize;
  final bool skipCloudOnly;
  bool _cancel = false;

  void cancel() => _cancel = true;

  static Map<String, dynamic> _meta(LocalAsset a, int size, [String sha = '']) => {
        'id': a.id,
        'name': a.name,
        'size': size,
        'modified': a.modified,
        'taken': a.taken,
        if (sha.isNotEmpty) 'sha256': sha,
      };

  /// Copies every photo that isn't on the computer yet.
  Future<RunResult> run({ProgressCallback? onProgress, Duration? timeLimit}) async {
    _cancel = false;
    final started = DateTime.now();
    final p = Progress()..stage = Stage.checking;
    void tell() => onProgress?.call(p);
    tell();

    final all = await source.list();
    final assets = skipCloudOnly ? all.where((a) => !a.inCloudOnly).toList() : all;
    p.total = assets.length;
    var todo = assets.where((a) => !saved.has(a)).toList();
    p.safe = p.total - todo.length;
    tell();

    try {
      // Ask the computer about the rest, 500 at a time (after a reinstall it may have them).
      final missing = <LocalAsset>[];
      for (var i = 0; i < todo.length; i += 500) {
        if (_cancel) return RunResult(0, p.safe, p.total, StopReason.cancelled);
        final batch = todo.sublist(i, i + 500 > todo.length ? todo.length : i + 500);
        final have = await link.check([for (final a in batch) _meta(a, a.size)]);
        for (final a in batch) {
          final h = have[a.id];
          if (h != null) {
            saved.items[a.id] = Saved(h, a.size, a.modified);
            p.safe++;
          } else {
            missing.add(a);
          }
        }
        tell();
      }
      await saved.save();

      p.stage = Stage.sending;
      p.toSend = missing.length;
      p.bytesToSend = missing.fold(0, (s, a) => s + a.size);
      tell();
      var sinceSave = 0;
      for (final a in missing) {
        if (_cancel) return await _stop(p, StopReason.cancelled);
        if (timeLimit != null && DateTime.now().difference(started) > timeLimit) {
          return await _stop(p, StopReason.cancelled, 'time limit');
        }
        p.current = a.name;
        tell();
        final ok = await _sendOne(a, p, tell);
        if (ok) {
          p.sent++;
          p.safe++;
          if (++sinceSave >= 10) {
            await saved.save();
            sinceSave = 0;
          }
        }
        tell();
      }
      saved.lastBackup = DateTime.now().millisecondsSinceEpoch;
      await saved.save();
      p.stage = Stage.done;
      p.current = '';
      tell();
      return RunResult(p.sent, p.safe, p.total, StopReason.none);
    } on ApiException catch (e) {
      await saved.save();
      if (_cancel) return RunResult(p.sent, p.safe, p.total, StopReason.cancelled);
      final reason = e.notPaired
          ? StopReason.notPaired
          : e.diskFull
              ? StopReason.diskFull
              : e.kind == 'wrong_computer'
                  ? StopReason.wrongComputer
                  : e.isNetwork
                      ? StopReason.offline
                      : StopReason.other;
      return RunResult(p.sent, p.safe, p.total, reason, e.message);
    }
  }

  Future<RunResult> _stop(Progress p, StopReason r, [String msg = '']) async {
    await saved.save();
    return RunResult(p.sent, p.safe, p.total, r, msg);
  }

  /// Sends one file. Returns false if it vanished from the phone. Throws on network trouble.
  Future<bool> _sendOne(LocalAsset a, Progress p, void Function() tell) async {
    final f = await source.file(a);
    if (f == null || !await f.exists()) return false;
    final size = await f.length();
    final sha = (await sha256.bind(f.openRead()).first).toString();
    var countedBytes = 0;
    var damagedOnce = false;
    while (true) {
      var r = await link.begin(_meta(a, size, sha));
      if (r.done) {
        saved.items[a.id] = Saved(r.sha256.isNotEmpty ? r.sha256 : sha, size, a.modified);
        p.bytesSent += size - countedBytes;
        return true;
      }
      var offset = r.offset;
      p.bytesSent += offset - countedBytes;
      countedBytes = offset;
      final raf = await f.open();
      try {
        var conflicts = 0;
        while (offset < size) {
          if (_cancel) throw ApiException(0, 'network', 'cancelled');
          await raf.setPosition(offset);
          final want = (size - offset) < chunkSize ? size - offset : chunkSize;
          final data = await raf.read(want);
          if (data.length != want) throw ApiException(0, 'read', 'The photo changed while it was being read.');
          try {
            final (newOff, done, h) = await link.sendChunk(r.uploadId, offset, data);
            p.bytesSent += newOff - countedBytes;
            countedBytes = newOff;
            offset = newOff;
            tell();
            if (done) {
              if (h.isNotEmpty && h != sha) throw ApiException(422, 'damaged', 'hash mismatch');
              saved.items[a.id] = Saved(sha, size, a.modified);
              return true;
            }
          } on ApiException catch (e) {
            if (e.status == 409 && e.offset != null && ++conflicts < 5) {
              p.bytesSent += e.offset! - countedBytes;
              countedBytes = e.offset!;
              offset = e.offset!;
              continue;
            }
            if (e.status == 422 && !damagedOnce) {
              damagedOnce = true;
              p.bytesSent -= countedBytes;
              countedBytes = 0;
              break; // start this file again
            }
            if (e.status == 404) break; // the computer forgot the upload: begin again
            rethrow;
          }
        }
      } finally {
        await raf.close();
      }
      if (offset >= size && saved.items[a.id]?.sha256 == sha) return true;
    }
  }

  /// Finds backed-up photos older than [keepDays] and asks the computer to re-check each one
  /// on its disk. Only those that pass come back, ready for [freeUp].
  Future<(List<LocalAsset>, int)> findSafeToRemove({int keepDays = 30, DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).subtract(Duration(days: keepDays)).millisecondsSinceEpoch;
    final candidates = <LocalAsset>[];
    for (final a in await source.list()) {
      final s = saved.items[a.id];
      if (s == null || s.modified != a.modified || (a.size != 0 && s.size != a.size)) continue;
      if (a.taken > cutoff) continue;
      candidates.add(a);
    }
    final ok = <LocalAsset>[];
    var bytes = 0;
    for (var i = 0; i < candidates.length; i += 500) {
      final batch = candidates.sublist(i, i + 500 > candidates.length ? candidates.length : i + 500);
      final verified = await link.verify([for (final a in batch) saved.items[a.id]!.sha256]);
      for (final a in batch) {
        if (verified.contains(saved.items[a.id]!.sha256)) {
          ok.add(a);
          bytes += saved.items[a.id]!.size;
        }
      }
    }
    return (ok, bytes);
  }

  /// Removes photos from the phone that [findSafeToRemove] returned. Before deleting, each
  /// file on the phone is hashed again, so a photo edited since its backup is never removed.
  Future<int> freeUp(List<LocalAsset> verified) async {
    final sure = <LocalAsset>[];
    for (final a in verified) {
      final s = saved.items[a.id];
      final f = await source.file(a);
      if (s == null || f == null || !await f.exists()) continue;
      final h = (await sha256.bind(f.openRead()).first).toString();
      if (h == s.sha256) sure.add(a);
    }
    if (sure.isEmpty) return 0;
    final deleted = await source.delete(sure);
    for (final id in deleted) {
      saved.items.remove(id);
    }
    await saved.save();
    return deleted.length;
  }
}
