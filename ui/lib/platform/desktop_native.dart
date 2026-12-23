import 'dart:async';
import 'dart:convert';
import 'dart:io' hide WebSocket;
import 'dart:ui' show AppExitType;

import 'package:flutter/services.dart';
import 'package:web_socket/web_socket.dart' show WebSocket;

import 'desktop.dart';
import 'profile.dart';

const _channel = MethodChannel('mypresenter/desktop');

DesktopCore? installed() {
  if (!Platform.isMacOS) return null;
  final contents = File(Platform.resolvedExecutable).parent.parent;
  return LocalCore(boothFolder!, contents.path);
}

class LocalCore implements DesktopCore {
  LocalCore(this.folder, this.contents) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'screen') {
        _screen = call.arguments as int;
        await _protectOperator();
      }
    });
  }

  final String folder, contents;
  String? _expected;
  int? _screen;
  bool? _sync;
  bool _stopping = false;
  DateTime? _lastStart, _lastRetake;

  Future<String> _ask(String command) async {
    const timeout = Duration(seconds: 2);
    final address = InternetAddress('$folder/core.sock', type: InternetAddressType.unix);
    final socket = await Socket.connect(address, 0, timeout: timeout);
    try {
      socket.writeln(command);
      await socket.flush();
      return await socket.cast<List<int>>().transform(utf8.decoder).transform(const LineSplitter()).first.timeout(timeout);
    } finally {
      socket.destroy();
    }
  }

  Future<void> _protectOperator() async {
    if (_screen == null || _expected == null) return;
    try {
      await _ask('operator $_expected $_screen');
    } on Object {
      // Every reconnect sends the current screen again.
    }
  }

  Future<void> _launch() async {
    if (_stopping || (_lastStart != null && DateTime.now().difference(_lastStart!) < const Duration(seconds: 5))) return;
    // The core that this window started has ended without a clean exit: its last slide goes on air
    // again, at most once a minute (as core/src/bin/mypresenter-start.rs does on Windows).
    final now = DateTime.now(), crashed = _expected == null ? null : _lastStart;
    final retake = _lastRetake != null && now.difference(_lastRetake!) < const Duration(minutes: 1) ? null : crashed;
    if (retake != null) _lastRetake = now;
    _lastStart = now;
    final test = Platform.environment.containsKey('MYPRESENTER_TEST_PROFILE');
    _sync ??= await _channel.invokeMethod<bool>('sync') ?? false;
    if (_stopping) return;
    final outputs = !test || Platform.environment['MYPRESENTER_TEST_OUTPUTS'] == '1';
    await Process.start(
      '$contents/Helpers/mypresenter-core',
      [
        '--desktop', '--seconds', '0', '--system-fonts',
        if (_screen != null) ...['--operator-screen', '$_screen'],
        if (retake != null) ...['--take-again', '${retake.millisecondsSinceEpoch}'],
        if (outputs) '--displays',
        if (test) ...['--api', '127.0.0.1:0'],
        if (!outputs) ...['--audio-device', 'none'],
      ],
      workingDirectory: '$contents/Resources',
      mode: ProcessStartMode.detached,
      environment: {
        'WGPU_BACKEND': 'metal',
        'MP_BOOTH_SYNC': _sync! ? '1' : '0',
        if (test) ...{'HOME': folder, 'ANTHROPIC_API_KEY': '', 'OBS_WEBSOCKET_PASSWORD': ''},
      },
    );
  }

  @override
  Future<WebSocket> connect(Uri uri) async {
    if (_stopping) throw StateError('Stopping');
    _screen ??= await _channel.invokeMethod<int>('screen');
    String endpoint;
    try {
      endpoint = await _ask('endpoint');
    } on SocketException {
      await _launch();
      rethrow; // CoreClient owns the retry/backoff clock.
    }
    final fields = endpoint.split(' ');
    if (fields.length != 2 || _stopping) throw StateError('Booth unavailable');
    _expected = fields.last;
    await _protectOperator();
    return WebSocket.connect(uri.replace(host: '127.0.0.1', port: int.parse(fields.first)));
  }

  @override
  bool accepts(String session) => session.isNotEmpty && session == _expected;

  @override
  Future<void> reveal() => _channel.invokeMethod<void>('show');

  @override
  Future<void> updating() async {
    // Keep the Flutter progress surface alive during the atomic swap. Only
    // UpdateMac can reopen the app. Never spawn a second core from this UI.
    _stopping = true;
    final session = _expected;
    await _channel.invokeMethod<void>('updating').onError((_, _) {});
    final elapsed = Stopwatch()..start();
    while (elapsed.elapsed < const Duration(seconds: 45)) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      try {
        final endpoint = (await _ask('endpoint')).split(' ');
        if (endpoint.length == 2 && endpoint.last.isNotEmpty && endpoint.last != session) break;
      } on Exception {
        // The old socket is removed before the new core binds it.
      }
    }
    await ServicesBinding.instance.exitApplication(AppExitType.required);
  }

  @override
  Future<bool> stop(String session) async {
    _stopping = true;
    try {
      // A stale or not-yet-synced UI must never stop another session.
      if (!accepts(session)) return true;
      if (await _ask('stop $session') == 'stopping') return true;
    } on SocketException {
      // Already stopped. A replacement has a different session.
      return true;
    } on TimeoutException {
      // Stay open and let the operator retry.
    }
    _stopping = false;
    return false;
  }
}
