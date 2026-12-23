import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'api/client.dart' show CoreClient;
import 'design/dialog.dart';
import 'design/layout.dart';
import 'design/logo.dart' show UpdateSurface;
import 'design/theme.dart';
import 'l10n/strings.dart';
import 'platform/windows.dart';
import 'platform/window_frame.dart';
import 'settings/setup.dart';
import 'show/show_screen.dart';
import 'state/show.dart';

/// The operator UI on Flutter's widgets layer (design system A: no Material, no Cupertino).
class MpApp extends StatefulWidget {
  const MpApp({
    super.key,
    required this.show,
    this.locale = const Locale('en'),
    this.animationsOff = windowsAnimationsOff,
    this.supervised = false,
    this.stopCore,
    this.beforeExitDialog,
  });
  final ShowController show;

  /// Started by the installed program's supervisor: closing this window quits the engine and its
  /// outputs too, so the window asks first while something is on air (owner decision 10).
  final bool supervised;
  final Future<bool> Function()? stopCore;
  final Future<void> Function()? beforeExitDialog;

  /// English by default (owner); Indonesian is complete.
  final Locale locale;

  /// Reads Windows "Animation effects"; replaceable in tests.
  final bool Function() animationsOff;

  @override
  State<MpApp> createState() => _MpAppState();
}

class _MpAppState extends State<MpApp> with WidgetsBindingObserver {
  late bool _reduced = widget.animationsOff();

  /// This computer's settings; the operator's language there overrides [MpApp.locale].
  late final _setup = SetupController(widget.show);
  Timer? _poll;
  final _overlay = GlobalKey<OverlayState>();
  final _workspace = GlobalKey();
  final _horizontal = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Windows sends no Flutter event when "Animation effects" changes; reading it costs microseconds.
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void dispose() {
    widget.show.recovery?.dispose();
    _horizontal.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _setup.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) widget.show.recovery?.flush();
    _check();
  }

  Future<AppExitResponse>? _exit;

  /// Windows WM_CLOSE and macOS Quit share the same on-air confirmation.
  @override
  Future<AppExitResponse> didRequestAppExit() => _exit ??= _requestExit().whenComplete(() => _exit = null);

  Future<AppExitResponse> _requestExit() async {
    if (widget.show.installingUpdate.value != null) return AppExitResponse.exit;
    await widget.show.recovery?.finish();
    if (!mounted) return AppExitResponse.exit;
    final overlay = _overlay.currentState;
    if (widget.supervised && (serviceOn(widget.show.air.value) || widget.stopCore != null && !widget.show.boothConnected)) {
      await widget.beforeExitDialog?.call();
      if (!mounted || overlay == null || !overlay.mounted) return AppExitResponse.cancel;
      final s = S.of(overlay.context);
      final screens = widget.show.lib.value.screens.map((x) => x.name).join(', ');
      final live = widget.show.air.value.sessionLive;
      final close = await confirm(
        overlay,
        title: s.closeTitle,
        body: live ? s.closeLiveBody : s.closeBody(screens),
        keep: s.keepRunning,
        act: live ? s.closeLiveNow : s.closeAndStop, destructive: true,
        cancelOnChange: live ? widget.show.air : null,
      );
      if (!close) return AppExitResponse.cancel;
    }
    return await widget.stopCore?.call() == false ? AppExitResponse.cancel : AppExitResponse.exit;
  }

  void _check() {
    final r = widget.animationsOff();
    if (r != _reduced) setState(() => _reduced = r);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
    valueListenable: _setup.language,
    builder: (context, language, _) => _app(kIsWeb || language == null ? widget.locale : Locale(language)),
  );

  Widget _show(BuildContext context) {
    final screen = ShowScreen(key: _workspace, show: widget.show, setup: _setup);
    if (MediaQuery.sizeOf(context).width >= minWorkspaceWidth) return screen;
    // Pan the workspace, keeping menus and tooltips inside the visible
    // window. Retain the editor and focus when crossing this breakpoint.
    final mq = MediaQuery.of(context);
    const track = 6.0;
    final size = Size(minWorkspaceWidth, (mq.size.height - track).clamp(0.0, mq.size.height));
    return RawScrollbar(
      controller: _horizontal, thumbVisibility: true, thickness: track,
      thumbColor: MpTheme.of(context).c.text3, radius: const Radius.circular(3),
      child: SingleChildScrollView(
        controller: _horizontal, scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: track),
        child: SizedBox.fromSize(size: size, child: MediaQuery(data: mq.copyWith(size: size), child: screen)),
      ),
    );
  }

  Widget _app(Locale locale) {
    setDateLanguage(locale.languageCode);
    return WidgetsApp(
      title: 'myPresenter',
      debugShowCheckedModeBanner: false,
      color: MpColor.bgBase,
      locale: locale,
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      supportedLocales: S.supportedLocales,
      builder: (context, _) => macDesktop ? WindowPreferences(child: Builder(builder: _themed)) : _themed(context),
    );
  }

  Widget _themed(BuildContext context) {
    if (widget.show.core case CoreClient client) client.saveFailedText = S.of(context).editSaveFailed;
    final system = MediaQuery.of(context);
    return ValueListenableBuilder(
      valueListenable: _setup.appearance,
      builder: (context, prefs, _) {
        // Operator preferences may raise accessibility settings, never lower the OS minimum.
        final scale = prefs.percent / 100;
        final mq = system.copyWith(
          textScaler: system.textScaler.scale(14) < 14 * scale ? TextScaler.linear(scale) : system.textScaler,
          highContrast: system.highContrast || prefs.contrast,
          disableAnimations: _reduced || system.disableAnimations || prefs.reduce,
        );
        return MediaQuery(data: mq, child: _operator(context, mq));
      },
    );
  }

  Widget _operator(BuildContext context, MediaQueryData mq) {
    final theme = MpTheme(
      textScale: mq.textScaler.scale(14) / 14,
      reducedMotion: mq.disableAnimations,
      highContrast: mq.highContrast,
      child: const SizedBox.shrink(),
    );
    return MpTheme(
      textScale: theme.textScale,
      reducedMotion: theme.reducedMotion,
      highContrast: theme.highContrast,
      child: DefaultTextStyle(
        style: theme.body,
        child: ValueListenableBuilder<String?>(
          valueListenable: widget.show.installingUpdate,
          builder: (context, version, _) => version == null
              // Windows open in the inner one. Menus and tooltips use the outer one, so they lie above every window.
              ? Overlay(initialEntries: [OverlayEntry(builder: (_) => Overlay(key: _overlay, initialEntries: [OverlayEntry(builder: _show)]))])
              : UpdateSurface(version: version, label: S.of(context).installingUpdate),
        ),
      ),
    );
  }
}
