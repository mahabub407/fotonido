// Screens. Calm, clear, one main action per screen.
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:photo_manager/photo_manager.dart';

import 'api.dart';
import 'app_state.dart';
import 'background.dart';
import 'engine.dart';
import 'photos.dart';
import 'text.dart';

// ---------- Look ----------

const brand = Color(0xFF0F766E);
const brandDark = Color(0xFF115E59);
const brandSoft = Color(0xFFE6F4F2);
const page = Color(0xFFF5F7F8);
const line = Color(0xFFE3E8EB);
const ink = Color(0xFF0F172A);
const muted = Color(0xFF5B6B73);
const danger = Color(0xFFB42318);
const good = Color(0xFF12B76A);

/// [fontFamily] is only set by tests; phones use their own system font.
ThemeData appTheme({String? fontFamily}) {
  final scheme = ColorScheme.fromSeed(seedColor: brand, primary: brand, onPrimary: Colors.white, surface: Colors.white);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: page,
    fontFamilyFallback: const ['Noto Sans Bengali', 'Noto Sans Arabic', 'Noto Sans Devanagari'],
    appBarTheme: AppBarTheme(
      backgroundColor: page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      foregroundColor: ink,
      titleTextStyle: TextStyle(fontFamily: fontFamily, fontSize: 18, fontWeight: FontWeight.w700, color: ink),
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: ink, height: 1.25, letterSpacing: -0.3),
      titleMedium: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: ink),
      bodyLarge: TextStyle(fontSize: 16, height: 1.45, color: ink),
      bodyMedium: TextStyle(fontSize: 15, height: 1.45, color: muted),
    ),
    dividerTheme: const DividerThemeData(color: line, space: 1, thickness: 1),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? brand : null),
    ),
  );
}

/// The main buttons. Tall, full width, easy to hit.
class BigButton extends StatelessWidget {
  const BigButton(this.label, this.onPressed, {super.key, this.secondary = false, this.icon, this.destructive = false});
  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final bool destructive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = destructive ? danger : (secondary ? ink : Colors.white);
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size.fromHeight(56)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
      textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 17, fontWeight: FontWeight.w600)),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? muted : fg),
      backgroundColor: WidgetStateProperty.resolveWith((s) {
        if (secondary || destructive) return Colors.white;
        return s.contains(WidgetState.disabled) ? const Color(0xFFDCE3E5) : brand;
      }),
      side: secondary || destructive
          ? WidgetStatePropertyAll(BorderSide(color: destructive ? const Color(0xFFF3C4BF) : line))
          : null,
      elevation: const WidgetStatePropertyAll(0),
    );
    final child = Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 10)],
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ]);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: secondary || destructive
          ? OutlinedButton(onPressed: onPressed, style: style, child: child)
          : FilledButton(onPressed: onPressed, style: style, child: child),
    );
  }
}

/// A white rounded box.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: line)),
        child: Padding(padding: padding, child: child),
      );
}

/// A rounded square with an icon, used at the top of a screen.
class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = brand, this.background = brandSoft, this.size = 64});
  final IconData icon;
  final Color color, background;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * 0.28)),
        child: Icon(icon, color: color, size: size * 0.52),
      );
}

