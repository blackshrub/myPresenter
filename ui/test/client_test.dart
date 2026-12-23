// CoreClient against a scripted WebSocket server on this machine: Hello and Welcome, Snapshot, events,
// responses by id, timeouts, reconnect with resume, and big frames decoded on another isolate.
import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web_socket/web_socket.dart' as socket;
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/state/show.dart' show ShowController;

class Server {
  late HttpServer http;
  final hellos = <Hello>[];
  final requests = <Request>[];
  final sockets = <WebSocket>[];
  var answer = true;
  var monitoring = false;
  var sendWelcome = true;
  Presentation? deck;
  var presentations = 3;
  int protocolMinor = 0;

  Future<Uri> start() async {
    http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    // A port watcher on the build server (moshi-hook) sends GET / to each new port; the transformer answers it with 400.
    http.transform(WebSocketTransformer()).handleError((_) {}, test: (e) => e is WebSocketException).listen((ws) {
      sockets.add(ws);
      ws.listen((data) {
        expect(data, isA<List<int>>(), reason: 'the operator UI speaks binary protobuf');
        final m = ClientMessage.fromBuffer(data as List<int>);
        if (m.hasHello()) {
          hellos.add(m.hello);
          if (!sendWelcome) return;
          final resumed = m.hello.resumeSession == 's1';
          ws.add(ServerMessage(welcome: Welcome(protocolMajor: 1, protocolMinor: protocolMinor, readOnly: monitoring, webPreviews: monitoring, session: 's1', seq: Int64(5), resumed: resumed)).writeToBuffer());
          if (resumed) {
            ws.add(ServerMessage(event: Event(seq: Int64(6), live: LiveEvent(lookChanged: 'Ayat'))).writeToBuffer());
          } else {
            ws.add(
              ServerMessage(
                snapshot: Snapshot(
                  seq: Int64(5),
                  presentations: [
                    for (var i = 0; i < presentations; i++)
                      PresentationSummary(id: 'p$i', name: 'Presentation number $i', library: 'Song', revision: Int64(1), slides: 8),
                  ],
                ),
              ).writeToBuffer(),
            );
          }
        } else if (m.hasRequest()) {
          requests.add(m.request);
          if (deck != null && m.request.hasGetPresentation()) {
            ws.add(ServerMessage(response: Response(id: m.request.id, presentation: PresentationDoc(
              presentation: deck, revision: Int64(1),
            ))).writeToBuffer());
          } else if (monitoring && m.request.hasListMedia()) {
            ws.add(ServerMessage(response: Response(id: m.request.id, mediaShelf: MediaShelf(assets: [
              MediaAsset(path: 'welcome.jpg'),
              MediaAsset(path: 'close.mp4'),
              MediaAsset(path: 'unavailable.png', missing: true),
            ]))).writeToBuffer());
          } else if (answer) {
            ws.add(ServerMessage(response: Response(id: m.request.id, done: Done())).writeToBuffer());
          }
        }
      });
    });
    return Uri.parse('ws://127.0.0.1:${http.port}/api');
  }
}

Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 300 && !ok(); i++) {
    await Future.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}

