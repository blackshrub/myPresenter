// Run from an empty store with the real loopback core. No ProPresenter export,
// audio device, network or physical output is needed.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/api/pb/api.pb.dart' as pb show Element, Align;
import 'package:mypresenter_ui/edit/edit_controller.dart' show saveNew;
import 'package:mypresenter_ui/edit/edit_screen.dart' show EditScreen, LyricsEditor;
import 'package:mypresenter_ui/edit/lyrics.dart' show newId;
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/editors/canvas.dart';
import 'package:mypresenter_ui/editors/output_picture.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/plan/check.dart';
import 'package:mypresenter_ui/show/search.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/state/show.dart';

import '../support.dart';
import 'real_core.dart';
import 'shm.dart';

const _size = Size(1366, 768);

class _Booth {
  _Booth(this.tester);

  final WidgetTester tester;
  late final CoreRun run;
  late final CoreClient client;
  late final Future<CoreClient> reader = previewReader(client.uri);
  late final ShowController show;

  Segment get segment => show.lib.value.rundowns.single.segments.first;

  Future<void> pump([int ms = 90]) => tester.pump(Duration(milliseconds: ms));

  Future<void> until(String label, bool Function() done) async {
    final clock = Stopwatch()..start();
    while (!done()) {
      if (clock.elapsed > const Duration(seconds: 12)) fail('Timed out waiting for $label');
      await pump(30);
    }
  }

  Future<void> click(Finder finder, String label) async {
    await until(label, () => finder.evaluate().isNotEmpty);
    await tester.ensureVisible(finder.last);
    await pump();
    await tester.tap(finder.last);
    await pump(135);
  }

  Future<void> tap(String name) => click(find.text(name), name);

  Finder button(String name) => find.byWidgetPredicate(
    (w) => w is MpButton && (w.tooltip?.split('. ').first == name || w.label == name || w.semanticLabel == name) && w.onPressed != null,
  );

  Future<void> press(String name) => click(button(name), name);

  Future<void> segmentMenu() async {
    await press('Music, background & countdown, ${segment.name}');
  }

  Future<void> type(String name, String value) async {
    final field = find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
    await until(name, () => field.evaluate().isNotEmpty);
    await tester.ensureVisible(field.last);
    await tester.enterText(field.last, value);
    await pump();
  }

  Future<void> key(LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await pump(160);
  }

  Future<void> open(String name, {String? outline}) async {
    final binding = LiveTestWidgetsFlutterBinding.instance;
    await binding.setSurfaceSize(_size);
    addTearDown(() => binding.setSurfaceSize(null));
    window(tester, _size);
    await loadFonts();
    run = await runCore(
      store: '',
      supervised: true,
      settings: {
        'audio': {'output': ''},
        'screens': [
          for (final name in ['LED', 'Broadcast', 'Stage'])
            {
              'id': name,
              'name': name,
              'width': 960,
              'height': 540,
              'fps': 30,
              'stage': name == 'Stage',
              'alpha': name == 'Broadcast',
              'premultiplied_alpha': false,
              'output': 'display:test-only',
            },
        ],
      },
    );
    client = CoreClient(
      Uri.parse('ws://127.0.0.1:${run.port}/api'),
      onSnapshot: (v) => show.onSnapshot(v),
      onEvent: (v) => show.onEvent(v),
      onTelemetry: (v) => show.onTelemetry(v),
    );
    show = ShowController(client);
    await client.start();
    addTearDown(client.close);
    await tester.pumpWidget(app(show));
    await until('initial snapshot', () => client.protocolMinor >= 26);
    await pump(260);
    expect(find.text('Prepare your first service'), findsOneWidget);
    expect(find.text('End of rundown'), findsNothing);
    await press('Add rundown');
    await type('Service name', 'First service');
    if (outline == null) {
      await type('First segment', name);
    } else {
      await tap('Start empty');
      await tap('Outline · $outline');
      expect(find.text('First segment'), findsNothing);
    }
    await tap('Create rundown');
    // The library event can arrive before the save reply closes the form and opens Edit.
    await until('saved rundown', () => show.lib.value.rundowns.isNotEmpty &&
        find.text('Create rundown').evaluate().isEmpty && find.byType(Storyboard).evaluate().isNotEmpty);
    expect(segment.name, name);
  }

  Future<void> goLive() async {
    expect(show.air.value.presentationId, isEmpty);
    await key(LogicalKeyboardKey.f12);
    if (find.text('Open in Live').evaluate().isNotEmpty) await tap('Open in Live');
    await key(LogicalKeyboardKey.space);
  }

  Future<String> importImage(String name, Color color) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 96, 54), ui.Paint()..color = color);
    final picture = recorder.endRecording();
    final image = await picture.toImage(96, 54);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    final file = await File('${run.dir.path}/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    return (await client.request(Request(importMedia: ImportMedia(path: file.path)))).done.id;
  }
}

/// The finished check says that every card is ready. Opens Readiness to read it and closes it again.
Future<void> _contentReady(_Booth b) async {
  await b.click(find.byType(HealthGauge), 'readiness');
  await b.until('every card ready', () => find.textContaining(RegExp(r'^Content · (\d+) of \1 cards? ready$')).evaluate().isNotEmpty);
  await b.key(LogicalKeyboardKey.escape);
}

