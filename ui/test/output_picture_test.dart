import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/editors/output_picture.dart';

import 'support.dart';

class _Booth extends FakeCore {
  final requests = <RenderOutput>[];
  final pending = <Completer<Response>>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    final response = Completer<Response>();
    requests.add(r.renderOutput);
    pending.add(response);
    return response.future;
  }
}

Widget _view(_Booth core, RenderOutput? request, {String key = 'inspector', bool dragging = false}) =>
    Directionality(textDirection: TextDirection.ltr, child: DraftPicture(
      key: ValueKey(key), core: core, request: request, dragging: dragging,
      waiting: const Text('Pending'),
      builder: (_, frame, info, failed) => frame ?? Text(failed ? 'Retry' : 'Local'),
    ));

RenderOutput _card() => RenderOutput(screenId: 'audience', width: 720,
    slide: Slide(id: 'slide'), preset: DisplayPreset(look: LookInfo(id: 'song', name: 'Songs')));

void main() {
  testWidgets('Reconnecting requests a fresh booth picture without another edit', (tester) async {
    final core = _Booth()..protocolMinor = 33;
    await tester.pumpWidget(_view(core, _card()));
    await tester.pump(Duration.zero);
    core.link.value = Link.lost;
    core.pending.single.complete(Response());
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(core.pending, hasLength(1));
    core.link.value = Link.ok;
    await tester.pump(Duration.zero);
    expect(find.text('Pending'), findsOneWidget);
    expect(core.pending, hasLength(2));
    core.pending.last.complete(Response());
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    core.link.value = Link.lost;
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('The first frame waits for the booth. An obsolete response never replaces another output.', (tester) async {
    final core = _Booth()..protocolMinor = 23;
    await tester.pumpWidget(_view(core, _card()));
    await tester.pump(Duration.zero);
    expect(core.pending, hasLength(1));
    expect(find.text('Pending'), findsOneWidget);
    await tester.pumpWidget(_view(core, _card()..screenId = 'stage'));
    core.pending.first.complete(Response());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(find.text('Pending'), findsOneWidget);
    expect(core.pending, hasLength(2));
    core.pending.last.complete(Response());
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    await tester.pumpWidget(_view(core, null));
    expect(find.text('Local'), findsOneWidget);
    await tester.pumpWidget(_view(core, _card()));
    expect(find.text('Pending'), findsOneWidget);
    await tester.pumpWidget(_view(_Booth()..protocolMinor = 22, _card()));
    expect(find.text('Local'), findsOneWidget);
  });

  testWidgets('Dragging coalesces requests and dropping rejects an obsolete booth frame', (tester) async {
    final core = _Booth()..protocolMinor = 31;
    RenderOutput at(int x) => _card()..preset.look.name = 'draft $x';
    await tester.pumpWidget(_view(core, at(0), dragging: true));
    await tester.pump(Duration.zero);
    for (var x = 1; x <= 8; x++) {
      await tester.pumpWidget(_view(core, at(x), dragging: true));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(core.requests, [at(0)]);
    core.pending.first.complete(Response());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(core.requests, [at(0), at(8)]);
    await tester.pumpWidget(_view(core, at(9)));
    core.pending[1].complete(Response());
    await tester.pump();
    await tester.pump(Duration.zero);
    expect(core.requests, [at(0), at(8), at(9)]);
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Local'), findsNothing);
    core.pending.last.complete(Response());
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('The editor can reuse an identical inspector frame, never the image for another card', (tester) async {
    final core = _Booth()..protocolMinor = 23;
    await tester.pumpWidget(_view(core, _card()));
    await tester.pump(Duration.zero);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    core.pending.first.complete(Response(outputPicture: OutputPicture(png: bytes)));
    await tester.pump();
    for (var i = 0; i < 20 && find.byType(RawImage).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump();
    }
    expect(find.byType(RawImage), findsOneWidget);
    final opened = _card()..width = 1280;
    opened.preset.look..id = 'card:1'..name = 'Custom'..archived = false;
    await tester.pumpWidget(_view(core, opened, key: 'editor'));
    expect(find.byType(RawImage), findsOneWidget);
    expect(tester.widget<RawImage>(find.byType(RawImage)).image!.width, greaterThan(0));
    await tester.pumpWidget(_view(core, _card()..slide.id = 'different', key: 'other'));
    expect(find.text('Pending'), findsOneWidget);
    for (final response in core.pending.skip(1)) {
      response.complete(Response());
    }
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