void main() {
  test('an installed UI ignores a different booth on a reused loopback port', () async {
    final server = Server();
    var expected = 'old';
    var snapshots = 0;
    final client = CoreClient(await server.start(),
        acceptsSession: (id) => id == expected, onSnapshot: (_) => snapshots++);
    addTearDown(() async {
      await client.close();
      await server.http.close(force: true);
    });
    await client.start();
    await until(() => server.hellos.length >= 2);
    expect(client.session, isEmpty);
    expect(snapshots, 0);
    expect(client.link.value, isNot(Link.ok));
    expected = 's1';
    await until(() => snapshots == 1);
    expect(client.session, 's1');
    expect(client.link.value, Link.ok);
  });

  test('progress follows only the active import until it closes or the booth confirms the save', () async {
    final server = Server()..answer = false;
    final client = CoreClient(await server.start());
    final plan = PlanController(ShowController(client));
    addTearDown(() async {
      plan.dispose();
      await client.close();
      await server.http.close(force: true);
    });
    await client.start();
    await until(() => client.seq == Int64(5));
    expect(server.hellos.single.protocolMinor, greaterThanOrEqualTo(54));
    final a = plan.importDeck('first.pptx', 'PPT');
    await until(() => server.requests.isNotEmpty);
    plan.closeImport();
    final b = plan.importDeck('second.pptx', 'PPT');
    await until(() => server.requests.length == 2);
    final ws = server.sockets.single;
    void report(int index, int count) => ws.add(ServerMessage(deckProgress: DeckProgress(
      requestId: server.requests[index].id, phase: DeckProgress_Phase.RENDERING, completed: count, total: 8,
    )).writeToBuffer());
    void saved(int index) => ws.add(ServerMessage(response: Response(id: server.requests[index].id,
      deckImported: DeckImported(presentationId: index.toString(), slides: 8))).writeToBuffer());
    report(1, 3);
    report(0, 7);
    saved(0);
    await a;
    expect(plan.importing.value!.progress!.completed, 3);
    report(1, 8);
    await until(() => plan.importing.value!.progress?.completed == 8);
    expect(plan.importing.value!.running, isTrue);
    saved(1);
    await b;
    expect(plan.importing.value!.result!.presentationId, '1');
    expect(plan.importing.value!.progress, isNull);
  });

  test('Canva progress survives dismissal, reopens once and waits for the confirmed result', () async {
    final server = Server()..answer = false..protocolMinor = 56;
    final client = CoreClient(await server.start());
    final plan = PlanController(ShowController(client));
    addTearDown(() async {
      plan.dispose();
      await client.close();
      await server.http.close(force: true);
    });
    await client.start();
    await until(() => client.seq == Int64(5));
    plan.openCanva();
    final job = plan.importDeck('https://canva.link/example', 'PPT', canva: true);
    await until(() => server.requests.isNotEmpty);
    final id = server.requests.single.id;
    final socket = server.sockets.single;
    void report(int n) => socket.add(ServerMessage(deckProgress: DeckProgress(
      requestId: id, phase: DeckProgress_Phase.CANVA_SLIDES, completed: n, total: 37, canvaSteps: n,
    )).writeToBuffer());
    report(12);
    await until(() => plan.importing.value?.progress?.completed == 12);
    expect(plan.importing.value!.path, isEmpty);
    plan.closeImport();
    report(25);
    await until(() => plan.backgroundCanva.value?.progress?.completed == 25);
    expect(plan.importing.value, isNull);
    plan.openCanva();
    expect(plan.importing.value?.progress?.completed, 25);
    report(37);
    await until(() => plan.importing.value?.progress?.completed == 37);
    expect(plan.importing.value!.running, isTrue);
    plan.closeImport();
    plan.openImport();
    socket.add(ServerMessage(response: Response(id: id, deckImported: DeckImported(
        presentationId: 'canva-test', slides: 37, canvaPages: 37, canvaClips: 12))).writeToBuffer());
    await job;
    expect(plan.importing.value?.canva, isFalse);
    plan.openCanva();
    expect(plan.importing.value?.result?.canvaClips, 12);
    expect(plan.backgroundCanva.value, isNull);
    expect(server.requests, hasLength(1));
  });

  test('wait for a confirmed position on join and resume, and never replay input', () async {
    final server = Server();
    final frames = <int>[];
    final c = CoreClient(await server.start(), onTelemetry: (frame) => frames.add(frame.slide));
    addTearDown(() async {
      await c.close();
      await server.http.close(force: true);
    });
    final seen = <int>[];
    c.link.addListener(() {
      if (c.link.value == Link.ok) seen.add(frames.last);
    });
    await c.start();
    for (var i = 0; i < 2; i++) {
      await until(() => c.seq == Int64(5 + i));
      expect(c.link.value, i == 0 ? Link.connecting : Link.lost);
      await expectLater(c.live(LiveCommand(next: Empty())), throwsA(isA<CoreError>()));
      server.sockets.last.add(ServerMessage(telemetry: Telemetry(slide: i, slides: 3)).writeToBuffer());
      await until(() => c.link.value == Link.ok);
      if (i == 0) {
        final contact = DateTime(2026, 12, 13, 10);
        c.lastContact = contact;
        await server.sockets.last.close();
        await until(() => c.link.value == Link.lost);
        expect(c.lastContact, contact);
      }
    }
    expect(seen, [0, 1]);
    expect(server.requests, isEmpty);
    await c.live(LiveCommand(previous: Empty()));
    expect(server.requests.single.live.hasPrevious(), isTrue);
  });

  test('a stalled connection, silent server and missing position cannot block the next attempt', () async {
    final server = Server()..sendWelcome = false;
    final uri = await server.start();
    final lateSocket = Completer<socket.WebSocket>();
    var calls = 0;
    final c = CoreClient(uri,
      connector: (address) => ++calls == 1 ? lateSocket.future : socket.WebSocket.connect(address),
      handshakeTimeout: const Duration(milliseconds: 250),
      onTelemetry: (_) {},
    );
    addTearDown(() async {
      await c.close();
      await server.http.close(force: true);
    });
    final first = c.start();
    await until(() => server.hellos.length == 1);
    server.sendWelcome = true;
    await until(() => server.hellos.length == 2 && c.seq == Int64(5));
    await until(() => server.hellos.length == 3 && c.seq == Int64(6));
    final active = server.sockets.last;
    active.add(ServerMessage(telemetry: Telemetry()).writeToBuffer());
    await until(() => c.link.value == Link.ok);
    lateSocket.complete(await socket.WebSocket.connect(uri));
    await first;
    await c.live(LiveCommand(previous: Empty()));
    expect(server.hellos, hasLength(3));
    expect(server.requests.single.live.hasPrevious(), isTrue);
  });

  test('a failed event forces a new snapshot and the inbox receives frames again', () async {
    final server = Server();
    final errors = <FlutterErrorDetails>[];
    final original = FlutterError.onError;
    FlutterError.onError = errors.add;
    var snapshots = 0;
    final c = CoreClient(await server.start(),
      onSnapshot: (_) => snapshots++,
      onEvent: (_) => throw StateError('private slide text'),
    );
    addTearDown(() async {
      FlutterError.onError = original;
      await c.close();
      await server.http.close(force: true);
    });
    await c.start();
    await until(() => snapshots == 1);
    server.sockets.last.add(ServerMessage(event: Event(seq: Int64(6))).writeToBuffer());
    await until(() => snapshots == 2);
    expect(errors.single.toString(), isNot(contains('private slide text')));
    expect(server.hellos.last.resumeSession, isEmpty);
    expect(server.hellos.last.resumeAfterSeq, Int64.ZERO);
    await c.request(Request(listMedia: ListMedia()));
    expect(c.seq, Int64(5));
  });

  test('a monitor can see deck pages from this connection and cannot send Live', () async {
    final server = Server()..monitoring = true;
    server.deck = Presentation(id: 'pdf', deck: DeckImport(file: 'original.pdf'), groups: [
      Group(slides: [
        Slide(size: [1920, 1080], elements: [
          Element(image: Image(path: 'page.png', opacity: 1, rect: [0, 0, 1920, 1080])),
        ]),
      ]),
    ]);
    final c = CoreClient(await server.start());
    addTearDown(() async {
      await c.close();
      await server.http.close(force: true);
    });
    Future<Response> still(String file) => c.request(Request(mediaPoster: MediaPosterRequest(path: file)));
    await c.start();
    await until(() => c.link.value == Link.ok);
    await c.request(Request(getPresentation: GetPresentation(id: 'pdf')));
    await still('page.png');
    expect(server.requests.where((r) => r.hasListMedia()), isEmpty);
    await expectLater(still('original.pdf'), throwsA(isA<CoreError>()));
    await expectLater(c.live(LiveCommand(next: Empty())), throwsA(isA<CoreError>()));
    await server.sockets.last.close();
    await until(() => server.hellos.length == 2 && c.link.value == Link.ok);
    expect(server.hellos.last.resumeSession, isEmpty);
    await expectLater(still('page.png'), throwsA(isA<CoreError>()));
    expect(server.requests.where((r) => r.hasMediaPoster()), hasLength(1));
    expect(server.requests.where((r) => r.hasLive()), isEmpty);
  });

  test('monitoring requests visible stills from the current booth shelf once per connection', () async {
    final server = Server()..monitoring = true;
    final client = CoreClient(await server.start());
    await client.start();
    await until(() => client.link.value == Link.ok);
    Future<Response> still(String path) => client.request(Request(mediaPoster: MediaPosterRequest(path: path)));
    await Future.wait([still('welcome.jpg'), still('close.mp4')]);
    await still('welcome.jpg');
    final shelves = server.requests.where((r) => r.hasListMedia());
    expect(server.requests.first.hasListMedia(), isTrue);
    expect(shelves, hasLength(1));
    expect(client.readOnly, isTrue);
    await server.sockets.single.close();
    await until(() => server.hellos.length == 2 && client.link.value == Link.ok);
    await still('close.mp4');
    expect(shelves, hasLength(2));
    await expectLater(still('unavailable.png'), throwsA(isA<CoreError>()));
    expect(server.requests.where((r) => r.hasMediaPoster()).map((r) => r.mediaPoster.path),
        ['welcome.jpg', 'close.mp4', 'welcome.jpg', 'close.mp4']);
    expect(server.requests.where((r) => r.hasLive()), isEmpty);
    await client.close();
    await server.http.close(force: true);
  });

  test('the core moved: the client follows to the new address without reporting it lost', () async {
    final a = Server(), b = Server();
    final first = await a.start();
    final second = await b.start();
    final links = <Link>[];
    final c = CoreClient(first);
    c.link.addListener(() => links.add(c.link.value));
    await c.start();
    await until(() => c.link.value == Link.ok);
    // the core closes with the new address once the answers went out (api/src/server.rs MOVED)
    await a.sockets.single.close(CoreClient.moved, '0.0.0.0:${second.port}');
    await until(() => b.hellos.isNotEmpty && c.link.value == Link.ok);
    expect(c.uri.port, second.port);
    expect(c.uri.host, '127.0.0.1', reason: 'a wildcard address keeps the host the client used');
    expect(links, isNot(contains(Link.lost)));
    expect(movedTo(Uri.parse('ws://127.0.0.1:4710/api'), '192.168.1.20:4711').toString(), 'ws://192.168.1.20:4711/api');
    expect(movedTo(Uri.parse('ws://127.0.0.1:4710/api'), '[::]:4712').toString(), 'ws://127.0.0.1:4712/api');
    await c.close();
  });


  test('Hello, Welcome, Snapshot, a request answered by id, then a resumed session after a drop', () async {
    final server = Server();
    final uri = await server.start();
    final snapshots = <Snapshot>[], events = <Event>[];
    final c = CoreClient(uri, onSnapshot: snapshots.add, onEvent: events.add);
    await c.start();
    await until(() => snapshots.isNotEmpty);
    expect(server.hellos.single.telemetry, isTrue);
    expect(server.hellos.single.resumeSession, '');
    expect(c.link.value, Link.ok);

    final r = await c.live(LiveCommand(next: Empty()));
    expect(r.hasDone(), isTrue);
    expect(server.requests.single.live.hasNext(), isTrue);
    expect(c.roundTrip.value, isNotNull);

    await server.sockets.single.close(); // the core restarts its listener, or the cable is pulled
    await until(() => events.isNotEmpty);
    expect(server.hellos.last.resumeSession, 's1');
    expect(server.hellos.last.resumeAfterSeq, Int64(5));
    expect(events.single.live.lookChanged, 'Ayat');
    expect(c.seq, Int64(6));
    expect(snapshots.length, 1, reason: 'resumed: the missed events, not a new snapshot');
    await c.close();
    await server.http.close(force: true);
  });

  test('a command timeout reconnects without replaying the cue', () async {
    final server = Server()..answer = false;
    final uri = await server.start();
    final c = CoreClient(uri, onSnapshot: (_) {}, lostAfter: const Duration(milliseconds: 300));
    await c.start();
    await until(() => c.link.value == Link.ok);
    final f = c.live(LiveCommand(next: Empty()));
    await until(() => c.link.value == Link.slow);
    await expectLater(f, throwsA(isA<CoreError>().having((e) => e.code, 'code', ErrorCode.ERROR_CODE_CORE_UNAVAILABLE)));
    expect(c.link.value, Link.lost);
    server.answer = true;
    await until(() => server.hellos.length == 2 && c.link.value == Link.ok && c.seq == Int64(6));
    expect(server.hellos.last.resumeSession, 's1');
    expect(server.hellos.last.resumeAfterSeq, Int64(5));
    expect(server.requests.where((r) => r.hasLive()), hasLength(1));
    await c.live(LiveCommand(previous: Empty()));
    expect(server.requests.where((r) => r.hasLive()).map((r) => r.live.hasNext()), [true, false]);
    await c.close();
    await server.http.close(force: true);
  });

  test('a media request timeout leaves the Live connection open', () async {
    final server = Server()..answer = false;
    final c = CoreClient(await server.start());
    await c.start();
    await until(() => c.link.value == Link.ok);
    await expectLater(c.request(Request(listMedia: ListMedia()), timeout: const Duration(milliseconds: 100)),
        throwsA(isA<CoreError>()));
    expect(c.link.value, Link.ok);
    server.answer = true;
    await c.live(LiveCommand(next: Empty()));
    expect(server.hellos, hasLength(1));
    await c.close();
    await server.http.close(force: true);
  });

  test('without a core: not connected, and retries every second', () async {
    final c = CoreClient(Uri.parse('ws://127.0.0.1:9/api'));
    await c.start();
    await expectLater(c.live(LiveCommand(next: Empty())), throwsA(isA<CoreError>()));
    await until(() => c.link.value == Link.lost);
    await c.close();
  });

  test('a big Snapshot arrives whole through the decoding isolate', () async {
    final server = Server()..presentations = 2000;
    final uri = await server.start();
    Snapshot? snap;
    final c = CoreClient(uri, onSnapshot: (s) => snap = s);
    await c.start();
    await until(() => snap != null);
    expect(snap!.writeToBuffer().length, greaterThan(bigFrame));
    expect(snap!.presentations.length, 2000);
    expect(snap!.presentations.last.name, 'Presentation number 1999');
    await c.close();
    await server.http.close(force: true);
  });
}
