import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web_socket/web_socket.dart';

import 'api/client.dart';
import 'app.dart';
import 'backgrounds/catalog.dart' show BackgroundCatalog;
import 'design/widgets.dart' show fieldNames;
import 'platform/desktop.dart';
import 'platform/window_frame.dart' show windowsUpdate;
import 'platform/windows.dart' show bindBrowserFieldNames;
import 'platform/recovery.dart';
import 'show/web_access.dart';
import 'state/show.dart';

/// Options: --core ws://127.0.0.1:4710/api (the core on this computer by default), --lang en|id,
/// --supervised (started by mypresenter-start: closing the window quits the engine too).
void main(List<String> args) {
  if (kIsWeb) {
    WidgetsFlutterBinding.ensureInitialized();
    bindBrowserFieldNames(() {
      final focus = FocusManager.instance.primaryFocus;
      return focus == null ? null : fieldNames[focus];
    });
    _browser();
    return;
  }
  String? arg(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  WidgetsFlutterBinding.ensureInitialized();
  final core = arg('--core');
  final desktop = core == null ? DesktopCore.installed() : null;
  _operator(Uri.parse(core ?? 'ws://127.0.0.1:4710/api'), desktop: desktop,
    locale: Locale(arg('--lang') ?? 'en'), supervised: desktop != null || args.contains('--supervised'));
}

Widget _localizedBrowser(Widget Function(Locale) build) => ValueListenableBuilder<Locale>(
  valueListenable: browserLocale,
  builder: (_, locale, _) => build(locale),
);

void _browser({bool expired = false}) {
  runApp(_localizedBrowser((locale) => WebAccess(locale: locale, expired: expired, onConnected: (transferred) {
    final uri = Uri.base.resolve('/access/core').replace(scheme: Uri.base.scheme == 'https' ? 'wss' : 'ws');
    _operator(uri, locale: locale, transferred: transferred);
  })));
}

void _operator(Uri uri, {required Locale locale, bool supervised = false, bool transferred = false, DesktopCore? desktop}) {
  late final ShowController show;
  final client = CoreClient(
    uri,
    connector: desktop?.connect ?? WebSocket.connect,
    acceptsSession: desktop?.accepts,
    onSnapshot: (s) => show.onSnapshot(s),
    onEvent: (e) => show.onEvent(e),
    onTelemetry: (t) => show.onTelemetry(t),
    onAccessEnded: kIsWeb ? ({bool expired = false}) {
      EditRecovery.forgetBrowser();
      _browser(expired: expired);
    } : null,
  )..webControlTaken = transferred;
  WidgetsFlutterBinding.ensureInitialized();
  show = ShowController(client, recovery: kIsWeb || supervised ? EditRecovery.open() : null,
    // The Windows supervisor closes this window when persistence finishes.
    onUpdateAccepted: desktop?.updating ?? (supervised && defaultTargetPlatform == TargetPlatform.windows ? windowsUpdate : null));
  client.start();
  Widget app(Locale language) => MpApp(show: show, locale: language, supervised: supervised,
    beforeExitDialog: desktop?.reveal,
    stopCore: desktop == null ? null : () => desktop.stop(client.session));
  runApp(kIsWeb ? _localizedBrowser(app) : app(locale));
  WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(BackgroundCatalog.load()));
}
