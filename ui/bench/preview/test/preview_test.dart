// Per-frame cost in the UI of three ways to get output previews, 4 previews of 640x360:
//   raw RGBA over a WebSocket on this computer, then decodeImageFromPixels (option b, raw);
//   JPEG over a WebSocket, then instantiateImageCodec (option b, JPEG);
//   (option a, shared memory + external texture, needs no Dart per frame: a Windows plugin hands the
//    pixels to the engine, which uploads them; that path cannot run here.)
// Inputs come from the core-side bench: PREVIEW_DIR=<dir with preview.rgba and preview.jpg>.
// Run: flutter test bench/preview (debug JIT; the decoders themselves are native code).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const w = 640, h = 360, previews = 4, frames = 300;

double cpuMs() {
  final f = File('/proc/self/stat').readAsStringSync().split(')').last.trim().split(' ');
  return (int.parse(f[11]) + int.parse(f[12])) * 10.0;
}

Future<ui.Image> fromPixels(Uint8List px) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}

Future<ui.Image> fromJpeg(Uint8List jpg) async => (await (await ui.instantiateImageCodec(jpg)).getNextFrame()).image;

Future<String> run(String name, Uint8List payload, Future<ui.Image> Function(Uint8List) decode) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  // A port watcher on the build server (moshi-hook) sends GET / to each new port; the transformer answers it with 400.
  server.transform(WebSocketTransformer()).handleError((_) {}, test: (e) => e is WebSocketException).listen((ws) async {
    final period = Duration(microseconds: 1001000000 ~/ 30000);
    final start = DateTime.now();
    for (var i = 0; i < frames; i++) {
      for (var p = 0; p < previews; p++) {
        ws.add(payload);
      }
      final due = start.add(period * (i + 1));
      final wait = due.difference(DateTime.now());
      if (wait > Duration.zero) await Future.delayed(wait);
    }
    await ws.close();
  }, onError: (_) {}); // a late upgrade attempt after close
  final ws = await WebSocket.connect('ws://127.0.0.1:${server.port}');
  final us = <int>[];
  final c0 = cpuMs(), t0 = DateTime.now();
  await for (final m in ws) {
    final sw = Stopwatch()..start();
    final img = await decode(m as Uint8List);
    img.dispose();
    us.add(sw.elapsedMicroseconds);
  }
  final wall = DateTime.now().difference(t0).inMilliseconds;
  final cpu = cpuMs() - c0;
  await server.close(force: true);
  us.sort();
  return '$name: ${payload.length ~/ 1024} KB per preview, decode median ${us[us.length ~/ 2]} us, '
      'p99 ${us[us.length * 99 ~/ 100]} us; UI process CPU ${(cpu / wall * 100).toStringAsFixed(1)} % of one core '
      '(receiving and decoding ${previews * 30} previews a second)';
}

void main() {
  test('preview decode cost in the UI', () async {
    final dir = Platform.environment['PREVIEW_DIR'] ?? 'build/preview-bench';
    final raw = File('$dir/preview.rgba').readAsBytesSync();
    final jpg = File('$dir/preview.jpg').readAsBytesSync();
    final out = [await run('raw RGBA', raw, fromPixels), await run('JPEG q80', jpg, fromJpeg)];
    stdout.writeln(out.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
