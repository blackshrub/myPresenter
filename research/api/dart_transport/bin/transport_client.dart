// Dart client for `transport run <kind> ... --client <this exe>` (research/api/bench/src/bin/transport.rs).
//   transport_client <kind> rtt <n> | stream <rate> <secs>
// kinds: ws-json, tcp-json, uds-json (AF_UNIX: Dart 3.11+ on Windows), pipe-json (Windows named pipe,
// opened as a file: best effort, no FFI). Prints the same "cpu-start", "cpu-end" and "result ..." lines
// as the Rust client; the Rust driver measures this process's CPU between the first two.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const host = '127.0.0.1';
const port = 17811;
const song = '91b153cd-e588-4a9b-9aa0-1f53d5a08822';

/// One message transport: WebSocket text frames, or u32-length-prefixed frames on a byte stream.
abstract class Conn {
  void send(String json);
  Future<String> recv();
}

class WsConn implements Conn {
  final WebSocket ws;
  final StreamIterator<dynamic> it;
  WsConn(this.ws) : it = StreamIterator(ws);
  @override
  void send(String json) => ws.add(json);
  @override
  Future<String> recv() async {
    if (!await it.moveNext()) throw 'connection closed';
    return it.current as String;
  }
}

Uint8List frame(String json) {
  final body = utf8.encode(json);
  final f = Uint8List(body.length + 4);
  ByteData.sublistView(f).setUint32(0, body.length, Endian.little);
  f.setRange(4, f.length, body);
  return f;
}

/// Frames over a socket (TCP or AF_UNIX).
class SocketConn implements Conn {
  final Socket s;
  final _buf = BytesBuilder(copy: false);
  Uint8List _pending = Uint8List(0);
  final _frames = <String>[];
  Completer<void>? _wake;
  SocketConn(this.s) {
    s.listen((chunk) {
      _buf.add(chunk);
      _split();
      _wake?.complete();
      _wake = null;
    }, onDone: () => _wake?.completeError('connection closed'));
  }
  void _split() {
    var b = _pending.isEmpty ? _buf.takeBytes() : (BytesBuilder(copy: false)..add(_pending)..add(_buf.takeBytes())).takeBytes();
    var o = 0;
    while (b.length - o >= 4) {
      final n = ByteData.sublistView(b, o, o + 4).getUint32(0, Endian.little);
      if (b.length - o - 4 < n) break;
      _frames.add(utf8.decode(Uint8List.sublistView(b, o + 4, o + 4 + n)));
      o += 4 + n;
    }
    _pending = Uint8List.sublistView(b, o);
  }

  @override
  void send(String json) => s.add(frame(json));
  @override
  Future<String> recv() async {
    while (_frames.isEmpty) {
      await (_wake = Completer<void>()).future;
    }
    return _frames.removeAt(0);
  }
}

/// Frames over a Windows named pipe opened through dart:io's file API (synchronous handle, so
/// each read and write is a hop to Dart's IO thread pool).
class PipeConn implements Conn {
  final RandomAccessFile f;
  PipeConn(this.f);
  Future<Uint8List> _exactly(int n) async {
    final out = BytesBuilder(copy: false);
    while (out.length < n) {
      final b = await f.read(n - out.length);
      if (b.isEmpty) throw 'pipe closed';
      out.add(b);
    }
    return out.takeBytes();
  }

  Future<void>? _writing;
  @override
  void send(String json) => _writing = f.writeFrom(frame(json)).then((_) {});
  @override
  Future<String> recv() async {
    await _writing; // one file operation at a time
    final n = ByteData.sublistView(await _exactly(4)).getUint32(0, Endian.little);
    return utf8.decode(await _exactly(n));
  }
}

Future<Conn> tryConnect(String kind) async {
  switch (kind) {
    case 'ws-json':
      return WsConn(await WebSocket.connect('ws://$host:$port/'));
    case 'tcp-json':
      final s = await Socket.connect(host, port);
      s.setOption(SocketOption.tcpNoDelay, true);
      return SocketConn(s);
    case 'uds-json':
      final path = Platform.environment['MP_BENCH_UDS'] ?? '${Directory.systemTemp.path}/mypresenter-bench.sock';
      return SocketConn(await Socket.connect(InternetAddress(path, type: InternetAddressType.unix), 0));
    case 'pipe-json':
      // Elsewhere this path would just create a regular file.
      if (!Platform.isWindows) throw 'named pipes are Windows-only';
      final pipe = File(r'\\.\pipe\mypresenter-bench');
      try {
        return PipeConn(await pipe.open(mode: FileMode.write));
      } on FileSystemException {
        return PipeConn(await pipe.open(mode: FileMode.append));
      }
    default:
      throw 'unknown kind $kind';
  }
}

/// Retries while the freshly started server comes up.
Future<Conn> connect(String kind) async {
  Object? last;
  for (var i = 0; i < 250; i++) {
    try {
      return await tryConnect(kind);
    } catch (e) {
      last = e;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
  throw 'could not connect ($kind): $last';
}

double q(List<int> sortedNs, double p) => sortedNs[((sortedNs.length - 1) * p).toInt()] / 1000;

Future<void> main(List<String> a) async {
  final kind = a[0], mode = a[1];
  final c = await connect(kind);
  if (mode == 'rtt') {
    final n = a.length > 2 ? int.parse(a[2]) : 20000;
    const warm = 2000;
    final ns = <int>[];
    final sw = Stopwatch()..start();
    for (var i = 0; i < n + warm; i++) {
      final t = sw.elapsedTicks;
      c.send(jsonEncode({'id': i, 'method': 'go', 'presentation_id': song, 'index': 4}));
      final ack = jsonDecode(await c.recv()) as Map;
      if (ack['id'] != i) throw 'bad ack ${ack['id']} for $i';
      if (i >= warm) ns.add((sw.elapsedTicks - t) * 1000000000 ~/ sw.frequency);
    }
    ns.sort();
    String f(double v) => v.toStringAsFixed(1);
    print('result rtt ${f(q(ns, .5))} ${f(q(ns, .99))} ${f(q(ns, .999))} ${f(q(ns, 1))} ${ns.length}');
  } else {
    final rate = int.parse(a[2]), secs = int.parse(a[3]);
    print('cpu-start');
    c.send('sub $rate $secs');
    var chars = 0;
    for (var i = 0; i < rate * secs; i++) {
      chars += ((jsonDecode(await c.recv()) as Map)['slide_id'] as String).length;
    }
    print('cpu-end');
    if (chars == 0) throw 'empty events';
    print('result stream ${rate * secs} - -');
  }
  exit(0); // open sockets would keep the VM alive
}
