import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, Pressable;
import 'package:mypresenter_ui/edit/song_order.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart';
import 'package:mypresenter_ui/show/slide_selection.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/show/slides_pane.dart' show LiveNextCue;
import 'package:mypresenter_ui/show/strip.dart' show ServiceStrip;

import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

Future<void> secondary(WidgetTester tester, Finder target) async {
  await tester.tap(target, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
  await tester.pumpAndSettle();
}

Future<void> shortcut(WidgetTester tester, LogicalKeyboardKey trigger) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(trigger);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Finder menu(String label) => find.descendant(of: find.byType(MpMenu), matching: find.text(label));

void main() {
  testWidgets('An empty Live segment opens its actions directly and Esc returns focus without cueing', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 75);
    final prepared = show.cue.value;
    final segment = find.descendant(of: find.byType(RundownRail), matching: find.text('Firman'));
    await tester.tap(segment);
    await tester.pumpAndSettle();
    expect(menu('Add song'), findsOneWidget);
    expect(menu('Collapse segment'), findsNothing);
    expect(menu('Expand segment'), findsNothing);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    final trigger = find.ancestor(of: segment, matching: find.byType(Pressable)).first;
    expect(tester.widget<Pressable>(trigger).focusNode!.hasFocus, isTrue);
    for (final action in [LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.contextMenu]) {
      await key(tester, action);
      await tester.pumpAndSettle();
      expect(menu('Add song'), findsOneWidget);
      await key(tester, LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(MpMenu), findsNothing, reason: action.keyLabel);
      expect(tester.widget<Pressable>(trigger).focusNode!.hasFocus, isTrue);
      expect(show.cue.value, prepared);
    }
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Stage suggestions follow the current draft without replacing text or sending it', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await key(tester, LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    final field = find.byType(EditableText);
    final suggestion = find.text('5 menit lagi');
    final edit = menu('Edit message before sending');
    await tester.enterText(field, 'Pesan saya');
    await tester.pumpAndSettle();
    await secondary(tester, suggestion);
    expect(edit, findsNothing);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).controller.text, 'Pesan saya');
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    await secondary(tester, suggestion);
    expect(edit.hitTestable(), findsOneWidget);
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(field).controller.text, '5 menit lagi');
    expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Both Enter keys and arrows follow the focused card after Escape', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0),
        locale: const Locale('id'), fake: FakeCore()..protocolMinor = 75);
    tester.view.physicalSize = const Size(1024, 560);
    await tester.pumpAndSettle();
    final row = find.ancestor(of: find.text('Lagu Kedua'), matching: find.byType(RailEntry)).first;
    final node = tester.widget<RailEntry>(row).focusNode!;
    node.requestFocus();
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(node.hasFocus, isTrue);
    expect(show.viewed.value, 5);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(show.cue.value?.item, 7);
    await key(tester, LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(show.viewed.value, 6);
    expect(show.cue.value?.item, 7);
    final target = find.descendant(of: find.byType(LiveNextCue), matching: find.text('Lagu Kedua'));
    final title = find.descendant(of: target, matching: find.byType(RichText));
    expect(tester.renderObject<RenderParagraph>(title).didExceedMaxLines, isFalse);
    await key(tester, LogicalKeyboardKey.numpadEnter);
    await tester.pumpAndSettle();
    expect(show.cue.value?.item, 6);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Home, End and keypad Enter prepare and cancel a card without sending it', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final row = find.ancestor(of: find.text('Lagu Kedua'), matching: find.byType(RailEntry)).first;
    final node = tester.widget<RailEntry>(row).focusNode!;
    node.requestFocus();
    await tester.pumpAndSettle();
    Future<void> press(LogicalKeyboardKey k) async {
      await key(tester, k);
      await tester.pumpAndSettle();
    }
    String? focused() => FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<MpButton>()?.label;
    await press(LogicalKeyboardKey.contextMenu);
    await press(LogicalKeyboardKey.end);
    expect(focused(), 'Song order');
    await press(LogicalKeyboardKey.home);
    expect(focused(), 'Preview');
    await press(LogicalKeyboardKey.arrowDown);
    expect(focused(), 'Cue this card');
    await press(LogicalKeyboardKey.numpadEnter);
    expect(show.cue.value?.item, 7);
    expect(node.hasFocus, isTrue);
    await press(LogicalKeyboardKey.contextMenu);
    await tester.tap(menu('Cancel cue'));
    await tester.pumpAndSettle();
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('The viewed card menu skips Preview without making Enter cue the card', (tester) async {
    final (show, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final row = find.ancestor(of: find.text('Lagu Kedua'), matching: find.byType(RailEntry)).first;
    await tester.tap(row);
    await tester.pumpAndSettle();
    final node = tester.widget<RailEntry>(row).focusNode!;
    node.requestFocus();
    await tester.pumpAndSettle();
    await key(tester, LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(menu('Preview'), findsNothing);
    expect(menu('Cue this card'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(show.cue.value, isNull);
    await key(tester, LogicalKeyboardKey.home);
    await key(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(show.cue.value?.item, 7);
    expect(node.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Shift+F10, Esc and the menu key stay on the focused rundown card', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final row = find.ancestor(of: find.text('Lagu Kedua'), matching: find.byType(RailEntry)).first;
    final node = tester.widget<RailEntry>(row).focusNode!;
    node.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await key(tester, LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(menu('Song order'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(node.hasFocus, isTrue);
    await key(tester, LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    expect(menu('Preview'), findsOneWidget);
    await tester.tap(menu('Preview'));
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl+A in a search field only selects the typed text', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await shortcut(tester, LogicalKeyboardKey.keyK);
    final field = find.byType(EditableText).first;
    await tester.enterText(field, 'Lagu');
    await shortcut(tester, LogicalKeyboardKey.keyA);
    final input = tester.widget<EditableText>(field).controller;
    expect(input.selection.textInside(input.text), 'Lagu');
    expect(tester.state<SlideSelectionState>(find.byType(SlideSelection).first).active, isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl and Shift select a range without sending a slide', (tester) async {
    final (_, core, _) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'));
    final slides = find.byType(SlideTile);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tap(slides.first);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.tap(slides.at(2));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('3 slides selected'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('3 slides selected'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Cue a jump without changing the live slide and cancel it in the strip', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    tester.view.physicalSize = const Size(1920, 1032);
    await tester.pumpAndSettle();
    expect(find.text('Click to go live. Right-click to cue.'), findsOneWidget);
    final tiles = find.byType(SlideTile);
    await secondary(tester, tiles.at(3));
    await tester.tap(menu('Cue this slide'));
    await tester.pumpAndSettle();
    expect(tester.widget<SlideTile>(tiles.first).tally, Tally.live);
    expect(tester.widget<SlideTile>(tiles.at(3)).tally, Tally.next);
    expect(find.textContaining('Cued · Screens unchanged'), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(LiveNextCue), matching: find.text('Cancel cue')));
    await tester.pumpAndSettle();
    expect(show.cue.value, isNull);
    expect(tester.widget<SlideTile>(tiles.at(1)).tally, Tally.next);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A press started to cue cannot send the slide if another input cues it first', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    show.clickCues = true;
    show.cue.value = show.slideTarget(show.liveItem, 'a', 1);
    await tester.pumpAndSettle();
    expect(find.text('Click to cue. Click again or press Space to go live.'), findsOneWidget);
    final tiles = find.byType(SlideTile);
    final held = await tester.startGesture(tester.getCenter(tiles.at(3)), kind: PointerDeviceKind.mouse);
    final first = show.slideTarget(show.liveItem, 'a', 3);
    show.cue.value = first;
    await tester.pump();
    await held.up();
    await tester.pumpAndSettle();
    expect(core.sent, isEmpty);
    expect(show.cue.value, first);

    final cancel = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Cancel cue');
    final heldCancel = await tester.startGesture(tester.getCenter(cancel), kind: PointerDeviceKind.mouse);
    final replacement = show.slideTarget(show.liveItem, 'a', 4);
    show.cue.value = replacement;
    await tester.pump();
    await heldCancel.up();
    await tester.pumpAndSettle();
    expect(show.cue.value, replacement);
    await tester.tap(cancel);
    await tester.pump();
    expect(show.cue.value, isNull);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A menu press started before another cue cannot replace the new choice', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
    await secondary(tester, find.byType(SlideTile).at(3));
    final held = await tester.startGesture(tester.getCenter(menu('Cue this slide')), kind: PointerDeviceKind.mouse);
    final replacement = show.slideTarget(show.liveItem, 'a', 4);
    show.cue.value = replacement;
    await tester.pumpAndSettle();
    await held.up();
    await tester.pumpAndSettle();
    expect(show.cue.value, replacement);
    await key(tester, LogicalKeyboardKey.escape);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A slide menu leaves Next visible and opens in place with reduced motion', (tester) async {
    await tester.runAsync(loadFonts);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (_, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 75);
    tester.view.physicalSize = const Size(1024, 560);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SlideTile).first, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await tester.pump();
    final start = tester.getRect(menu('Cue this slide'));
    await tester.pumpAndSettle();
    expect(tester.getRect(menu('Cue this slide')), start);
    final strip = tester.getTopLeft(find.byType(ServiceStrip)).dy;
    expect(tester.getBottomRight(find.byType(MpMenu)).dy, lessThan(strip));
    expect(menu('Copy slide text').hitTestable(), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Secondary click, touch and keyboard never take the slide behind a menu', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0));
    final tile = find.byType(SlideTile).at(1);
    await secondary(tester, tile);
    expect(menu('Song order'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.space);
    await tester.tap(find.byType(SlideTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(MpMenu), findsNothing);
    expect(core.sent, isEmpty);
    await tester.longPress(tile);
    await tester.pumpAndSettle();
    expect(menu('Select all slides'), findsOneWidget);
    await tester.tap(menu('Song order'));
    await tester.pumpAndSettle();
    await secondary(tester, find.descendant(of: find.byType(SongOrderList), matching: find.text('Verse 1')));
    expect(menu('Repeat'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(SongOrderList), findsOneWidget);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('A single slide has one choice to select or deselect it, and still supports Ctrl+A', (tester) async {
    final original = docs['b']!;
    addTearDown(() => docs['b'] = original);
    docs['b'] = songB()..groups.removeLast()..groups.first.slides.removeLast();
    final (_, core, _) = await live(tester, rundownTelemetry(id: 'b', slide: 0, item: 'i5'));
    final tile = find.byType(SlideTile).first;
    await secondary(tester, tile);
    expect(menu('Select all slides'), findsNothing);
    await tester.tap(menu('Select slide'));
    await tester.pumpAndSettle();
    await secondary(tester, tile);
    expect(menu('Deselect all'), findsNothing);
    expect(menu('Copy slide text'), findsOneWidget);
    await tester.tap(menu('Deselect slide'));
    await tester.pumpAndSettle();
    final selection = tester.state<SlideSelectionState>(find.byType(SlideSelection).first);
    expect(selection.active, isFalse);
    await shortcut(tester, LogicalKeyboardKey.keyA);
    expect(selection.active, isTrue);
    await key(tester, LogicalKeyboardKey.escape);
    expect(selection.active, isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl+A copies the viewed song in order and leaves the next card out', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(id: 'b', slide: 2, item: 'i5'));
    String? text;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') text = call.arguments['text'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await shortcut(tester, LogicalKeyboardKey.keyA);
    expect(find.text('3 slides selected'), findsOneWidget);
    await shortcut(tester, LogicalKeyboardKey.keyC);
    expect(text, 'Lagu kedua baris satu\n\nLagu kedua baris dua\n\nLagu kedua chorus');
    await tester.tap(find.byType(SlideTile).first);
    await tester.pumpAndSettle();
    expect(find.text('2 slides selected'), findsOneWidget);
    show.viewed.value = sundayIndex('a');
    await tester.pumpAndSettle();
    expect(tester.state<SlideSelectionState>(find.byType(SlideSelection).first).active, isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Storyboard shortcuts select only editable cards of the same type', (tester) async {
    final (_, core, edits) = await live(tester, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 14);
    await key(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    final song = find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first;
    await secondary(tester, song);
    expect(menu('Select cards of this type'), findsOneWidget);
    await key(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(song);
    await tester.pumpAndSettle();
    await shortcut(tester, LogicalKeyboardKey.keyA);
    expect(tester.widget<Storyboard>(find.byType(Storyboard)).view.selectedCards.value, {'i3', 'i5', 'i6'});
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });
}