/// Compare the actual editor request with an independent read of the settled
/// Live texture. The monitor composites transparent Broadcast pixels on black.
Future<void> _expectLiveFrames(_Booth b, RenderOutput preview) async {
  const screens = ['LED', 'Broadcast', 'Stage'];
  // A song entrance can take 1.8 s. Compare the settled texture after
  // that deadline, including when the same lyric was just taken again.
  await b.pump(preview.hasPlan() ? 1900 : 1100);
  final feeds = await (await b.reader).request(Request(setPreviews: SetPreviews(previews: [
    for (final id in screens) PreviewRequest(screenId: id, width: 960, height: 540, maxFps: 10),
  ])));
  expect(feeds.previews.previews, hasLength(screens.length));
  for (final (index, info) in feeds.previews.previews.indexed) {
    final id = screens[index];
    final live = ShmPreview.open(info);
    try {
      await b.until('two frames on $id', () => live.sequence > 1);
      final frame = live.latest()!;
      final draft = preview.deepCopy()..screenId = id..width = info.width;
      final reply = await b.client.request(Request(renderOutput: draft));
      final codec = await ui.instantiateImageCodec(Uint8List.fromList(reply.outputPicture.png));
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      image.dispose();
      expect(rgba.length, frame.length);
      // The live clock can tick between the two captures. Compare the whole
      // audience and broadcast pictures and both scripture pages on Stage.
      final start = id == 'Stage' ? info.width * 64 * 4 : 0;
      var ink = 0, largest = 0;
      for (var i = start; i < frame.length; i++) {
        if (i % 4 == 3) continue;
        if (frame[i] > 64) ink++;
        final difference = (rgba[i] - frame[i]).abs();
        if (difference > largest) largest = difference;
      }
      expect(ink, greaterThan(1000), reason: '$id must show words');
      expect(largest, lessThanOrEqualTo(id == 'Broadcast' ? 1 : 0), reason: 'Preview vs Live on $id');
    } finally {
      live.close();
    }
  }
}

