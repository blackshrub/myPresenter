import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';

/// AppKit draws the standard window controls over the leading edge of the
/// shared toolbar. A browser always owns its own window frame.
bool get macDesktop => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;
double get windowControlsWidth => macDesktop ? 86 : 0;

Future<void> openLoginItems() => const MethodChannel('mypresenter/desktop').invokeMethod('loginItems');

/// The foreground app and the backup agent are independent login items.
Future<String?> loginStatus([bool? enabled]) =>
    const MethodChannel('mypresenter/desktop').invokeMethod<String>('startup', enabled);

/// Windows releases the executable before Velopack moves the package.
/// The supervisor closes this window after the core finishes its backup.
Future<void> windowsUpdate() async {
  const channel = MethodChannel('mypresenter/desktop');
  await channel.invokeMethod<void>('updating', true).onError((_, _) {});
  await Future<void>.delayed(const Duration(seconds: 45));
  await channel.invokeMethod<void>('updating', false).onError((_, _) {});
}

/// Keep menu commands in the same action handlers as the toolbar. AppKit
/// owns the menu bar and the standard editing and window commands.
const _menu = MethodChannel('mypresenter/menu');

void bindWindowMenu(S s, {required VoidCallback settings, required VoidCallback search, required VoidCallback help}) {
  if (!macDesktop) return;
  _menu.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'settings': settings();
      case 'search': search();
      case 'help': help();
    }
  });
  _menu.invokeMethod<void>('labels', {
    'settings': '${s.settings}…', 'search': '${s.searchEverywhere}…', 'help': s.helpTitle,
  }).ignore();
}

void unbindWindowMenu() {
  if (macDesktop) _menu.setMethodCallHandler(null);
}

/// Preserve larger framework settings when the embedder already supplies them.
class WindowPreferences extends StatefulWidget {
  const WindowPreferences({super.key, required this.child});
  final Widget child;

  @override
  State<WindowPreferences> createState() => _WindowPreferencesState();
}

class _WindowPreferencesState extends State<WindowPreferences> {
  static const _channel = MethodChannel('mypresenter/appearance');
  double _scale = 1;
  bool _reduce = false, _contrast = false, _glass = false;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async => _apply(call.arguments));
    _channel.invokeMethod<Object>('current').then(_apply).ignore();
  }

  void _apply(Object? values) {
    if (!mounted || values is! Map) return;
    final scale = (values['scale'] as num).toDouble().clamp(1.0, 2.25);
    final reduce = values['reduce'] == true, contrast = values['contrast'] == true;
    final glass = values['glass'] == true;
    if (_scale == scale && _reduce == reduce && _contrast == contrast && _glass == glass) return;
    setState(() {
      _scale = scale;
      _reduce = reduce;
      _contrast = contrast;
      _glass = glass;
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return MediaQuery(data: mq.copyWith(
      textScaler: _scale * 14 > mq.textScaler.scale(14) ? TextScaler.linear(_scale) : mq.textScaler,
      highContrast: _contrast || mq.highContrast,
      disableAnimations: _reduce || mq.disableAnimations,
    ), child: _Materials(glass: _glass && !mq.highContrast, child: widget.child));
  }
}

class _Materials extends InheritedWidget {
  const _Materials({required this.glass, required super.child});
  final bool glass;
  @override
  bool updateShouldNotify(_Materials oldWidget) => oldWidget.glass != glass;
}

/// A single native background under the shared mode control. The common
/// opaque surface also covers older Macs and Reduce Transparency.
Widget toolbarMaterial(BuildContext context, {required Widget child, required BoxDecoration fallback}) {
  if (!macDesktop || MediaQuery.highContrastOf(context) ||
      context.dependOnInheritedWidgetOfExactType<_Materials>()?.glass != true) {
    return DecoratedBox(decoration: fallback, child: child);
  }
  return Stack(fit: StackFit.expand, children: [
    const ExcludeSemantics(child: ExcludeFocus(child: IgnorePointer(child: AppKitView(
      viewType: 'mypresenter/toolbarGlass', hitTestBehavior: PlatformViewHitTestBehavior.transparent,
    )))),
    child,
  ]);
}

/// Put this behind the controls. Only empty space starts a window drag.
class WindowDragArea extends StatelessWidget {
  const WindowDragArea({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!macDesktop) return child;
    return Stack(fit: StackFit.expand, children: [
      Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (event.buttons == 1) const MethodChannel('mypresenter/desktop').invokeMethod<void>('drag').ignore();
        },
      ),
      child,
    ]);
  }
}