/// Progress ring: [value] from 0 to 1, or null for "working".
class Ring extends StatelessWidget {
  const Ring({super.key, required this.value, required this.child});
  final double? value;
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 176,
        height: 176,
        child: Stack(alignment: Alignment.center, children: [
          CustomPaint(size: const Size(176, 176), painter: _RingPainter(value)),
          child,
        ]),
      );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value);
  final double? value;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(7, 7, size.width - 14, size.height - 14);
    final bg = Paint()
      ..color = const Color(0xFFE7EEF0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawArc(r, 0, math.pi * 2, false, bg);
    final v = value;
    if (v != null && v > 0) {
      final fg = Paint()
        ..color = brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(r, -math.pi / 2, math.pi * 2 * v.clamp(0.0, 1.0), false, fg);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}

// ---------- Root ----------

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

PreferredSizeWidget _bar(BuildContext context, AppState app, {bool settings = true}) => AppBar(
      titleSpacing: 20,
      title: Row(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(width: 30, height: 30, color: brand, child: const Icon(Icons.photo_camera_rounded, color: Colors.white, size: 18)),
        ),
        const SizedBox(width: 10),
        const Flexible(child: Text('Fotonido', overflow: TextOverflow.ellipsis)),
      ]),
      actions: [
        if (settings)
          IconButton(
            tooltip: app.t('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsScreen(app: app))),
          ),
        const SizedBox(width: 8),
      ],
    );

// ---------- First time ----------

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final t = app.t;
    final tt = Theme.of(context).textTheme;
    Widget feature(IconData i, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            IconTile(i, size: 36),
            const SizedBox(width: 14),
            Expanded(child: Text(text, style: tt.bodyLarge)),
          ]),
        );
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: brand, shape: BoxShape.circle),
              child: Text(t.n(n), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(text, style: tt.bodyLarge))),
          ]),
        );
    return Scaffold(
      appBar: _bar(context, app),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 12), children: [
              const Align(alignment: AlignmentDirectional.centerStart, child: IconTile(Icons.photo_library_outlined)),
              const SizedBox(height: 18),
              Text(t('welcomeTitle'), style: tt.headlineSmall),
              const SizedBox(height: 14),
              feature(Icons.cloud_off_outlined, t('featNoCloud')),
              feature(Icons.wifi_rounded, t('featWifi')),
              feature(Icons.savings_outlined, t('featFree')),
              const SizedBox(height: 16),
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('howToStart'), style: tt.titleMedium),
                  const SizedBox(height: 6),
                  step(1, t('step1')),
                  step(2, t('step2')),
                ]),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: BigButton(t('scanQr'), () => _scan(context), icon: Icons.qr_code_scanner_rounded),
          ),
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
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(t('scanTitle'), style: const TextStyle(color: Colors.white, fontSize: 17)),
      ),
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
                Text(t('cameraDenied'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 17)),
                const SizedBox(height: 16),
                BigButton(t('openSettings'), () => PhotoManager.openSetting()),
              ]),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(24)),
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
              child: Text(_hint, style: const TextStyle(color: Colors.white, fontSize: 16), textAlign: TextAlign.center),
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
      TextEditingController(text: widget.app.t(Platform.isIOS ? 'defaultIphone' : 'defaultAndroid'));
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
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: _bar(context, widget.app, settings: false),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 20), children: [
          const Align(alignment: AlignmentDirectional.centerStart, child: IconTile(Icons.smartphone_rounded)),
          const SizedBox(height: 18),
          Text(t('connectTitle'), style: tt.headlineSmall),
          const SizedBox(height: 8),
          Text(t('connectBody', {'computer': widget.code.computerName}), style: tt.bodyMedium),
          const SizedBox(height: 22),
          Text(t('phoneName'), style: tt.titleMedium?.copyWith(fontSize: 15)),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            maxLength: 40,
            style: const TextStyle(fontSize: 17),
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              counterText: '',
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFCFD8DC))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: brand, width: 2)),
            ),
          ),
          const SizedBox(height: 14),
          Text(t('needPhotos'), style: tt.bodyMedium),
          const SizedBox(height: 14),
          BigButton(_busy ? t('connecting') : t('connect'), _busy ? null : _connect),
          if (_error.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error, style: const TextStyle(color: danger, fontSize: 15))),
        ]),
      ),
    );
  }
}

