// Screens. Big buttons, few words, one thing per screen.
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:photo_manager/photo_manager.dart';

import 'api.dart';
import 'app_state.dart';
import 'background.dart';
import 'engine.dart';
import 'photos.dart';

const green = Color(0xFF1F6F5C);

ThemeData appTheme() => ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: green, primary: green, onPrimary: Colors.white),
      scaffoldBackgroundColor: const Color(0xFFF4F6F5),
      fontFamilyFallback: const ['Noto Sans Bengali'],
      textTheme: const TextTheme(
        bodyLarge: TextStyle(fontSize: 18, height: 1.4),
        bodyMedium: TextStyle(fontSize: 16, height: 1.4),
      ),
    );

/// The big green button used everywhere.
class BigButton extends StatelessWidget {
  const BigButton(this.label, this.onPressed, {super.key, this.secondary = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = (secondary ? OutlinedButton.styleFrom : FilledButton.styleFrom)(
      minimumSize: const Size.fromHeight(68),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      // Keep the theme's font, but let the button choose the text colour.
      textStyle: TextStyle(
        fontFamily: Theme.of(context).textTheme.labelLarge?.fontFamily,
        fontFamilyFallback: Theme.of(context).textTheme.labelLarge?.fontFamilyFallback,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      side: secondary ? const BorderSide(color: green, width: 2) : null,
      foregroundColor: secondary ? green : Colors.white,
      backgroundColor: secondary ? null : green,
    );
    final child = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      if (icon != null) ...[Icon(icon, size: 26), const SizedBox(width: 10)],
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: secondary
          ? OutlinedButton(onPressed: onPressed, style: style, child: child)
          : FilledButton(onPressed: onPressed, style: style, child: child),
    );
  }
}

class Root extends StatelessWidget {
  const Root({super.key, required this.app, this.accessCheck = phoneAccess});
  final AppState app;
  final AccessCheck accessCheck;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (!app.loaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        return app.paired ? HomeScreen(app: app, accessCheck: accessCheck) : WelcomeScreen(app: app);
      },
    );
  }
}

AppBar _bar(AppState app, BuildContext context, {List<Widget>? actions}) => AppBar(
      title: Text(app.t('appName'), style: const TextStyle(fontWeight: FontWeight.w700)),
      backgroundColor: Colors.white,
      actions: [
        TextButton(
          onPressed: () => app.setLang(app.t.lang == 'en' ? 'bn' : 'en'),
          child: Text(app.t.lang == 'en' ? 'বাংলা' : 'English', style: const TextStyle(fontSize: 16)),
        ),
        ...?actions,
      ],
    );

// ---------- First time ----------

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final t = app.t;
    return Scaffold(
      appBar: _bar(app, context),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const Icon(Icons.photo_library_rounded, size: 88, color: green),
          const SizedBox(height: 12),
          Text(t('welcomeTitle'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          Text(t('welcomeBody'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 24),
          _Step(n: 1, text: t('step1')),
          _Step(n: 2, text: t('step2')),
          const SizedBox(height: 16),
          BigButton(t('scanButton'), () => _scan(context), icon: Icons.qr_code_scanner),
        ]),
      ),
    );
  }

  Future<void> _scan(BuildContext context) async {
    final code = await Navigator.of(context).push<PairCode>(MaterialPageRoute(builder: (_) => ScanScreen(app: app)));
    if (code == null || !context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => NameScreen(app: app, code: code)));
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text});
  final int n;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(radius: 16, backgroundColor: green, child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
        ]),
      );
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key, required this.app});
  final AppState app;
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  String _hint = '';
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.app.t;
    return Scaffold(
      appBar: AppBar(title: Text(t('scanTitle'), style: const TextStyle(fontSize: 18))),
      body: Stack(children: [
        MobileScanner(
          onDetect: (capture) {
            if (_done) return;
            for (final b in capture.barcodes) {
              final code = PairCode.parse(b.rawValue ?? '');
              if (code != null) {
                _done = true;
                Navigator.of(context).pop(code);
                return;
              }
            }
            setState(() => _hint = t('scanBad'));
          },
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(t('cameraDenied'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 18)),
                const SizedBox(height: 16),
                BigButton(t('openSettings'), () => PhotoManager.openSetting()),
              ]),
            ),
          ),
        ),
        if (_hint.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(14)),
              child: Text(_hint, style: const TextStyle(color: Colors.white, fontSize: 17), textAlign: TextAlign.center),
            ),
          ),
      ]),
    );
  }
}

