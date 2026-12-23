import 'dart:convert';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;

import '../api/browser_session.dart';
import '../platform/recovery.dart';
import '../design/logo.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show browserLanguage, saveBrowserLanguage;

/// The browser's preference is separate from the operator language on the booth PC.
final browserLocale = ValueNotifier(Locale(browserLanguage()));

class BrowserLanguagePicker extends StatelessWidget {
  const BrowserLanguagePicker({super.key, this.onSelected});
  final VoidCallback? onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    label: S.of(context).setLanguage,
    container: true,
    child: Segmented<String>(
      values: const [('en', 'English'), ('id', 'Bahasa Indonesia')],
      selected: Localizations.localeOf(context).languageCode,
      onSelect: (language) {
        onSelected?.call();
        browserLocale.value = Locale(language);
        saveBrowserLanguage(language);
      },
    ),
  );
}

/// The browser exchanges booth credentials for a same-origin session before opening the operator UI.
class WebAccess extends StatelessWidget {
  const WebAccess({super.key, required this.locale, required this.onConnected, this.expired = false});
  final Locale locale;
  final ValueChanged<bool> onConnected;
  final bool expired;

  @override
  Widget build(BuildContext context) => WidgetsApp(
    title: 'myPresenter',
    color: MpColor.bgBase,
    debugShowCheckedModeBanner: false,
    locale: locale,
    supportedLocales: S.supportedLocales,
    localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
    builder: (context, _) {
      final media = MediaQuery.of(context);
      final theme = MpTheme(
        textScale: media.textScaler.scale(14) / 14,
        reducedMotion: media.disableAnimations,
        highContrast: media.highContrast,
        child: const SizedBox.shrink(),
      );
      return MpTheme(
        textScale: theme.textScale,
        reducedMotion: theme.reducedMotion,
        highContrast: theme.highContrast,
        child: ColoredBox(
          color: theme.c.bgBase,
          child: DefaultTextStyle(
            style: theme.body,
            child: _BoothForm(onConnected: onConnected, expired: expired),
          ),
        ),
      );
    },
  );
}

class _BoothForm extends StatefulWidget {
  const _BoothForm({required this.onConnected, required this.expired});
  final ValueChanged<bool> onConnected;
  final bool expired;

  @override
  State<_BoothForm> createState() => _BoothFormState();
}

class _BoothFormState extends State<_BoothForm> {
  final _id = TextEditingController();
  final _code = TextEditingController();
  final _idFocus = FocusNode();
  final _codeFocus = FocusNode();
  int? _error;
  bool _busy = false;
  bool _checking = true;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    while (mounted) {
      final session = await resumeBrowser();
      if (!mounted) return;
      if (session == null) {
        if (!_retrying) setState(() => _retrying = true);
        await Future<void>.delayed(const Duration(seconds: 3));
        continue;
      }
      if (session.authenticated) {
        widget.onConnected(session.transferred);
      } else {
        EditRecovery.forgetBrowser();
        setState(() => _checking = false);
        if (MediaQuery.sizeOf(context).width >= 640) _idFocus.requestFocus();
      }
      return;
    }
  }

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _connect() async {
    final id = _id.text.trim(), code = _code.text.trim();
    if (_busy) return;
    if (id.isEmpty || code.isEmpty) {
      (id.isEmpty ? _idFocus : _codeFocus).requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await http
          .post(
            Uri.base.resolve('/access/session'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'accessId': id, 'passcode': code}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (response.statusCode == 204) {
        _code.clear();
        EditRecovery.forgetBrowser();
        widget.onConnected(false);
        return;
      }
      _error = response.statusCode;
    } on Exception {
      _error = 0;
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_error == 401 || _error == 403) {
          _codeFocus.requestFocus();
          _code.selection = TextSelection(baseOffset: 0, extentOffset: _code.text.length);
        }
      }
    }
  }

  @override
  void dispose() {
    _id.dispose();
    _code.dispose();
    _idFocus.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    if (_checking) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(label: s.webAccessConnecting, child: const AccessLogo()),
        if (_retrying) ...[
          const SizedBox(height: MpSpace.s2),
          Semantics(liveRegion: true, child: Text(s.webAccessRetry, style: t.body, textAlign: TextAlign.center)),
        ],
      ]));
    }
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 400 ? MpSpace.s1 : MpSpace.s4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 424),
            child: Container(
              decoration: BoxDecoration(
                color: t.c.bgPanel,
                borderRadius: BorderRadius.circular(MpRadius.overlay),
                border: Border.all(color: t.c.stroke),
                boxShadow: MpShadow.flyout,
              ),
              padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 400 ? MpSpace.s3 : MpSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AccessLogo(),
                  const SizedBox(height: MpSpace.s4),
                  Semantics(header: true, child: Text(s.webAccessTitle, style: t.title)),
                  const SizedBox(height: MpSpace.s0),
                  Semantics(liveRegion: widget.expired,
                    child: Text(widget.expired ? s.webAccessExpired : s.webAccessHint, style: t.body)),
                  const SizedBox(height: MpSpace.s4),
                  Text(s.webAccessId, style: t.label),
                  const SizedBox(height: MpSpace.s0),
                  MpTextField(
                    controller: _id,
                    focusNode: _idFocus,
                    name: s.webAccessId,
                    readOnly: _busy,
                    onChanged: _clearError,
                    disableAutofill: true,
                    large: true,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _codeFocus.requestFocus(),
                  ),
                  const SizedBox(height: MpSpace.s2),
                  Text(s.webAccessPasscode, style: t.label),
                  const SizedBox(height: MpSpace.s0),
                  MpTextField(
                    controller: _code,
                    focusNode: _codeFocus,
                    name: s.webAccessPasscode,
                    readOnly: _busy,
                    onChanged: _clearError,
                    disableAutofill: true,
                    large: true,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _connect(),
                  ),
                  if (_error case final status?) ...[
                    const SizedBox(height: MpSpace.s2),
                    Semantics(liveRegion: true, child: Text(switch (status) {
                      401 || 403 => s.webAccessRefused,
                      409 => s.webControlUnavailable,
                      429 => s.webAccessWait,
                      _ => s.webAccessUnavailable,
                    }, style: t.body.copyWith(color: t.c.warn))),
                  ],
                  const SizedBox(height: MpSpace.s4),
                  ListenableBuilder(
                    listenable: Listenable.merge([_id, _code]),
                    builder: (context, _) {
                      final enabled = !_busy && _id.text.trim().isNotEmpty && _code.text.trim().isNotEmpty;
                      return ExcludeFocus(excluding: !enabled, child: MpButton(
                        label: _busy ? s.webAccessConnecting : s.webAccessAction,
                        tooltip: _busy ? s.webAccessConnectingTip : s.webAccessConnectTip,
                        kind: ButtonKind.primary,
                        large: true,
                        strong: true,
                        onPressed: enabled ? _connect : null,
                      ));
                    },
                  ),
                  const SizedBox(height: MpSpace.s3),
                  const BrowserLanguagePicker(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