// ---------- Every day ----------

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
    final tt = Theme.of(context).textTheme;
    final p = app.progress;
    final total = app.total;
    final running = app.running && p != null;
    final everything = total > 0 && app.safe >= total && !app.running;

    double? ringValue;
    Widget ringCenter;
    String headline;
    String sub = '';
    if (running && p.stage == Stage.sending && p.bytesToSend > 0) {
      ringValue = (p.bytesSent / p.bytesToSend).clamp(0.0, 1.0);
      ringCenter = Text('${t.n((ringValue * 100).round())}%', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: ink, letterSpacing: -0.5));
      headline = t('backingUp');
      sub = t('copying', {'n': t.n(math.min(p.sent + 1, p.toSend)), 'total': t.n(p.toSend)});
    } else if (running) {
      ringValue = null;
      ringCenter = const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(strokeWidth: 3));
      headline = t('checking');
    } else if (everything) {
      ringValue = 1;
      ringCenter = const Icon(Icons.check_rounded, size: 64, color: brand);
      headline = t('allBackedUp');
      sub = '${t.n(total)} ${t('photosAndVideos')}';
    } else {
      ringValue = total > 0 ? app.safe / total : 0;
      ringCenter = const Icon(Icons.cloud_upload_outlined, size: 52, color: brand);
      headline = total > 0 ? t('backedUpOf', {'safe': t.n(app.safe), 'total': t.n(total)}) : t('backUpNow');
      if (total > 0) sub = t('photosAndVideos');
    }

    final auto = Platform.isIOS ? t('autoIos') : (app.settings.chargingOnly ? t('autoWifiCharging') : t('autoWifi'));

    return Scaffold(
      appBar: _bar(context, app),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 24), children: [
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: app.problem.isEmpty ? good : const Color(0xFFF79009), shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Expanded(child: Text(t('connectedTo', {'computer': app.computerName}), style: tt.titleMedium, overflow: TextOverflow.ellipsis)),
              const Icon(Icons.computer_rounded, color: muted, size: 22),
            ]),
          ),
          if (_hasAccess == false) ...[
            const SizedBox(height: 16),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('photosDenied'), style: tt.bodyLarge),
                const SizedBox(height: 8),
                BigButton(t('allowPhotos'), () async {
                  final ok = await PhoneLibrary.askPermission();
                  if (!ok) await PhotoManager.openSetting();
                  _checkAccess(startBackup: true);
                }),
              ]),
            ),
          ] else ...[
            const SizedBox(height: 24),
            Center(child: Ring(value: ringValue, child: ringCenter)),
            const SizedBox(height: 18),
            Text(headline, textAlign: TextAlign.center, style: tt.headlineSmall),
            if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(sub, textAlign: TextAlign.center, style: tt.bodyMedium)),
            if (running && p.current.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(p.current, textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(fontSize: 13), overflow: TextOverflow.ellipsis),
              ),
            const SizedBox(height: 18),
          ],
          if (app.problem.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFEF3F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFECDCA))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.error_outline_rounded, color: danger, size: 22),
                const SizedBox(width: 10),
                Expanded(child: Text(app.problem, style: const TextStyle(fontSize: 15, color: Color(0xFF912018), height: 1.4))),
              ]),
            ),
          if (running)
            BigButton(t('stop'), app.stop, secondary: true)
          else
            BigButton(t('backUpNow'), _hasAccess == true ? app.backupNow : null, icon: Icons.backup_outlined),
          const SizedBox(height: 14),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              _InfoRow(icon: Icons.history_rounded, label: t('lastBackup'), value: t.ago(app.settings.lastRun)),
              const Divider(indent: 52),
              _InfoRow(icon: Icons.autorenew_rounded, label: t('autoBackup'), value: auto),
            ]),
          ),
          const SizedBox(height: 12),
          Panel(
            padding: EdgeInsets.zero,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              leading: const IconTile(Icons.cleaning_services_outlined, size: 40),
              title: Text(t('freeUp'), style: tt.titleMedium),
              subtitle: Text(t('freeUpBody', {'days': t.n(app.settings.keepDays)}), style: tt.bodyMedium?.copyWith(fontSize: 14)),
              trailing: const Icon(Icons.chevron_right_rounded, color: muted),
              enabled: !app.running && _hasAccess == true,
              onTap: () => _freeUp(context),
            ),
          ),
          if (_limited) Padding(padding: const EdgeInsets.only(top: 12), child: Text(t('limited'), textAlign: TextAlign.center, style: tt.bodyMedium)),
          if (Platform.isIOS) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('cloudSkipped'), textAlign: TextAlign.center, style: tt.bodyMedium?.copyWith(fontSize: 13))),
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
      _message(context, t('freeNone', {'days': t.n(app.settings.keepDays)}));
      return;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(t('freeUp')),
        content: Text(
            '${t('freeOffer', {'size': t.size(bytes), 'n': t.n(list.length), 'days': t.n(app.settings.keepDays), 'computer': app.computerName})}\n\n${t('freeConfirm')}',
            style: const TextStyle(fontSize: 16, height: 1.4)),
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
    _message(context, '${t('freeDone', {'n': t.n(n)})}${Platform.isAndroid && n > 0 ? '\n\n${t('freeTrash')}' : ''}');
  }

  void _message(BuildContext context, String text) {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        content: Text(text, style: const TextStyle(fontSize: 16, height: 1.4)),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(widget.app.t('ok')))],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(children: [
          Icon(icon, color: muted, size: 22),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 15, color: ink))),
          const SizedBox(width: 8),
          Flexible(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontSize: 15, color: muted))),
        ]),
      );
}

