// Talking to the Keep My Photos computer app over the home network.
//
// The app always uses the encrypted port. The computer's certificate is not signed by
// anyone, so instead of trusting certificate authorities we "pin" it: the QR code holds the
// certificate's SHA-256 fingerprint, and any other certificate is refused.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// What the phone needs to reach its computer. Saved after pairing.
class ComputerInfo {
  ComputerInfo({
    required this.host,
    required this.port,
    required this.fingerprint,
    required this.name,
    this.token = '',
    this.deviceName = '',
  });

  String host;
  final int port;
  final String fingerprint;
  final String name;
  final String token;
  final String deviceName;

  ComputerInfo copyWith({String? host, String? token, String? deviceName}) => ComputerInfo(
        host: host ?? this.host,
        port: port,
        fingerprint: fingerprint,
        name: name,
        token: token ?? this.token,
        deviceName: deviceName ?? this.deviceName,
      );

  Map<String, dynamic> toJson() => {
        'host': host,
        'port': port,
        'fingerprint': fingerprint,
        'name': name,
        'token': token,
        'deviceName': deviceName,
      };

  static ComputerInfo fromJson(Map<String, dynamic> j) => ComputerInfo(
        host: j['host'] as String,
        port: j['port'] as int,
        fingerprint: j['fingerprint'] as String,
        name: j['name'] as String? ?? '',
        token: j['token'] as String? ?? '',
        deviceName: j['deviceName'] as String? ?? '',
      );
}

/// The QR code's contents, read into parts.
class PairCode {
  PairCode(this.host, this.port, this.secret, this.fingerprint, this.computerName);
  final String host;
  final int port;
  final String secret;
  final String fingerprint;
  final String computerName;

  /// Reads `http://192.168.1.5:8765/#k=…&fp=…&s=8766&n=…`. Returns null for anything else.
  static PairCode? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.host.isEmpty || uri.fragment.isEmpty) return null;
    Map<String, String> q;
    try {
      q = Uri.splitQueryString(uri.fragment);
    } catch (_) {
      return null;
    }
    final k = q['k'], fp = q['fp']?.toLowerCase(), s = int.tryParse(q['s'] ?? '');
    if (k == null || k.isEmpty || fp == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(fp) || s == null) {
      return null;
    }
    return PairCode(uri.host, s, k, fp, q['n'] ?? '');
  }
}

/// A problem reported by the computer, or no answer at all ([kind] == 'network').
class ApiException implements Exception {
  ApiException(this.status, this.kind, this.message, {this.offset});
  final int status;
  final String kind;
  final String message;
  final int? offset;

  bool get isNetwork => status == 0;
  bool get notPaired => kind == 'not_paired';
  bool get diskFull => kind == 'disk_full';

  @override
  String toString() => 'ApiException($status, $kind, $message)';
}

/// Result of starting (or resuming) an upload.
class BeginResult {
  BeginResult(this.uploadId, this.offset, this.done, this.sha256);
  final String uploadId;
  final int offset;
  final bool done;
  final String sha256;
}

/// One connection to one computer.
class ComputerLink {
  ComputerLink(this.host, this.port, this.fingerprint, {this.token = '', Duration? timeout})
      : timeout = timeout ?? const Duration(seconds: 30) {
    // No trusted roots: every certificate goes through the pin check below.
    _client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = const Duration(seconds: 8)
      ..idleTimeout = const Duration(seconds: 20)
      ..findProxy = ((_) => 'DIRECT') // never send home traffic through a proxy
      ..badCertificateCallback = (cert, host, port) => _pinned(cert);
  }

  factory ComputerLink.forComputer(ComputerInfo c) =>
      ComputerLink(c.host, c.port, c.fingerprint, token: c.token);

  final String host;
  final int port;
  final String fingerprint;
  String token;
  final Duration timeout;
  late final HttpClient _client;

  bool _pinned(X509Certificate cert) => sha256.convert(cert.der).toString() == fingerprint;