class NameScreen extends StatefulWidget {
  const NameScreen({super.key, required this.app, required this.code});
  final AppState app;
  final PairCode code;
  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  late final TextEditingController _name =
      TextEditingController(text: Platform.isIOS ? 'iPhone' : 'Android phone');
  bool _busy = false;
  String _error = '';

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await widget.app.pair(widget.code, _name.text.trim());
    if (!mounted) return;
    if (err.isNotEmpty) {
      setState(() {
        _busy = false;
        _error = err;
      });
      return;
    }
    final allowed = await PhoneLibrary.askPermission();
    await Background.schedule(chargingOnly: widget.app.settings.chargingOnly);
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (allowed) widget.app.backupNow();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.app.t;
    return Scaffold(
      appBar: _bar(widget.app, context),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Text(t('nameTitle', {'computer': widget.code.computerName}),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 24),
          Text(t('nameLabel'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 40,
            style: const TextStyle(fontSize: 20),
            decoration: InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
          ),
          const SizedBox(height: 8),
          Text(t('needPhotos'), style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 16),
          BigButton(_busy ? t('connecting') : t('connect'), _busy ? null : _connect),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 17)),
            ),
        ]),
      ),
    );
  }
}

// ---------- Every day ----------

/// Reads photo permission: (allowed, only some photos). Replaceable in tests.
typedef AccessCheck = Future<(bool, bool)> Function();

