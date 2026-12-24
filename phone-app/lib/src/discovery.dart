// Finding the computer again after the home router gives it a new address.
// We knock on port [port] of every address in the phone's own network (and the computer's
// last one) and keep the one whose certificate matches. No special permission is needed,
// though iPhone asks once to allow "devices on your local network".
import 'dart:async';
import 'dart:io';

import 'api.dart';

/// Addresses worth trying, nearest first: the same /24 network as the phone and as [lastHost].
Future<List<String>> candidateHosts(String lastHost, {List<String>? phoneAddresses}) async {
  final nets = <String>{};
  void addNet(String ip) {
    final parts = ip.split('.');
    if (parts.length == 4) nets.add(parts.take(3).join('.'));
  }

  final mine = phoneAddresses ?? await _phoneAddresses();
  mine.forEach(addNet);
  addNet(lastHost);
  final out = <String>[];
  for (final n in nets) {
    for (var i = 1; i < 255; i++) {
      final h = '$n.$i';
      if (h != lastHost && !mine.contains(h)) out.add(h);
    }
  }
  return out;
}

Future<List<String>> _phoneAddresses() async {
  try {
    final ifs = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return [
      for (final i in ifs)
        for (final a in i.addresses)
          if (_isPrivate(a.address)) a.address
    ];
  } catch (_) {
    return [];
  }
}

bool _isPrivate(String ip) {
  final p = ip.split('.').map(int.tryParse).toList();
  if (p.length != 4 || p.contains(null)) return false;
  return p[0] == 10 || (p[0] == 172 && p[1]! >= 16 && p[1]! <= 31) || (p[0] == 192 && p[1] == 168);
}

/// Returns the address where the computer with [fingerprint] answers, or null.
Future<String?> findComputer(String fingerprint, int port, String lastHost,
    {List<String>? phoneAddresses, int parallel = 24}) async {
  final hosts = await candidateHosts(lastHost, phoneAddresses: phoneAddresses);
  var next = 0;
  String? found;
  Future<void> worker() async {
    while (found == null && next < hosts.length) {
      final h = hosts[next++];
      // Quick check that something listens there before trying HTTPS.
      try {
        final s = await Socket.connect(h, port, timeout: const Duration(milliseconds: 700));
        s.destroy();
      } catch (_) {
        continue;
      }
      final link = ComputerLink(h, port, fingerprint);
      try {
        await link.hello(timeout: const Duration(seconds: 3));
        found ??= h;
      } catch (_) {
        // Not ours (wrong certificate) or not answering.
      } finally {
        link.close();
      }
    }
  }

  await Future.wait([for (var i = 0; i < parallel; i++) worker()]);
  return found;
}
