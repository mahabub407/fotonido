// Runs the phone app's backup code against the real computer app.
// Needs the computer app built first:  cd computer && go build -o ../dist/keepmyphotos-test .
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keepmyphotos/src/api.dart';
import 'package:keepmyphotos/src/backup_service.dart';
import 'package:keepmyphotos/src/discovery.dart';
import 'package:keepmyphotos/src/engine.dart';

/// A pretend photo library: a folder of files.
class FolderSource implements PhotoSource {
  FolderSource(this.dir);
  final Directory dir;
  final Map<String, int> taken = {};
  int deleteCalls = 0;

  @override
  Future<List<LocalAsset>> list() async {
    final files = dir.listSync().whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path));
    return [
      for (final f in files)
        LocalAsset(
          id: f.uri.pathSegments.last,
          name: f.uri.pathSegments.last,
          size: f.lengthSync(),
          modified: f.lastModifiedSync().millisecondsSinceEpoch,
          taken: taken[f.uri.pathSegments.last] ?? DateTime(2025, 6, 1).millisecondsSinceEpoch,
        )
    ];
  }

  @override
  Future<File?> file(LocalAsset a) async {
    final f = File('${dir.path}/${a.id}');
    return await f.exists() ? f : null;
  }

  @override
  Future<List<String>> delete(List<LocalAsset> assets) async {
    deleteCalls++;
    for (final a in assets) {
      await File('${dir.path}/${a.id}').delete();
    }
    return [for (final a in assets) a.id];
  }
}

class Computer {
  Computer._(this.proc, this.cfg, this.backup, this.port, this.fp, this.secret);
  Process proc;
  final Directory cfg, backup;
  final int port;
  final String fp, secret;
  static late String bin;

  static Future<int> _freePort() async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final p = s.port;
    await s.close();
    return p;
  }

  static Future<Process> _start(Directory cfg, Directory backup, List<int> ports) async {
    final p = await Process.start(bin, [
      '--config', cfg.path, '--backup-dir', backup.path, '--background', '--address', '127.0.0.1',
      '--admin-port', '${ports[0]}', '--port', '${ports[1]}', '--secure-port', '${ports[2]}',
    ]);
    p.stdout.drain<void>();
    p.stderr.drain<void>();
    // Wait until it answers.
    for (var i = 0; i < 50; i++) {
      try {
        final s = await Socket.connect('127.0.0.1', ports[2]);
        s.destroy();
        return p;
      } catch (_) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    throw StateError('computer app did not start');
  }

  late List<int> ports;

  static Future<Computer> start() async {
    final cfg = await Directory.systemTemp.createTemp('kmp-cfg');
    final backup = await Directory.systemTemp.createTemp('kmp-backup');
    final ports = [await _freePort(), await _freePort(), await _freePort()];
    final proc = await _start(cfg, backup, ports);
    final conf = jsonDecode(await File('${cfg.path}/config.json').readAsString()) as Map;
    final pem = await File('${cfg.path}/cert.pem').readAsString();
    final der = base64.decode(pem.split('\n').where((l) => !l.startsWith('-----') && l.isNotEmpty).join());
    final c = Computer._(proc, cfg, backup, ports[2], sha256.convert(der).toString(), conf['pairSecret'] as String);
    c.ports = ports;
    return c;
  }

  Future<void> kill() async {
    proc.kill(ProcessSignal.sigkill);
    await proc.exitCode;
  }

  Future<void> restart() async {
    proc = await _start(cfg, backup, ports);
  }

  Future<void> stop() async {
    proc.kill();
    await proc.exitCode;
  }

  /// SHA-256 of every file saved on the computer.
  Set<String> savedHashes() => {
        for (final f in backup.listSync(recursive: true).whereType<File>())
          if (!f.path.contains('.keepmyphotos')) sha256.convert(f.readAsBytesSync()).toString()
      };

  List<File> savedFiles() => backup
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => !f.path.contains('.keepmyphotos'))
      .toList();
}