Future<(bool, bool)> phoneAccess() async {
  final state = await PhotoManager.getPermissionState(
    requestOption: const PermissionRequestOption(
      androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
    ),
  );
  return (state.hasAccess, state == PermissionState.limited);
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.app, this.accessCheck = phoneAccess});
  final AppState app;
  final AccessCheck accessCheck;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  bool? _hasAccess;
  bool _limited = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkAccess(startBackup: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkAccess(startBackup: true);
  }

  Future<void> _checkAccess({bool startBackup = false}) async {
    final (allowed, limited) = await widget.accessCheck();
    if (!mounted) return;
    setState(() {
      _hasAccess = allowed;
      _limited = limited;
    });
    if (allowed && startBackup) widget.app.backupNow();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final t = app.t;
    final p = app.progress;
    final computer = app.computerName;
    final total = app.total;
    final everything = total > 0 && app.safe >= total && !app.running;

    return Scaffold(
      appBar: _bar(app, context, actions: [
        IconButton(
          tooltip: t('settings'),
          icon: const Icon(Icons.settings, size: 28),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(app: app))),
        ),
      ]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          if (_hasAccess == false) ...[
            Text(t('photosDenied'), style: Theme.of(context).textTheme.bodyLarge),
            BigButton(t('allowPhotos'), () async {
              final ok = await PhoneLibrary.askPermission();
              if (!ok) await PhotoManager.openSetting();
              _checkAccess(startBackup: true);
            }),
            const SizedBox(height: 24),
          ],
          if (_hasAccess != false) ...[
          Icon(everything ? Icons.check_circle_rounded : Icons.cloud_upload_rounded, size: 96, color: green),
          const SizedBox(height: 8),
          if (everything)
            Text(t('allSafe', {'computer': computer}), textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700))
          else ...[
            Text(total > 0 ? t('safeOf', {'safe': t.n(app.safe), 'total': t.n(total)}) : t.n(app.safe), textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: green)),
            Text(t('safeOn', {'computer': computer}), textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
          ],
          ],
          const SizedBox(height: 16),
          if (app.running && p != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                minHeight: 14,
                value: p.stage == Stage.sending && p.bytesToSend > 0 ? (p.bytesSent / p.bytesToSend).clamp(0.0, 1.0) : null,
              ),
            ),
            const SizedBox(height: 8),
            Text(p.stage == Stage.sending ? t('copying', {'n': t.n(p.sent + 1 > p.toSend ? p.toSend : p.sent + 1), 'total': t.n(p.toSend)}) : t('checking'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (p.current.isNotEmpty)
              Text(p.current, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
            BigButton(t('stop'), app.stop, secondary: true),
          ] else
            BigButton(t('backupNow'), _hasAccess == true ? app.backupNow : null, icon: Icons.backup_rounded),
          if (app.problem.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFDECEA), borderRadius: BorderRadius.circular(12)),
              child: Text(app.problem, style: const TextStyle(fontSize: 17, color: Color(0xFF8C1D18))),
            ),
          const SizedBox(height: 8),
          Text(t('lastBackup', {'when': t.ago(app.settings.lastRun)}), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          Text(Platform.isIOS ? t('autoIos') : t('auto'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          if (_limited) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('limited'), textAlign: TextAlign.center)),
          if (Platform.isIOS) Text(t('cloudSkipped'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          const SizedBox(height: 24),
          BigButton(t('freeUp'), app.running ? null : () => _freeUp(context), secondary: true, icon: Icons.cleaning_services_rounded),
        ]),
      ),
    );
  }

  Future<void> _freeUp(BuildContext context) async {
    final app = widget.app;
    final t = app.t;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(children: [
          const CircularProgressIndicator(),
          const SizedBox(width: 20),
          Expanded(child: Text(t('freeChecking', {'computer': app.computerName}))),
        ]),
      ),
    );
    (BackupEngine, ComputerLink, List<LocalAsset>, int)? found;
    String error = '';
    try {
      found = await app.findFreeable();
    } on ApiException catch (e) {
      error = e.isNetwork ? t('offline', {'computer': app.computerName}) : e.message;
    }
    if (!context.mounted) return;
    Navigator.of(context).pop();
    if (found == null) {
      if (error.isNotEmpty || app.problem.isNotEmpty) _message(context, error.isNotEmpty ? error : app.problem);
      return;
    }
    final (engine, link, list, bytes) = found;
    if (list.isEmpty) {
      link.close();
      _message(context, t('freeNone', {'days': app.settings.keepDays}));
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('freeUp')),
        content: Text('${t('freeOffer', {'size': t.size(bytes), 'n': list.length, 'days': app.settings.keepDays, 'computer': app.computerName})}\n\n${t('freeConfirm')}',
            style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('freeGo', {'size': t.size(bytes)}))),
        ],
      ),
    );
    if (go != true) {
      link.close();
      return;
    }
    final n = await engine.freeUp(list);
    link.close();
    await PhoneLibrary.cleanUp();
    if (!context.mounted) return;
    _message(context, '${t('freeDone', {'n': n})}${Platform.isAndroid && n > 0 ? '\n\n${t('freeTrash')}' : ''}');
  }

  void _message(BuildContext context, String text) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text(text, style: const TextStyle(fontSize: 17)),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(widget.app.t('ok')))],
      ),
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final t = app.t;
        return Scaffold(
          appBar: AppBar(title: Text(t('settings'))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            SwitchListTile(
              value: app.settings.chargingOnly,
              onChanged: app.setChargingOnly,
              title: Text(t('chargingOnly'), style: const TextStyle(fontSize: 18)),
            ),
            const Divider(),
            ListTile(title: Text(t('keepDays', {'days': app.settings.keepDays}), style: const TextStyle(fontSize: 18))),
            Wrap(spacing: 8, children: [
              for (final d in [7, 30, 90, 365])
                ChoiceChip(
                  label: Text('$d', style: const TextStyle(fontSize: 17)),
                  selected: app.settings.keepDays == d,
                  onSelected: (_) => app.setKeepDays(d),
                ),
            ]),
            const Divider(height: 32),
            ListTile(title: Text(t('language'), style: const TextStyle(fontSize: 18))),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('English'), selected: t.lang == 'en', onSelected: (_) => app.setLang('en')),
              ChoiceChip(label: const Text('বাংলা'), selected: t.lang == 'bn', onSelected: (_) => app.setLang('bn')),
            ]),
            const Divider(height: 32),
            BigButton(t('disconnect', {'computer': app.computerName}), () async {
              final yes = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  content: Text(t('disconnectConfirm'), style: const TextStyle(fontSize: 17)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('ok'))),
                  ],
                ),
              );
              if (yes == true) {
                await app.disconnect();
                if (context.mounted) Navigator.of(context).pop();
              }
            }, secondary: true),
          ]),
        );
      },
    );
  }
}
