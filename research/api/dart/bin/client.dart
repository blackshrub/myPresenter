// Dart gRPC client for `transport run grpc|grpc-bidi ... --client <this exe>`
// (research/api/bench/src/bin/transport.rs). WebSocket, TCP, AF_UNIX and pipes: ../dart_transport.
//   client grpc rtt <n> | grpc-bidi rtt <n> | grpc stream <rate> <secs>
// Prints the driver's "cpu-start", "cpu-end" and "result ..." lines.
import 'dart:async';
import 'dart:io';

import 'package:api_bench_dart/gen/mypresenter.pbgrpc.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:grpc/grpc.dart';

const port = 17811;
const song = '91b153cd-e588-4a9b-9aa0-1f53d5a08822';

double q(List<int> sortedNs, double p) => sortedNs[((sortedNs.length - 1) * p).toInt()] / 1000;

Future<void> main(List<String> a) async {
  final kind = a[0], mode = a[1];
  final ch = ClientChannel('127.0.0.1', port: port, options: const ChannelOptions(credentials: ChannelCredentials.insecure()));
  final c = pb.ShowClient(ch);
  for (var i = 0;; i++) {
    // wait for the freshly started server
    try {
      await c.go(pb.Command(id: Int64(0)));
      break;
    } catch (e) {
      if (i == 250) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
  if (mode == 'rtt') {
    final n = int.parse(a[2]);
    const warm = 2000;
    final ns = <int>[];
    final sw = Stopwatch()..start();
    pb.Command cmd(int i) => pb.Command(id: Int64(i), go: pb.GoToSlide(presentationId: song, index: 4));
    final ctl = StreamController<pb.Command>();
    final acks = kind == 'grpc-bidi' ? StreamIterator(c.ping(ctl.stream)) : null;
    for (var i = 0; i < n + warm; i++) {
      final t = sw.elapsedTicks;
      late pb.Ack ack;
      if (acks == null) {
        ack = await c.go(cmd(i));
      } else {
        ctl.add(cmd(i));
        await acks.moveNext();
        ack = acks.current;
      }
      if (ack.id.toInt() != i) throw 'bad ack';
      if (i >= warm) ns.add((sw.elapsedTicks - t) * 1000000000 ~/ sw.frequency);
    }
    ns.sort();
    String f(double v) => v.toStringAsFixed(1);
    print('result rtt ${f(q(ns, .5))} ${f(q(ns, .99))} ${f(q(ns, .999))} ${f(q(ns, 1))} ${ns.length}');
  } else {
    final rate = int.parse(a[2]), secs = int.parse(a[3]);
    var count = 0;
    print('cpu-start');
    await for (final ev in c.events(pb.Subscribe(rate: rate, seconds: secs))) {
      if (ev.slideChanged.slideId.isNotEmpty) count++;
    }
    print('cpu-end');
    print('result stream $count - -');
  }
  exit(0);
}