final rnd = Random(7);
List<int> randomBytes(int n) => List<int>.generate(n, (_) => rnd.nextInt(256));
String hashOf(File f) => sha256.convert(f.readAsBytesSync()).toString();

void main() {
  Computer.bin = Platform.environment['KMP_BIN'] ?? '${Directory.current.parent.path}/dist/keepmyphotos-test';
  if (!File(Computer.bin).existsSync()) {
    test('computer app binary present', () => fail('Build it first: ${Computer.bin}'));
    return;
  }

  late Computer pc;
  late Directory photos, phoneDir;
  late FolderSource source;
  late PhoneFiles files;
  late PhoneSettings settings;

  Future<void> pair() async {
    final link = ComputerLink('127.0.0.1', pc.port, pc.fp);
    final tok = await link.pair(pc.secret, 'Test phone', 'android');
    link.close();
    settings.computer = ComputerInfo(host: '127.0.0.1', port: pc.port, fingerprint: pc.fp, name: 'PC', token: tok);
    await files.saveSettings(settings);
  }

  setUp(() async {
    pc = await Computer.start();
    photos = await Directory.systemTemp.createTemp('kmp-photos');
    phoneDir = await Directory.systemTemp.createTemp('kmp-phone');
    source = FolderSource(photos);
    files = PhoneFiles(phoneDir);
    settings = PhoneSettings();
    for (var i = 0; i < 8; i++) {
      File('${photos.path}/IMG_$i.jpg').writeAsBytesSync(randomBytes(50000 + i * 1000));
    }
    File('${photos.path}/VID_1.mp4').writeAsBytesSync(randomBytes(9 * 1024 * 1024 + 123));
    await pair();
  });

  tearDown(() async {
    await pc.stop();
    for (final d in [pc.cfg, pc.backup, photos, phoneDir]) {
      try {
        d.deleteSync(recursive: true);
      } catch (_) {}
    }
  });

  test('QR code text is understood', () {
    final c = PairCode.parse('http://192.168.1.20:8765/#fp=${'a' * 64}&k=abc&n=Home+PC&s=8766')!;
    expect(c.host, '192.168.1.20');
    expect(c.port, 8766);
    expect(c.secret, 'abc');
    expect(c.computerName, 'Home PC');
    expect(PairCode.parse('https://example.com/'), isNull);
    expect(PairCode.parse('http://1.2.3.4/#k=a&fp=short&s=1'), isNull);
  });

  test('backs up every photo byte for byte, and only once', () async {
    final r = await backupOnce(settings: settings, files: files, source: source);
    expect(r.reason, StopReason.none, reason: r.message);
    expect(r.sent, 9);
    final want = {for (final f in photos.listSync().whereType<File>()) hashOf(f)};
    expect(pc.savedHashes(), want);

    final again = await backupOnce(settings: settings, files: files, source: source);
    expect(again.sent, 0);
    expect(again.safe, 9);
  });

  test('after reinstalling the app, nothing is sent twice', () async {
    await backupOnce(settings: settings, files: files, source: source);
    files.savedFile.deleteSync(); // the phone forgot everything
    final r = await backupOnce(settings: settings, files: files, source: source);
    expect(r.sent, 0);
    expect(r.safe, 9);
    expect(pc.savedFiles().length, 9);
  });

  test('an edited photo is backed up again, the original stays', () async {
    await backupOnce(settings: settings, files: files, source: source);
    final f = File('${photos.path}/IMG_3.jpg');
    f.writeAsBytesSync(randomBytes(51000));
    f.setLastModifiedSync(DateTime.now().add(const Duration(minutes: 1)));
    final r = await backupOnce(settings: settings, files: files, source: source);
    expect(r.sent, 1);
    expect(pc.savedFiles().length, 10);
  });

  test('carries on after the computer stops in the middle of a video', () async {
    final saved = SavedList(files.savedFile);
    final link = ComputerLink.forComputer(settings.computer!);
    final engine = BackupEngine(source: source, link: link, saved: saved, chunkSize: 256 * 1024);
    var killed = false;
    final r = await engine.run(onProgress: (p) {
      if (!killed && p.current == 'VID_1.mp4' && p.bytesSent > 600000 + 3 * 1024 * 1024) {
        killed = true;
        pc.kill();
      }
    });
    link.close();
    expect(killed, isTrue);
    expect(r.reason, StopReason.offline);

    await pc.restart();
    final partial = Directory('${pc.backup.path}/.keepmyphotos/partial').listSync().whereType<File>()
        .where((f) => f.path.endsWith('.part')).toList();
    expect(partial.single.lengthSync(), greaterThan(3 * 1024 * 1024), reason: 'resumes, not restarts');

    final r2 = await backupOnce(settings: settings, files: files, source: source);
    expect(r2.reason, StopReason.none, reason: r2.message);
    expect(pc.savedHashes(), contains(hashOf(File('${photos.path}/VID_1.mp4'))));
    expect(pc.savedFiles().length, 9);
  });

  test('free up space removes only photos the computer re-checked', () async {
    await backupOnce(settings: settings, files: files, source: source);
    source.taken['IMG_0.jpg'] = DateTime.now().millisecondsSinceEpoch; // taken today: kept
    // Someone deletes one backup on the computer.
    final gone = pc.savedFiles().firstWhere((f) => f.path.endsWith('IMG_1.jpg'));
    gone.deleteSync();
    // A photo edited on the phone since its backup (same date stamp, new content).
    final edited = File('${photos.path}/IMG_2.jpg');
    final stamp = edited.lastModifiedSync();
    edited.writeAsBytesSync(randomBytes(edited.lengthSync()));
    edited.setLastModifiedSync(stamp);

    final saved = SavedList(files.savedFile);
    await saved.load();
    final link = ComputerLink.forComputer(settings.computer!);
    final engine = BackupEngine(source: source, link: link, saved: saved);
    final (list, bytes) = await engine.findSafeToRemove(keepDays: 30);
    final ids = list.map((a) => a.id).toSet();
    expect(ids.contains('IMG_0.jpg'), isFalse, reason: 'recent photo kept');
    expect(ids.contains('IMG_1.jpg'), isFalse, reason: 'missing on the computer');
    expect(bytes, greaterThan(9 * 1024 * 1024));
    final n = await engine.freeUp(list);
    link.close();
    expect(n, 6, reason: '9 minus recent, missing and edited');
    final left = photos.listSync().map((e) => e.uri.pathSegments.last).toSet();
    expect(left, {'IMG_0.jpg', 'IMG_1.jpg', 'IMG_2.jpg'});
  });

  test('refuses a computer with the wrong certificate', () async {
    final link = ComputerLink('127.0.0.1', pc.port, 'b' * 64);
    await expectLater(link.hello(), throwsA(isA<ApiException>().having((e) => e.kind, 'kind', 'wrong_computer')));
    link.close();
  });

  test('a removed phone is told it is not connected', () async {
    final s = PhoneSettings(computer: settings.computer!.copyWith(token: 'nope'));
    final r = await backupOnce(settings: s, files: files, source: source);
    expect(r.reason, StopReason.notPaired);
  });

  test('finds the computer again after its address changes', () async {
    final found = await findComputer(pc.fp, pc.port, '127.0.0.250', phoneAddresses: ['127.0.0.251']);
    expect(found, isNotNull);
    expect(await findComputer('c' * 64, pc.port, '127.0.0.250', phoneAddresses: ['127.0.0.251']), isNull);
    // And the backup uses the new address by itself.
    settings.computer = settings.computer!.copyWith(host: '127.0.0.250');
  }, timeout: const Timeout(Duration(minutes: 2)));
}