void main() {
  final binding = LiveTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('A new church can start with an outline, add slides and keep the new segment rules', (tester) async {
    final b = _Booth(tester);
    await b.open('Announcements', outline: 'Sunday service');
    final doc = b.show.lib.value.rundowns.single;
    expect(doc.name, 'First service', reason: 'A typed name survives a change of source');
    expect(doc.segments, hasLength(8));
    expect(doc.segments.map((g) => g.id).toSet(), hasLength(8));
    expect(doc.segments.every((g) => g.id.isNotEmpty && g.items.isEmpty), isTrue);
    expect(doc.segments.first.receives, Receives.RECEIVES_ANNOUNCEMENTS);
    expect(doc.segments.first.media.advance && doc.segments.first.media.repeat, isTrue);
    expect(doc.segments.firstWhere((g) => g.name == 'Sermon').receives, Receives.RECEIVES_DECKS);
    expect(doc.segments.firstWhere((g) => g.name == 'Sermon').media.advance, isFalse);
    expect(b.show.air.value.presentationId, isEmpty);
    await b.tap('Announcements');
    await b.until('first destination', () => find.text('Destination · Announcements').evaluate().isNotEmpty);
    await b.importImage('Sunday bulletin', const Color(0xff284855));
    await b.tap('Sunday bulletin');
    await b.tap('Add to Announcements');
    await b.until('announcement saved', () => b.show.lib.value.rundowns.single.segments.first.items.isNotEmpty);
    final updated = b.show.lib.value.rundowns.single.segments;
    expect(updated.first.items.single.media.name, 'Sunday bulletin');
    expect(updated.first.media.advance && updated.first.media.repeat, isTrue);
    expect(updated.skip(1).every((g) => g.items.isEmpty), isTrue);
    expect(b.show.air.value.playingMedia, isNull);
    expect(tester.takeException(), isNull);
  }, skip: noCore != null);

  testWidgets('Naming a segment opens its own content picker after the booth assigns its ID', (tester) async {
    final b = _Booth(tester);
    await b.open('Opening');
    await b.tap('Add segment');
    await b.type('Segment name', 'Post-service');
    await b.press('Add');
    await b.until('new destination', () => find.text('Destination · Post-service').evaluate().isNotEmpty);
    expect(find.text('Posters & videos'), findsOneWidget);
    await b.importImage('Thank you', const Color(0xff235167));
    await b.tap('Thank you');
    await b.tap('Add to Post-service');
    await b.until('card only in the new segment', () => b.show.lib.value.rundowns.single.segments.last.items.isNotEmpty);
    final segments = b.show.lib.value.rundowns.single.segments;
    expect(segments.map((s) => s.name), ['Opening', 'Post-service']);
    expect(segments.first.items, isEmpty);
    expect(segments.last.items.single.media.name, 'Thank you');
    expect(b.show.air.value.playingMedia, isNull);
  }, skip: noCore != null);

  testWidgets('Rename a PDF sermon, its segment and service without replacing the file or restarting Live', (tester) async {
    final b = _Booth(tester);
    await b.open('Sermon');
    const raw = 'KHOTBAH_FINAL_REV-3_2026';
    const title = 'Kasih yang Memulihkan';
    final fixture = File('${Directory.current.parent.path}/tools/pptx-bench/decks/church30-libreoffice.pdf');
    final source = await fixture.copy('${b.run.dir.path}/$raw.pdf');
    final imported = (await b.client.request(Request(importDeck: ImportDeck(path: source.path, library: 'PPT')),
        timeout: const Duration(seconds: 60))).deckImported;
    expect(imported.slides, 30);
    final id = imported.presentationId;
    final c = b.show;
    await b.until('PDF in the library', () => c.lib.value.presentations.containsKey(id));
    expect(c.lib.value.presentations[id]!.name, raw);
    final doc = c.lib.value.rundowns.single.deepCopy();
    final original = Item(id: newId(), libraryCategory: 'PPT', operatorNote: 'Start after the reading',
        presentation: PresentationItem(presentationId: id, name: raw));
    doc.segments.first.items.add(original);
    await c.editRundown(doc);
    await b.click(find.descendant(of: find.byType(Storyboard), matching: find.text(raw)), raw);
    Future<void> rename(String action, String field, String value) async {
      await b.click(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == action), action);
      if (field == 'Card title') {
        final input = find.byWidgetPredicate((w) => w is MpTextField && w.name == field);
        final current = tester.widget<MpTextField>(input).controller.text;
        expect('Rename card · $current', action);
      }
      await b.type(field, value);
      await b.press('Save name');
    }
    await rename('Rename card · $raw', 'Card title', title);
    await b.until('saved title', () => b.segment.items.single.planningTitle == title);
    await rename('Rename segment · Sermon', 'Segment name', 'Message');
    await b.until('saved segment', () => b.segment.name == 'Message');
    await rename('Rename service · First service', 'Service name', 'Sunday morning');
    await b.until('saved service', () => c.lib.value.rundowns.single.name == 'Sunday morning');
    expect(b.segment.items.single, original.deepCopy()..planningTitle = title);
    await b.goLive();
    await b.until('PDF page one', () => c.air.value.presentationId == id && c.air.value.slide == 0);
    await b.key(LogicalKeyboardKey.space);
    await b.until('PDF page two', () => c.air.value.slide == 1);
    expect(find.text(title), findsWidgets);
    await b.key(LogicalKeyboardKey.f12);
    await rename('Rename card · $title', 'Card title', 'Grace');
    await b.until('title changed on air', () => b.segment.items.single.planningTitle == 'Grace');
    await b.tap('Undo');
    await b.until('title restored on air', () => b.segment.items.single.planningTitle == title);
    expect(b.segment.items.single, original.deepCopy()..planningTitle = title);
    expect(c.lib.value.presentations[id]!.name, raw);
    expect(await source.readAsBytes(), await fixture.readAsBytes());
    await b.key(LogicalKeyboardKey.f12);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await b.key(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    final palette = find.byType(SearchPalette);
    final field = find.descendant(of: palette, matching: find.byType(EditableText));
    await b.until('Live search', () => field.evaluate().isNotEmpty);
    await tester.enterText(field.first, '$raw.pdf');
    await b.pump(280);
    final result = find.descendant(of: palette, matching: find.text(title));
    await b.until('renamed card found by PDF filename', () => result.evaluate().isNotEmpty);
    await b.key(LogicalKeyboardKey.escape);
    expect(c.air.value.presentationId, id);
    expect(c.air.value.slide, 1);
    expect(tester.takeException(), isNull);
  }, skip: noCore != null);

  testWidgets('A saved layout can be previewed, restored and reopened without cueing a slide', (tester) async {
    final b = _Booth(tester);
    await b.open('Reading');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await b.key(LogicalKeyboardKey.digit4);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await b.until('preset editor', () => find.byType(EditCanvas).evaluate().isNotEmpty);
    RenderOutput draft() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280).request!;
    final look = draft().preset.look.deepCopy();
    final id = draft().screenId;
    ScreenDesign selected(LookInfo current) => current.screens.firstWhere((s) => s.screenId == id).design;
    Future<List<PresetVersion>> history() async => (await b.client.request(Request(
      getDisplayPresets: GetDisplayPresets(historyFor: look.id),
    ))).displayPresets.versions;
    // Save is disabled both during the request and after the booth confirms it.
    bool presetSaved() => find.byWidgetPredicate(
      (w) => w is MpButton && w.label == 'Save preset' && !w.busy && w.onPressed == null,
    ).evaluate().isNotEmpty;
    expect(await history(), isEmpty);
    await b.tap('Safe area');
    await b.type('Safe area · Left', '12');
    await b.key(LogicalKeyboardKey.tab);
    await b.tap('Limit text shrinking');
    await b.type('Minimum size', '86');
    await b.key(LogicalKeyboardKey.tab);
    expect(selected(draft().preset.look).minimumTextPercent, 86);
    expect(selected(draft().preset.look).safeMargins.first, closeTo(.12, .001));
    await b.press('Compare changes');
    await b.until('comparison', () => find.text('Saved layout').evaluate().isNotEmpty);
    expect(await history(), isEmpty);
    await b.press('Close comparison');
    await b.press('Save preset');
    await b.until('saved preset', () => presetSaved() && find.byType(EditCanvas).evaluate().isNotEmpty);
    final saved = await history();
    expect(saved.single.preset.look.id, look.id);
    if (b.client.protocolMinor >= 46) {
      expect(saved.single.hasBoothOffsetMinutes(), isTrue);
      // The core and this test run on one computer, so they share its time zone.
      if (Platform.isLinux) expect(saved.single.boothOffsetMinutes, DateTime.now().timeZoneOffset.inMinutes);
    }
    expect(selected(saved.single.preset.look).minimumTextPercent, 0);
    await b.click(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Preset options'), 'preset options');
    await b.tap('Previous versions');
    await b.until('open history', () => b.button('Open in editor').evaluate().isNotEmpty);
    await b.press('Open in editor');
    expect(selected(draft().preset.look).minimumTextPercent, 0);
    expect(await history(), hasLength(1));
    await b.press('Save preset');
    await b.until('restored preset', presetSaved);
    final latest = (await b.client.request(Request(getDisplayPresets: GetDisplayPresets()))).displayPresets;
    final active = latest.presets.firstWhere((p) => p.look.id == look.id);
    expect(selected(active.look).minimumTextPercent, 0);
    expect(selected(active.look).safeMargins, isEmpty);
    final restored = await history();
    expect(restored.length, 2);
    expect(selected(restored.first.preset.look).minimumTextPercent, 86);
    expect(b.show.air.value.presentationId, isEmpty);
    expect(b.show.liveSegment.value, isNull);
  }, skip: noCore != null);

  testWidgets('A scripture card can split and resize the verse, then play the exact saved pages', (tester) async {
    final b = _Booth(tester);
    await b.open('Reading');
    await b.tap('Add content');
    await b.tap('Songs');
    await b.tap('Scripture…');
    final search = find.descendant(of: find.byType(SearchPalette), matching: find.byType(EditableText));
    await b.until('scripture picker', () => search.evaluate().isNotEmpty);
    await tester.enterText(search.first, 'Yohanes 3:16');
    await b.click(find.descendant(of: find.byType(SearchPalette), matching: b.button('Add to Reading')), 'insert passage');
    await b.until('saved reading', () => b.segment.items.isNotEmpty);
    final id = b.segment.items.first.presentation.presentationId;
    final source = (await b.show.loadDoc(id))!;
    final original = source.order.map((r) => r.slide.elements.first.text.text.trim()).join(' ');
    await b.press('Verse layout');
    await b.until('editable screen', () => find.byType(EditCanvas).evaluate().isNotEmpty);
    // The actual booth measures the current output layouts before a manual override.
    await b.click(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith('Split verse:') == true), 'page count');
    await b.tap('Fit to all screens');
    await b.until('verse measured by the booth', () => b.show.note.value?.arg.startsWith('The verse fits') == true);
    expect(b.show.air.value.presentationId, isEmpty);
    if (b.button('Slide breaks').evaluate().any((e) => (e.widget as MpButton).selected)) await b.press('Slide breaks');
    for (final label in ['1 slide', '2 slides']) {
      await b.click(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith('Split verse:') == true), 'page count');
      await b.tap(label);
    }
    await b.press('Slide breaks');
    // Compact arrows expose the exact word and destination in the tooltip
    // and accessible name. Compare the advertised word with the saved text.
    final moveToSecond = RegExp(r'^Move “(.+)” to slide 2$');
    final forward = find.byWidgetPredicate((w) => w is MpButton && w.onPressed != null &&
        moveToSecond.hasMatch(w.semanticLabel ?? ''));
    await b.until('the word that moves to slide 2', () => forward.evaluate().length == 1);
    final arrow = tester.widget<MpButton>(forward);
    expect(arrow.tooltip, arrow.semanticLabel);
    final word = moveToSecond.firstMatch(arrow.semanticLabel!)!.group(1)!;
    await b.click(forward, 'move the last word to the next slide');
    expect(b.button('Move “$word” to slide 1'), findsOneWidget);
    await b.press('Slide breaks');
    // Use the visible handle. A different screen or text fit can move the box.
    final editor = find.byType(EditCanvas);
    final surface = tester.widget<EditCanvas>(editor);
    final text = surface.items[surface.selected!];
    expect(text.label, 'Verse text');
    final canvas = tester.getRect(editor);
    final handle = canvas.topLeft + text.rect.centerRight * (canvas.width / surface.size.width);
    await tester.dragFrom(handle, const Offset(-106, 0));
    await b.pump();
    double width() => tester.widget<EditCanvas>(editor).items[surface.selected!].rect.width;
    final narrowed = width();
    expect(narrowed, lessThan(text.rect.width));
    await b.click(find.byWidgetPredicate((w) => w is MpButton && w.onPressed != null &&
        w.tooltip?.startsWith('Undo display change') == true), 'Undo display change');
    expect(width(), closeTo(text.rect.width, .1));
    await b.press('Redo');
    expect(width(), closeTo(narrowed, .1));
    await b.tap('Stage');
    await b.tap('LED');
    await b.press('Back to rundown');
    await b.press('Keep editing');
    await b.press('Save to card');
    await b.until('saved layout', () => b.segment.items.first.presentation.hasDisplayOverride());
    final card = b.segment.items.first.presentation;
    final led = card.displayOverride.look.screens.singleWhere((s) => s.screenId == 'LED');
    expect(led.template.elements.first.text.rect[2], lessThan(1500));
    expect(card.slideRange.verses.single.afterCharacters, hasLength(1));
    final pages = source.orderForItem(card);
    expect(pages, hasLength(2));
    expect(pages.last.slide.elements.first.text.text.trim(), startsWith('$word '));
    expect(pages.map((r) => r.slide.elements.first.text.text.trim()).join(' '), original);
    expect(pages.map((r) => r.slide.elements.last.text.text), everyElement(contains('3:16')));
    await b.until('saved card preview', () => find.byType(DraftPicture).evaluate().isNotEmpty);
    // Editing a cut follows the receiving page. The rundown keeps that selection.
    Slide? previewSlide() => tester.widget<DraftPicture>(find.byType(DraftPicture).first).request?.slide;
    expect(previewSlide(), pages.last.slide);
    final second = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy();
    await b.press('Previous slide');
    await b.until('first saved page in preview', () => previewSlide() == pages.first.slide);
    final preview = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy();
    expect(preview.slide, pages.first.slide);
    await b.goLive();
    await b.until('first page', () => b.show.air.value.presentationId == id && b.show.air.value.slide == 0);
    expect(b.show.air.value.slides, 2);
    await _expectLiveFrames(b, preview);
    await b.key(LogicalKeyboardKey.space);
    await b.until('second page', () => b.show.air.value.slide == 1);

    final item = b.show.liveItem!; // The segment heading precedes the card.
    Future<void> splitOnAir(int count) async {
      await b.key(LogicalKeyboardKey.f12);
      await b.press('Verse layout');
      await b.click(find.byWidgetPredicate((w) => w is MpButton &&
          w.semanticLabel?.startsWith('Split verse:') == true), 'the live verse can be split');
      await b.tap(count == 1 ? '1 slide' : '$count slides');
      await b.press('Save to card');
      await b.until('saved breaks on the active verse', () =>
          b.show.air.value.revisedSlide == 0 && b.show.gridOrder(item, id).length == count);
      await b.until('saved preview', () => find.byType(DraftPicture).evaluate().isNotEmpty);
      await b.key(LogicalKeyboardKey.f12);
      await b.until('previous version remains on air', () => find.textContaining('The previous version is on air').evaluate().isNotEmpty);
    }

    await splitOnAir(1);
    expect(b.show.air.value.slide, 1);
    expect(b.show.orderOf(item, id), hasLength(2));
    expect(b.show.gridOrder(item, id).single.slide.elements.first.text.text, original);
    await _expectLiveFrames(b, second);
    final updated = find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.revised);
    expect(updated, findsOneWidget);
    await b.click(updated, 'take the new version on the same card');
    await b.until('one new page on air', () => b.show.air.value.revisedSlide == null &&
        b.show.air.value.slides == 1 && b.show.air.value.slide == 0);
    expect(b.show.note.value?.arg, isNot(contains('Select this slide again')));
    expect(b.show.air.value.presentationId, id);
    expect(updated, findsNothing);
    final joined = preview.deepCopy()..slide = b.show.orderOf(item, id).single.slide..clearNext();
    await _expectLiveFrames(b, joined);

    await splitOnAir(3);
    expect(b.show.air.value.slides, 1);
    expect(b.show.next?.index, 1);
    await b.key(LogicalKeyboardKey.space);
    await b.until('Space uses the new page count', () => b.show.air.value.slides == 3 && b.show.air.value.slide == 1);
    expect(b.show.air.value.revisedSlide, isNull);
    expect(b.show.air.value.presentationId, id);
    final expanded = b.show.orderOf(item, id);
    expect(expanded.map((page) => page.slide.elements.first.text.text.trim()).join(' '), original);
    final liveSecond = preview.deepCopy()..slide = expanded[1].slide..next = expanded[2].slide;
    await _expectLiveFrames(b, liveSecond);

    // A typography edit alone leaves the same page number and text. Verify
    // the actual pixels before and after the click instead of a cursor move.
    await b.key(LogicalKeyboardKey.f12);
    await b.press('Verse layout');
    await b.press('Bold');
    await b.press('Save to card');
    await b.until('type change pending on page two', () => b.show.air.value.revisedSlide == 1);
    await b.until('new type in the card preview', () {
      if (find.byType(DraftPicture).evaluate().isEmpty) return false;
      final picture = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request;
      return picture != null && picture.preset.look != liveSecond.preset.look;
    });
    final styled = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy()
      ..slide = expanded[1].slide..next = expanded[2].slide;
    bool bold(RenderOutput draft) => draft.preset.look.screens.singleWhere((s) => s.screenId == 'LED')
        .template.elements.first.text.bold;
    expect(bold(styled), !bold(liveSecond));
    await b.key(LogicalKeyboardKey.f12);
    await _expectLiveFrames(b, liveSecond);
    await b.click(updated, 'reselect the same verse page with the new type');
    await b.until('same page, new layout', () => b.show.air.value.revisedSlide == null);
    expect(b.show.air.value.slide, 1);
    expect(b.show.air.value.presentationId, id);
    await _expectLiveFrames(b, styled);
  }, skip: noCore != null);

  Future<_Booth> songCard(WidgetTester tester, {String? first}) async {
    final b = _Booth(tester);
    await b.open('Songs');
    final song = Presentation(id: newId(), name: 'Lagu Pagi', library: 'Song', groups: [
      Group(id: newId(), name: 'Bait 1', slides: [
        for (final text in [first ?? 'Pada pagi hari kami datang kepada-Mu membawa pujian dan syukur', 'Hari ini kami berkumpul bersama'])
          Slide(id: newId(), size: [1920, 1080], enabled: true, elements: [
            pb.Element(text: TextBox(text: text, font: 'Noto Sans', size: 94, color: [1, 1, 1, 1],
              rect: [190, 120, 1540, 660], align: pb.Align.ALIGN_CENTER, valign: VAlign.V_ALIGN_MIDDLE)),
          ]),
      ]),
    ]);
    await b.client.request(saveNew(song));
    await b.until('saved song', () => b.show.lib.value.presentations.containsKey(song.id));
    final plan = b.show.lib.value.rundowns.first.deepCopy();
    // These comparisons read two different clocks. Pick a still on the card
    // so every pixel, including the area behind the words, must match exactly.
    // draft_output tests the automatic moving scene at identical timestamps.
    final still = await b.importImage('Night', const Color(0xff0a1420));
    plan.segments.first.items.add(Item(id: newId(), presentation: PresentationItem(
      name: song.name, presentationId: song.id, backgroundPath: still)));
    await b.show.editRundown(plan);
    await b.until('song in rundown', () => b.segment.items.isNotEmpty);
    // The picker can also list this song. Open the card already in the rundown.
    await b.click(find.descendant(of: find.byType(Storyboard), matching: find.text(song.name)), song.name);
    await b.until('card preview', () => find.byType(DraftPicture).evaluate().isNotEmpty);
    return b;
  }

  testWidgets('A missing Next target clears the previous picture and recovers without changing Live', (tester) async {
    final b = await songCard(tester);
    await b.goLive();
    await b.until('the first line and its next slide', () => b.show.air.value.slide == 0 && b.show.next?.index == 1);
    final live = b.show.air.value, next = b.show.next!.commands;
    Future<PreviewInfo> request(List<LiveCommand> commands) async {
      final reply = await (await b.reader).request(Request(setPreviews: SetPreviews(previews: [
        PreviewRequest(screenId: 'LED', width: 320, height: 180, next: commands, maxFps: 15),
      ])));
      return reply.previews.previews.single;
    }

    final info = await request(next);
    final monitor = ShmPreview.open(info);
    addTearDown(monitor.close);
    Future<Uint8List> picture() async {
      final start = monitor.sequence;
      await b.until('two new frames of Next', () => monitor.sequence >= start + 2);
      return monitor.latest()!;
    }

    final before = await picture();
    expect((await request([LiveCommand(goItem: 900)])).name, info.name);
    final cleared = await picture();
    expect(frameDiff(before, cleared), greaterThan(1));
    for (var i = 0; i < cleared.length; i += 4) {
      if (cleared[i] + cleared[i + 1] + cleared[i + 2] != 0) fail('Next still shows the old card');
    }
    expect((await request(next)).name, info.name);
    expect(frameDiff(before, await picture()), 0);
    expect(b.show.air.value.presentationId, live.presentationId);
    expect(b.show.air.value.slide, live.slide);
  }, skip: noCore != null);

  testWidgets('An approved lyric stays off air until the same slide is selected again', (tester) async {
    final b = await songCard(tester, first: 'Mari bernyanyi bersama');
    final song = b.segment.items.first.presentation.presentationId;
    final old = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy();
    await b.goLive();
    await b.until('first line on air', () => b.show.air.value.presentationId == song && b.show.air.value.slide == 0);
    final item = b.show.liveItem!;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await b.until('edit the live song', () => find.byType(LyricsEditor).evaluate().isNotEmpty);
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    final field = tester.getRect(find.byType(LyricsEditor));
    final text = edit.field.text.replaceFirst('bernyanyi', 'berdoa');
    edit.field.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.indexOf('berdoa') + 6));
    await b.pump(1200);
    expect(tester.getRect(find.byType(LyricsEditor)), field, reason: 'the live actions keep the caret in place');
    expect(b.show.air.value.revisedSlide, isNull);
    expect(b.show.gridOrder(item, song).first.slide, old.slide);
    await b.press('Save without showing');
    // The updated Live position can arrive while the revised document is still loading.
    await b.until('live draft saved, old frame held', () => b.show.air.value.revisedSlide == 0 &&
        b.show.gridOrder(item, song).firstOrNull?.slide.elements.first.text.text.contains('berdoa') == true);
    final saved = b.show.gridOrder(item, song).first.slide;
    expect(saved.id, old.slide.id);
    expect(b.show.onAirSlide?.slide, old.slide, reason: 'monitor text must still describe the original frame');
    await b.key(LogicalKeyboardKey.f12);
    // Renaming an output reloads the library snapshot. The saved text is
    // still for the next take, even when another client changes the screens.
    final settings = (await b.client.request(Request(getSetup: GetSetup()))).setup.settings.deepCopy();
    settings.screens.firstWhere((s) => s.id == 'LED').name = 'Main LED';
    await b.client.request(Request(setSettings: SetSettings(settings: settings)));
    await b.until('the renamed output', () => b.show.lib.value.screens.any((s) => s.name == 'Main LED'));
    await _expectLiveFrames(b, old);
    expect(b.show.air.value.revisedSlide, 0);
    await b.click(find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.revised), 'show the approved lyric');
    await b.until('new text on the same slide', () => b.show.air.value.revisedSlide == null);
    expect(b.show.air.value.slide, 0);
    expect(b.show.liveItem, item);
    expect(b.show.onAirSlide?.slide, saved);
    await _expectLiveFrames(b, old.deepCopy()..slide = saved);
  }, skip: noCore != null);

  // The booth verifies access to the online catalog before it measures
  // the text. Only the connection check leaves the booth.
  testWidgets('A live lyric split keeps the frame and takes the saved words on the same card', (tester) async {
    const words = 'Pagi ini kami datang\nMembawa hati bersyukur\nBersama seluruh jemaat\nKami berseru kepada-Mu\n'
        'Damai sejahtera-Mu\nMenyatukan hati kami\nDalam gelap Kau tetap dekat\nMenuntun kami pulang';
    final b = await songCard(tester, first: words);
    final song = b.segment.items.first.presentation.presentationId;
    final original = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy();
    await b.goLive();
    await b.until('opening lyric', () => b.show.air.value.presentationId == song && b.show.air.value.slide == 0);
    final item = b.show.liveItem!;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await b.press('Review options');
    await b.tap('Fit lyrics to slides');
    await b.until('operator can review the split', () => find.textContaining('The current slide stays on air.').evaluate().isNotEmpty);
    await b.press('Apply breaks');
    await b.until('confirmed split with old frame', () => b.show.air.value.revisedSlide == 0 &&
        b.show.gridOrder(item, song).length > 2);
    final saved = b.show.gridOrder(item, song);
    expect(saved.take(saved.length - 1).map((page) => page.slide.elements.first.text.text).join('\n'), words);
    expect(b.show.air.value.slides, 2);
    await _expectLiveFrames(b, original.deepCopy()..next = saved[1].slide);
    await b.key(LogicalKeyboardKey.f12);
    await b.click(find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.revised), 'repeat first lyric');
    await b.until('first fragment is on air', () => b.show.air.value.revisedSlide == null &&
        b.show.air.value.slides == saved.length && b.show.air.value.slide == 0);
    await _expectLiveFrames(b, original.deepCopy()..slide = saved.first.slide..next = saved[1].slide);
    await b.key(LogicalKeyboardKey.arrowRight);
    await b.until('second fragment on the same card', () => b.show.air.value.slide == 1 && b.show.liveItem == item);
    await _expectLiveFrames(b, original.deepCopy()..slide = saved[1].slide..next = saved[2].slide);
  }, skip: noCore != null || env['MYPRESENTER_ONLINE_LYRICS'] != '1');

  testWidgets('Timing in Live follows the booth, skips one segment, restores it and prepares a take', (tester) async {
    final b = await songCard(tester);
    final c = b.show;
    final draft = c.lib.value.rundowns.first.deepCopy();
    final card = draft.segments.first.items.single;
    Item copy(String name) => card.deepCopy()..id = newId()..planningTitle = name..durationSeconds = 120;
    final middle = copy('Reading'), last = copy('Blessing');
    draft.segments.addAll([
      Segment(id: newId(), name: 'Bible', items: [middle]),
      Segment(id: newId(), name: 'Close', items: [last]),
    ]);
    await c.editRundown(draft);
    await b.until('three segments', () => c.lib.value.rundowns.first.segments.length == 3);
    await b.goLive();
    await b.until('clock on the opening song', () => ServiceTiming.from(c)?.card.id == card.id);
    final first = c.liveSegment.value!.itemStarted;
    await b.tap('Service timing');
    await b.press('Plan card durations');
    await b.type('Planned card durations · Lagu Pagi', '3:60');
    expect(b.button('Save durations'), findsNothing);
    await b.type('Planned card durations · Lagu Pagi', '3:30');
    await b.press('Save durations');
    await b.until('plan from operator', () => ServiceTiming.from(c)?.planned == 210);
    Future<void> openClock() => b.click(find.textContaining('Est. finish').first, 'estimate in the rundown rail');
    await openClock();
    await b.press('Add 15 min');
    await b.until('extra time only for this card', () => ServiceTiming.from(c)?.estimate == 1110);
    expect(b.segment.items.single.durationSeconds, 210);
    await b.press('Update estimate');
    await b.type('Time left (minutes)', '7:30');
    await b.press('Set time left');
    await b.until('seven minutes thirty remaining', () {
      final time = ServiceTiming.from(c)!;
      return (time.estimate! - time.elapsed - 450).abs() < 3;
    });
    await b.press('Use planned duration');
    await b.until('reset time', () => ServiceTiming.from(c)?.estimate == 210);
    await b.press('Skip this segment · Bible');
    await b.until('skip visible to all operators', () => c.skipped.value.contains(middle.id));
    expect(ServiceTiming.from(c)?.laterSegments, 1);
    await b.press('Restore segment · Bible');
    await b.until('restore', () => c.skipped.value.isEmpty);
    await b.press('Skip this segment · Bible');
    await b.until('second omission', () => c.skipped.value.contains(middle.id));
    expect(c.liveSegment.value!.itemStarted, first);
    expect(c.air.value.slide, 0);
    await b.press('End this segment…');
    await b.press('Cue for Space');
    expect(c.cue.value?.commands.single.goItemId, last.id);
    expect(c.liveSegment.value!.itemStarted, first);
    await b.key(LogicalKeyboardKey.space);
    await b.until('explicitly prepared destination', () => ServiceTiming.from(c)?.card.id == last.id);
    expect(c.done.value.contains(flat(c.lib.value.rundowns.first).ids.indexOf(middle.id)), isFalse);
    expect(c.liveSegment.value!.hasEstimatedSeconds(), isFalse);
    expect(ServiceTiming.from(c)?.laterSegments, 0);
    expect(tester.takeException(), isNull);
  }, skip: noCore != null);

  testWidgets('A booth rule change reaches the open card and matches Live on all outputs', (tester) async {
    final b = await songCard(tester);
    final settings = (await b.client.request(Request(getSetup: GetSetup()))).setup.settings.deepCopy();
    const lyrics = ContentKind.CONTENT_KIND_LYRICS;
    settings.auto = AutoSettings(on: true, choices: [
      KindChoice(kind: lyrics, name: 'Ayat'),
      KindChoice(kind: lyrics, screenId: 'Stage', name: 'Khotbah'),
    ]);
    await b.client.request(Request(setSettings: SetSettings(settings: settings)));
    final list = (await b.client.request(Request(getLooks: GetLooks()))).looks;
    expect(list.hasEffectiveAuto(), isTrue);
    expect(list.effectiveAuto.choices, containsAll(settings.auto.choices));
    RenderOutput? request() => tester.widget<DraftPicture>(find.byType(DraftPicture).first).request;
    await b.until('changed audience and stage defaults', () =>
        request()?.preset.look.name == 'Ayat' && request()?.preset.stage.name == 'Khotbah');
    final preview = request()!.deepCopy();
    await b.goLive();
    await b.until('both defaults on air', () => b.show.air.value.look == 'Ayat' && b.show.air.value.stage['Stage'] == 'Khotbah');
    await _expectLiveFrames(b, preview);
  }, skip: noCore != null);

  testWidgets('Lyrics in the editor match the program, Broadcast and Stage pixels', (tester) async {
    final b = await songCard(tester);
    final song = b.show.doc(b.segment.items.first.presentation.presentationId)!.presentation;
    await b.press('Edit lyrics');
    await b.until('lyrics preview', () => find.byType(DraftPicture).evaluate().isNotEmpty);
    final preview = tester.widget<DraftPicture>(find.byType(DraftPicture).first).request!.deepCopy();
    expect(preview.slide.id, song.groups.first.slides.first.id);
    await b.tap('Back to rundown');
    await b.goLive();
    await b.until('song on air', () => b.show.air.value.presentationId == song.id);
    await _expectLiveFrames(b, preview);
  }, skip: noCore != null);

  testWidgets('Readiness recovers after replacing a damaged poster, then timing repeats without restarting the countdown', (tester) async {
    final b = _Booth(tester);
    await b.open('Announcements');
    await b.importImage('Welcome', const Color(0xff568ad3));
    await b.importImage('Service', const Color(0xffcb683d));
    await b.tap('Add media');
    await b.tap('Welcome');
    await b.tap('Add to Announcements');
    await b.until('first picture', () => b.segment.items.isNotEmpty);
    expect(find.text('Picture advance'), findsNothing);
    await b.press('Music, background & countdown, Announcements');
    expect(find.text('Seconds per slide'), findsNothing);
    await b.tap('Play automatically');
    expect(find.text('For a different duration, use Picture advance on the picture card'), findsOneWidget);
    await b.type('Seconds per slide', '2');
    await b.press('Save segment');
    await b.until('autoplay enabled', () => b.segment.media.advance);
    expect(find.textContaining('Advance after 2 s'), findsNothing);
    await b.tap('Picture advance');
    expect(find.text('The last slide stays on screen until you go to the next segment'), findsOneWidget);
    await b.tap('Use segment timing · 2 s');
    await b.tap('After a set time');
    await b.type('Image duration (s)', '3');
    await b.press('Apply to card');
    await b.until('three seconds', () => b.segment.items.first.media.playback.imageSeconds == 3);
    final original = b.segment.items.first;
    final file = File(original.media.path);
    expect(file.absolute.path, startsWith(b.run.dir.path));
    await file.writeAsBytes([0, 0, 0]);
    await b.click(find.byType(HealthGauge), 'readiness');
    await b.press('Check again');
    await b.until('one blocked card', () => find.text('1 to fix').evaluate().isNotEmpty);
    expect(find.text('Content · 0 of 1 card ready'), findsOneWidget);
    expect(find.text('Find file…'), findsOneWidget);
    await b.key(LogicalKeyboardKey.escape);
    expect(find.byType(CheckPanel), findsNothing);
    await b.press('Replace file');
    await b.tap('Service');
    await b.press('Replace file');
    await b.until('replacement', () => b.segment.items.first.media.name == 'Service');
    expect(b.segment.items.first.id, original.id);
    expect(b.segment.items.first.media.playback.imageSeconds, 3);
    await _contentReady(b);
    // Return through the inspector, without opening a second category menu.
    await b.tap('Add content');
    await b.until('the selected announcement opens its media shelf', () => find.text('Posters & videos').evaluate().isNotEmpty);
    await b.until('initial media list', () => find.text('Welcome').evaluate().isNotEmpty);
    await b.type('Library', 'Nex');
    expect(find.text('Welcome'), findsNothing);
    // The import is outside the picker. The reliable event must refresh the
    // open list without clearing the query, even if it had no matches.
    await b.importImage('Next', const Color(0xff379f60));
    await b.until('new media in the open picker', () => find.text('Next').evaluate().isNotEmpty);
    expect(find.text('Welcome'), findsNothing);
    expect(b.segment.items, hasLength(1));
    await b.tap('Next');
    await b.tap('Add to Announcements');
    await b.until('second picture', () => b.segment.items.length == 2);
    await b.segmentMenu();
    expect(find.text('Seconds per slide'), findsOneWidget);
    await b.tap('Play automatically');
    await b.press('Save segment');
    await b.until('timing hidden', () => !b.segment.media.advance && find.text('Picture advance').evaluate().isEmpty);
    expect(b.segment.items.first.media.playback.imageSeconds, 3);
    expect(b.segment.media.seconds, 2);
    await b.segmentMenu();
    await b.tap('Play automatically');
    await b.tap('Repeat segment');
    await b.tap('Countdown');
    await b.tap('Show countdown');
    final surface = find.byType(EditCanvas).last;
    final scene = tester.widget<EditCanvas>(surface);
    final picture = find.ancestor(of: surface, matching: find.byType(DraftPicture));
    DraftPicture preview() => tester.widget<DraftPicture>(picture.first);
    final originalTimer = preview().request!.segment.countdown.deepCopy();
    final scale = tester.getSize(surface).width / scene.size.width;
    final cursor = await tester.startGesture(tester.getTopLeft(surface) + scene.items.last.rect.center * scale);
    await cursor.moveBy(const Offset(-34, -20));
    await b.pump();
    expect(preview().dragging, isTrue);
    expect(preview().request!.segment.countdown, isNot(originalTimer));
    await cursor.cancel();
    await b.pump();
    expect(preview().request!.segment.countdown, originalTimer);
    expect(b.segment.media.hasCountdown(), isFalse);
    await b.type('Duration (mm:ss)', '15:00');
    await b.press('Save segment');
    await b.until('saved countdown', () => b.segment.media.hasCountdown());
    expect(b.segment.media.countdown.seconds, 900);
    expect(b.segment.media.seconds, 2);
    expect(b.segment.media.repeat, isTrue);
    await b.goLive();
    await b.until('first picture', () => b.show.liveSegment.value?.itemId == original.id);
    final initial = b.show.liveSegment.value!.countdown.remaining;
    if (b.show.core.protocolMinor >= 47) {
      await b.press('Segment controls');
      await b.press('Hide countdown');
      await b.until('countdown hidden', () => b.show.liveSegment.value?.countdownHidden == true);
      expect(b.show.liveSegment.value!.countdownVisible, isFalse);
      expect(b.show.liveSegment.value!.countdown.running, isTrue);
    }
    await b.until('second picture', () => b.show.liveSegment.value?.itemId == b.segment.items.last.id);
    await b.until('repeat', () => b.show.liveSegment.value?.itemId == original.id);
    expect(b.show.liveSegment.value!.countdown.remaining, lessThan(initial - 2));
    if (b.show.core.protocolMinor >= 47) {
      expect(b.show.liveSegment.value!.countdownHidden, isTrue);
      final remaining = b.show.liveSegment.value!.countdown.remaining;
      await b.press('Segment controls');
      await b.press('Show countdown');
      await b.until('countdown revealed', () => b.show.liveSegment.value?.countdownVisible == true);
      expect(b.show.liveSegment.value!.countdown.remaining, lessThanOrEqualTo(remaining));
      expect(b.show.liveSegment.value!.countdown.remaining, greaterThan(0));
    }
  }, skip: noCore != null);
  testWidgets('A linked countdown follows changes to the service time, while a fixed time stays independent', (tester) async {
    final b = _Booth(tester);
    await b.open('Announcements');
    expect(b.client.protocolMinor, greaterThanOrEqualTo(27));
    await b.importImage('Doors', const Color(0xff2c4951));
    await b.key(LogicalKeyboardKey.escape);
    await b.tap('Add content');
    await b.until('the only segment opens directly on its media', () => find.text('Posters & videos').evaluate().isNotEmpty);
    await b.tap('Doors');
    await b.tap('Add to Announcements');
    await b.until('announcement saved', () => b.segment.items.isNotEmpty);

    Future<void> timer() async {
      await b.segmentMenu();
      await b.tap('Countdown');
    }
    Future<void> reschedule(String value) async {
      await b.press('Service details');
      await b.type('Start time', value);
      await b.press('Save changes');
    }

    await timer();
    await b.tap('Show countdown');
    await b.tap('Duration');
    await b.tap('Follow the service start time');
    expect(find.text('Set the service start time to show this countdown'), findsOneWidget);
    await b.type('Service start (hh:mm)', '08:00');
    await b.press('Save segment');
    await b.until('linked schedule', () => b.segment.media.countdown.followServiceStart);
    expect(b.show.lib.value.rundowns.single.startMinute, 480);
    expect(b.segment.media.countdown.targetMinute, 480);
    await reschedule('10:15');
    await b.until('rescheduled timer', () => b.segment.media.countdown.targetMinute == 615);
    await b.press('Service details');
    await b.type('Start time', '');
    expect(find.text('Scheduled countdowns stay off until you set the start time'), findsOneWidget);
    await b.press('Save changes');
    await b.until('linked countdown suspended', () => !b.segment.media.countdown.hasTargetMinute());
    await b.click(find.byType(HealthGauge), 'readiness');
    await b.tap('Set the service start time to show this countdown');
    await b.type('Service start (hh:mm)', '09:45');
    await b.press('Save segment');
    await b.until('repaired from the finding', () => b.segment.media.countdown.targetMinute == 585);
    await _contentReady(b);
    await timer();
    await b.tap('Follow the service start time');
    await b.tap('Specific time');
    await b.type('End time today (hh:mm)', '10:05');
    await b.press('Save segment');
    await b.until('independent timer', () => !b.segment.media.countdown.followServiceStart);
    await reschedule('10:30');
    await b.until('new service time', () => b.show.lib.value.rundowns.single.startMinute == 630);
    expect(b.segment.media.countdown.targetMinute, 605);
    expect(b.show.air.value.playingMedia, isNull);
    expect(b.show.liveSegment.value, isNull);
    await b.goLive();
    await b.until('countdown on air', () => b.show.liveSegment.value?.hasCountdown() == true);
    expect(b.show.liveSegment.value!.media.countdown.targetMinute, 605);
  }, skip: noCore != null);
}
