// The app's words, loaded from assets/i18n/<code>.json (shared with the computer app).
// English fills any gap.
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' show NumberFormat;

class LanguageInfo {
  const LanguageInfo(this.code, this.name, this.english, this.rtl);
  final String code;
  final String name; // in its own language
  final String english;
  final bool rtl;

  Locale get locale => code == 'zh-TW'
      ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW')
      : Locale(code);
}

class T {
  T(this.lang, this._words, this._english);

  /// Plain English, for tests and before anything is loaded.
  factory T.english(Map<String, String> words) => T('en', words, words);

  final String lang;
  final Map<String, String> _words;
  final Map<String, String> _english;

  static List<LanguageInfo> languages = const [LanguageInfo('en', 'English', 'English', false)];

  String call(String key, [Map<String, Object>? vars]) {
    var s = _words[key] ?? _english[key] ?? key;
    vars?.forEach((k, v) => s = s.replaceAll('{$k}', '$v'));
    return s;
  }

  bool get rtl => languages.any((l) => l.code == lang && l.rtl);

  String _intlLocale() => lang == 'zh-TW' ? 'zh_TW' : lang;

  /// 12345 -> 12,345 (or the local way of writing it).
  String n(num v) {
    try {
      return NumberFormat.decimalPattern(_intlLocale()).format(v);
    } catch (_) {
      return '$v';
    }
  }

  String size(int bytes) {
    if (bytes >= 1e9) return '${n(double.parse((bytes / 1e9).toStringAsFixed(1)))} GB';
    if (bytes >= 1e6) return '${n((bytes / 1e6).round())} MB';
    return '${n((bytes / 1e3).ceil())} KB';
  }

  String ago(int ms) {
    if (ms == 0) return call('never');
    final m = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms)).inMinutes;
    if (m < 2) return call('justNow');
    if (m < 60) return call('minutesAgo', {'n': n(m)});
    if (m < 48 * 60) return call('hoursAgo', {'n': n(m ~/ 60)});
    return call('daysAgo', {'n': n(m ~/ 1440)});
  }

  /// Best language we have for the phone's own locale.
  static String match(Locale device) {
    final codes = languages.map((l) => l.code).toSet();
    final lc = device.languageCode.toLowerCase();
    if (lc == 'zh') {
      final hant = device.scriptCode == 'Hant' || ['TW', 'HK', 'MO'].contains(device.countryCode);
      return hant ? 'zh-TW' : 'zh';
    }
    final base = lc == 'tl' ? 'fil' : lc == 'in' ? 'id' : lc;
    return codes.contains(base) ? base : 'en';
  }

  static Future<Map<String, String>> _read(String code) async {
    final s = await rootBundle.loadString('assets/i18n/$code.json');
    return (jsonDecode(s) as Map).cast<String, String>();
  }

  static Future<void> loadLanguageList() async {
    final s = await rootBundle.loadString('assets/i18n/languages.json');
    languages = [
      for (final l in (jsonDecode(s) as List).cast<Map>())
        LanguageInfo(l['code'] as String, l['name'] as String, l['english'] as String, l['rtl'] == true)
    ];
  }

  /// Loads [choice], or the phone's language when [choice] is empty.
  static Future<T> load(String choice, Locale device) async {
    final code = choice.isNotEmpty && languages.any((l) => l.code == choice) ? choice : match(device);
    final en = await _read('en');
    if (code == 'en') return T('en', en, en);
    try {
      return T(code, await _read(code), en);
    } catch (_) {
      return T('en', en, en);
    }
  }
}