  void close() => _client.close(force: true);

  Uri _u(String path) => Uri(scheme: 'https', host: host, port: port, path: path);

  Future<Map<String, dynamic>> _send(String method, String path,
      {Object? json, List<int>? bytes, Map<String, String>? headers, Duration? timeout}) async {
    try {
      final req = await _client.openUrl(method, _u(path)).timeout(timeout ?? this.timeout);
      if (token.isNotEmpty) req.headers.set('Authorization', 'Bearer $token');
      headers?.forEach(req.headers.set);
      if (json != null) {
        final b = utf8.encode(jsonEncode(json));
        req.headers.contentType = ContentType.json;
        req.contentLength = b.length;
        req.add(b);
      } else if (bytes != null) {
        req.headers.contentType = ContentType.binary;
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final resp = await req.close().timeout(timeout ?? this.timeout);
      // Belt and braces: check the pin again on the answer.
      final cert = resp.certificate;
      if (cert == null || !_pinned(cert)) {
        await resp.drain<void>();
        throw ApiException(0, 'wrong_computer', 'That is not your Keep My Photos computer.');
      }
      final text = await resp.transform(utf8.decoder).join().timeout(timeout ?? this.timeout);
      Map<String, dynamic> body = {};
      if (text.isNotEmpty) {
        try {
          body = (jsonDecode(text) as Map).cast<String, dynamic>();
        } catch (_) {}
      }
      if (resp.statusCode >= 300) {
        throw ApiException(resp.statusCode, body['error'] as String? ?? 'http',
            body['message'] as String? ?? 'HTTP ${resp.statusCode}',
            offset: (body['offset'] as num?)?.toInt());
      }
      return body;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException(0, 'network', 'The computer took too long to answer.');
    } on HandshakeException catch (e) {
      throw ApiException(0, 'wrong_computer', e.toString());
    } on IOException catch (e) {
      throw ApiException(0, 'network', e.toString());
    }
  }

  /// Checks that this address is our computer. Used when its address may have changed.
  Future<Map<String, dynamic>> hello({Duration? timeout}) =>
      _send('GET', '/api/v1/hello', timeout: timeout);

  /// Connects this phone using the secret from the QR code. Returns the phone's token.
  Future<String> pair(String secret, String phoneName, String platform) async {
    final r = await _send('POST', '/api/v1/pair',
        json: {'secret': secret, 'name': phoneName, 'platform': platform});
    token = r['token'] as String;
    return token;
  }

  /// Asks which files the computer already has. Returns id -> SHA-256.
  Future<Map<String, String>> check(List<Map<String, dynamic>> items) async {
    final r = await _send('POST', '/api/v1/check', json: {'items': items});
    return ((r['hashes'] as Map?) ?? {}).cast<String, String>();
  }

  Future<BeginResult> begin(Map<String, dynamic> meta) async {
    final r = await _send('POST', '/api/v1/uploads', json: meta);
    return BeginResult(r['uploadId'] as String? ?? '', (r['offset'] as num?)?.toInt() ?? 0,
        r['done'] == true, r['sha256'] as String? ?? '');
  }

  /// Sends one piece. Returns the new offset, and whether the file is complete.
  Future<(int, bool, String)> sendChunk(String uploadId, int offset, List<int> data) async {
    final r = await _send('PATCH', '/api/v1/uploads/$uploadId',
        bytes: data,
        headers: {'Upload-Offset': '$offset'},
        timeout: const Duration(seconds: 90));
    return ((r['offset'] as num?)?.toInt() ?? offset + data.length, r['done'] == true,
        r['sha256'] as String? ?? '');
  }

  /// Asks the computer to re-read each file from its disk right now.
  Future<Set<String>> verify(List<String> hashes) async {
    final r = await _send('POST', '/api/v1/verify', json: {'sha256': hashes},
        timeout: const Duration(minutes: 5));
    return ((r['verified'] as List?) ?? []).cast<String>().toSet();
  }
}