// ---------- Settings ----------

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final t = app.t;
        final tt = Theme.of(context).textTheme;
        Widget section(String title) => Padding(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
              child: Text(title.toUpperCase(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: muted, letterSpacing: 0.6)),
            );
        final langName = app.settings.lang.isEmpty
            ? t('systemDefault')
            : T.languages.firstWhere((l) => l.code == app.settings.lang, orElse: () => T.languages.first).name;
        return Scaffold(
          appBar: AppBar(title: Text(t('settings'))),
          body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            section(t('secBackup')),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(children: [
                SwitchListTile(
                  value: app.settings.chargingOnly,
                  onChanged: app.setChargingOnly,
                  title: Text(t('chargingOnly'), style: tt.bodyLarge),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('keepOnPhone'), style: tt.bodyLarge),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final d in [7, 30, 90, 365])
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(t('keepDays', {'days': t.n(d)})),
                          selected: app.settings.keepDays == d,
                          selectedColor: brandSoft,
                          side: BorderSide(color: app.settings.keepDays == d ? brand : line),
                          onSelected: (_) => app.setKeepDays(d),
                        ),
                    ]),
                  ]),
                ),
              ]),
            ),
            section(t('language')),
            Panel(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.translate_rounded, color: muted),
                title: Text(t('language'), style: tt.bodyLarge),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(langName, style: tt.bodyMedium),
                  const Icon(Icons.chevron_right_rounded, color: muted),
                ]),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => LanguageScreen(app: app))),
              ),
            ),
            section(t('secComputer')),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.computer_rounded, color: muted),
                  title: Text(app.computerName, style: tt.bodyLarge),
                  subtitle: Text(app.settings.computer?.host ?? '', style: tt.bodyMedium?.copyWith(fontSize: 13)),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.link_off_rounded, color: danger),
                  title: Text(t('disconnect'), style: const TextStyle(color: danger, fontSize: 16)),
                  onTap: () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        content: Text(t('disconnectConfirm'), style: const TextStyle(fontSize: 16)),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t('cancel'))),
                          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(t('disconnect'))),
                        ],
                      ),
                    );
                    if (yes == true) {
                      await app.disconnect();
                      if (context.mounted) Navigator.of(context).pop();
                    }
                  },
                ),
              ]),
            ),
            section(t('secAbout')),
            Panel(
              padding: EdgeInsets.zero,
              child: Column(children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined, color: muted),
                  title: Text(t('privacyPolicy'), style: tt.bodyLarge),
                  trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => LegalScreen(title: t('privacyPolicy'), asset: 'assets/legal/PRIVACY.md', note: app.t.lang == 'en' ? null : t('englishApplies')))),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.gavel_rounded, color: muted),
                  title: Text(t('termsOfUse'), style: tt.bodyLarge),
                  trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => LegalScreen(title: t('termsOfUse'), asset: 'assets/legal/TERMS.md', note: app.t.lang == 'en' ? null : t('englishApplies')))),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.description_outlined, color: muted),
                  title: Text(t('licenses'), style: tt.bodyLarge),
                  trailing: const Icon(Icons.chevron_right_rounded, color: muted),
                  onTap: () => showLicensePage(context: context, applicationName: 'Fotonido', applicationVersion: appVersion),
                ),
                const Divider(),
                ListTile(title: Text(t('version'), style: tt.bodyLarge), trailing: Text(appVersion, style: tt.bodyMedium)),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// The app's version. Keep it the same as `version:` in pubspec.yaml.
