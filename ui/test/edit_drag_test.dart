import 'dart:ui' show PointerDeviceKind;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart'
    show Event, GeneratedMessageGenericExtensions, PresentationItem, RundownChanged;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, Pressable;
import 'package:mypresenter_ui/edit/song_order.dart' show SongOrderList;
import 'package:mypresenter_ui/edit/storyboard.dart' show ItemPicture, Storyboard;

import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

Finder _card(String title) => find
    .ancestor(
      of: find.descendant(of: find.byType(Storyboard), matching: find.text(title)).first,
      matching: find.byWidgetPredicate((w) => w is Draggable<Object>),
    )
    .first;

Future<TestGesture> _drag(WidgetTester tester, Offset from, Offset to, PointerDeviceKind kind) async {
  final gesture = await tester.startGesture(from, kind: kind);
  for (var k = 1; k <= 6; k++) {
    await gesture.moveTo(Offset.lerp(from, to, k / 6)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  return gesture;
}

void main() {
  for (final pictures in [false, true]) {
    testWidgets('Card drag in ${pictures ? 'pictures' : 'list'} uses the pointer for placement and cancels on itself', (
      tester,
    ) async {
      final kind = pictures ? PointerDeviceKind.touch : PointerDeviceKind.mouse;
      if (pictures) {
        tester.binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
          disableAnimations: true,
        );
        addTearDown(tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
      await key(tester, LogicalKeyboardKey.f12);
      if (pictures) await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Show pictures')));
      await tester.pumpAndSettle();
      final card = _card('Bacaan Alkitab');
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      final source = tester.getRect(card);
      final title = find.descendant(of: card, matching: find.text('Bacaan Alkitab'));
      final bounds = tester.getRect(title);
      final content = pictures ? find.descendant(of: card, matching: find.byType(ItemPicture)) : title;
      final preview = tester.element(content);
      final from = Offset(source.right - 56, source.center.dy);
      final cancel = await _drag(tester, from, from - const Offset(50, 0), kind);
      expect(tester.getRect(card), source);
      expect(tester.getRect(title), bounds);
      expect(tester.element(content), same(preview));
      await cancel.up();
      await tester.pumpAndSettle();
      expect(edits, isEmpty, reason: 'a canceled drop must not bubble to the segment');

      final next = tester.getRect(_card('Lagu Kedua'));
      final after = pictures ? next.centerRight - const Offset(6, 0) : next.bottomCenter - const Offset(0, 6);
      final gesture = await _drag(tester, from, after, kind);
      expect(tester.getBottomLeft(find.text('Bacaan Alkitab').last).dy, lessThan(after.dy));
      expect(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Remove Lagu Kedua'), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(edits.single.replace.segments[2].items.map((i) => i.id), ['i3', 'i5', 'i4']);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Card drag ignores obsolete positions when another operator edits the rundown', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final from = tester.getCenter(_card('Bacaan Alkitab'));
    final after = tester.getBottomLeft(_card('Lagu Kedua')) + const Offset(20, -6);
    final gesture = await _drag(tester, from, after, PointerDeviceKind.mouse);
    final doc = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64(1);
    final cards = doc.segments[2].items;
    cards.insert(0, cards.removeAt(1));
    show.onEvent(
      Event(
        rundownChanged: RundownChanged(id: doc.id, revision: doc.revision, rundown: doc),
      ),
    );
    await tester.pumpAndSettle();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Returning a section to its slot leaves follow-selection active for a repeated chorus', (tester) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await live(tester, rundownTelemetry(slide: 0));
    final order = List.generate(20, (i) => i.isEven ? 'b-v' : 'b-c');
    var selected = 0;
    final entry = OverlayEntry(
      builder: (_) => Center(
        child: SizedBox(
          width: 300,
          height: 410,
          child: SongOrderList(
            song: songB(),
            scope: 'Sunday',
            item: PresentationItem(groupOrder: order),
            selectedGroup: order[selected],
            section: selected,
            save: (_) async => fail('A drop in the original slot must not save'),
          ),
        ),
      ),
    );
    tester.state<OverlayState>(find.byType(Overlay).first).insert(entry);
    await tester.pumpAndSettle();
    final grips = find.descendant(of: find.byType(SongOrderList), matching: find.byType(ReorderableDragStartListener));
    final drag = await tester.startGesture(tester.getCenter(grips.first), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(0, 15));
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    selected = order.length - 1;
    entry.markNeedsBuild();
    await tester.pumpAndSettle();
    final rows = find.descendant(of: find.byType(SongOrderList), matching: find.byType(ReorderableList));
    final position = tester.widget<ReorderableList>(rows).controller!.position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.pixels, closeTo(position.maxScrollExtent, 0.1));
    entry.remove();
    entry.dispose();
    await done(tester);
  });
}