const appVersion = '1.0.0';

/// Shows the privacy policy or the terms, bundled with the app so they work offline.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.title, required this.asset, this.note});
  final String title;
  final String asset;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: FutureBuilder<String>(
        future: DefaultAssetBundle.of(context).loadString(asset),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final blocks = <Widget>[
            if (note != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(note!, style: tt.bodyMedium)),
          ];
          for (final para in snap.data!.split(RegExp(r'\n\s*\n'))) {
            final p = para.trim().replaceAll('\n', ' ').replaceAll('**', '');
            if (p.isEmpty) continue;
            if (p.startsWith('# ')) continue; // the screen title already says it
            if (p.startsWith('## ') || p.startsWith('### ')) {
              blocks.add(Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 6),
                child: Text(p.replaceFirst(RegExp(r'^#+ '), ''), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ));
            } else if (p.startsWith('- ')) {
              for (final item in p.split(RegExp(r' (?=- )'))) {
                blocks.add(Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('•  ${item.substring(2)}', style: tt.bodyMedium),
                ));
              }
            } else {
              blocks.add(Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(p, style: tt.bodyMedium)));
            }
          }
          return SafeArea(
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: blocks),
          );
        },
      ),
    );
  }
}

class LanguageScreen extends StatefulWidget {
  const LanguageScreen({super.key, required this.app});
  final AppState app;
  @override
  State<LanguageScreen> createState() => _LanguageScreenState();
}

class _LanguageScreenState extends State<LanguageScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final t = app.t;
    final q = _q.toLowerCase();
    final list = T.languages.where((l) => q.isEmpty || l.name.toLowerCase().contains(q) || l.english.toLowerCase().contains(q)).toList();
    Widget tile(String code, String title, String sub) => ListTile(
          title: Text(title, style: const TextStyle(fontSize: 16, color: ink)),
          subtitle: sub.isEmpty ? null : Text(sub, style: const TextStyle(fontSize: 13, color: muted)),
          trailing: app.settings.lang == code ? const Icon(Icons.check_rounded, color: brand) : null,
          onTap: () async {
            await app.setLang(code);
            if (context.mounted) Navigator.of(context).pop();
          },
        );
    return Scaffold(
      appBar: AppBar(title: Text(t('language'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
              hintText: t('searchLanguages'),
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
            ),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            Panel(
              padding: EdgeInsets.zero,
              child: Column(children: [
                if (q.isEmpty) ...[tile('', t('systemDefault'), ''), const Divider()],
                for (var i = 0; i < list.length; i++) ...[
                  tile(list[i].code, list[i].name, list[i].code == 'en' ? '' : list[i].english),
                  if (i < list.length - 1) const Divider(),
                ],
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}
