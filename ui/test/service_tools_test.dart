import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/app.dart' show MpApp;
import 'package:mypresenter_ui/api/pb/api.pb.dart' as pb;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/editors/canvas.dart' show EditCanvas;
import 'package:mypresenter_ui/editors/entrance.dart';
import 'package:mypresenter_ui/editors/fields.dart' show slidePosition;
import 'package:mypresenter_ui/editors/look_editor.dart' show speakerPosition;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/editors/output_preview.dart' show CardLayoutLink;
import 'package:mypresenter_ui/l10n/strings.dart' show S;
import 'package:mypresenter_ui/show/output_status.dart' show confirmedCue;
import 'package:mypresenter_ui/show/slide_tile.dart' show MpCard, SlideTile;
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/state/slides.dart' show deckPageCount, slidesInOrder;

import 'editors_fixture.dart' show editorLooks;
import 'editors_test.dart' show editorsLoaded, toScreens;
import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

pb.Presentation deck(String id, String name, List<String> pages) => pb.Presentation(
  id: id,
  name: name,
  library: 'PPT',
  deck: pb.DeckImport(pictures: pb.DeckPictures.DECK_PICTURES_PDF, file: '$name.pdf'),
  groups: [
    group('slides', 'Slides', [
      for (final (i, text) in pages.indexed)
        pb.Slide(
          id: '$id-$i',
          size: [1920, 1080],
          enabled: true,
          elements: [
            pb.Element(
              image: pb.Image(path: 'imports/$id-$i.png', opacity: 1, rect: [0, 0, 1920, 1080]),
            ),
          ],
          sourceText: pb.SourceText(paragraphs: [text]),
        ),
    ]),
  ],
);

class _SlowDeckCore extends FakeCore {
  Completer<void>? gate;
  @override
  Future<pb.Response> request(pb.Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasImportDeck() && gate != null) await gate!.future;
    return super.request(r, timeout: timeout);
  }
}

void main() {
  const booth = Size(1366, 768);
  setUpAll(loadFonts);
  for (final animated in [false, true]) {
    final kind = animated ? 'animated Canva pages' : '15 PNG slides';
    testWidgets('Insert a video between slides 5 and 6 and undo for $kind', (t) async {
      window(t, booth);
      final name = animated ? 'Sermon with animations' : '15 PNG slides';
      final labels = [for (var n = 1; n <= 15; n++) ...['$n', if (animated && (n == 2 || n == 5)) '$n.1']];
      final source = deck('r', name, labels);
      if (!animated) {
        source.clearDeck();
      } else {
        source.deck.pictures = pb.DeckPictures.DECK_PICTURES_CANVA;
        source.groups.single.slides.first.enabled = false;
        for (final (i, slide) in source.groups.single.slides.indexed) {
          slide..id = 'canva-r-s$i'..label = labels[i];
        }
      }
      final initial = sundayRundownSnapshot();
      initial.presentations.removeWhere((p) => p.id == 'r');
      initial.presentations.add(pb.PresentationSummary(id: 'r', name: name, library: 'PPT', revision: Int64.ONE, slides: labels.length));
      final original = initial.rundowns.first.segments[2].items[1]
        ..planningTitle = name
        ..libraryCategory = 'PPT'
        ..durationSeconds = 120;
      original.presentation.name = name;
      final core = FakeCore()..protocolMinor = animated ? 58 : 60;
      var imported = false;
      final show = ShowController(core);
      final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
      final edits = <pb.Rundown>[];
      core.answer = (r) {
        if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
        if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
          return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
        }
        if (r.hasImportMedia()) {
          expect(r.importMedia, pb.ImportMedia(driveUrl: 'https://drive.google.com/file/d/TestVideo123/view', driveKind: 'video', background: false));
          imported = true;
          return pb.Response(done: pb.Done(id: 'films/story.mp4'));
        }
        if (r.hasListMedia()) {
          return pb.Response(mediaShelf: pb.MediaShelf(assets: [
            pb.MediaAsset(name: 'Welcome', path: 'photo.jpg', foreground: true),
            pb.MediaAsset(name: 'Backdrop', path: 'back.mp4', video: true, background: true),
            pb.MediaAsset(name: 'Missing', path: 'lost.mp4', video: true, missing: true),
            if (animated || imported) pb.MediaAsset(name: 'Kesaksian', path: 'films/story.mp4', video: true, foreground: true),
          ]));
        }
        if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
        if (r.hasEditRundown()) {
          final next = r.editRundown.replace.deepCopy()..revision = r.editRundown.baseRevision + 1;
          edits.add(next);
          show.onEvent(pb.Event(rundownChanged: pb.RundownChanged(id: next.id, revision: next.revision, rundown: next)));
          return pb.Response(done: pb.Done(id: next.id, revision: next.revision));
        }
        return null;
      };
      show.onSnapshot(initial);
      show.onTelemetry(rundownTelemetry(slide: 0));
      await t.pumpWidget(app(show));
      await t.pumpAndSettle();
      await key(t, LogicalKeyboardKey.f12);
      await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text(name)).first);
      Future<void> open() async {
        await tap(t, find.byKey(const ValueKey('arrangeSequence')));
        expect(find.text('Backdrop'), findsNothing);
        expect(find.text('Kesaksian'), animated || imported ? findsWidgets : findsNothing);
      }
      await open();
      if (!animated) {
        final drive = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Import from Google Drive'));
        await tap(t, drive);
        await key(t, LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(imported, isFalse);
        await tap(t, drive);
        final field = find.byType(EditableText).last;
        expect(t.widget<EditableText>(field).focusNode.hasFocus, isTrue);
        await t.enterText(field, 'https://drive.google.com/file/d/TestVideo123/view');
        await tap(t, find.text('Import').hitTestable());
        expect(imported, isTrue);
        expect(find.text('Kesaksian'), findsWidgets);
        expect(edits, isEmpty);
      }
      await key(t, LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(edits, isEmpty);
      expect(find.text('Kesaksian'), findsNothing);
      await open();
      final where = find.byKey(ValueKey('piece-${animated ? 'canva-r-s5' : 'r-4'}'));
      await t.ensureVisible(where);
      await t.pumpAndSettle();
      if (!animated) {
        final start = t.getCenter(find.text('Kesaksian')), end = t.getCenter(where) + const Offset(28, 0);
        final mouse = await t.startGesture(start, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(start, end, .4)!);
        await t.pump();
        await mouse.moveTo(end);
        await t.pump();
        await mouse.up();
      } else {
        await tap(t, find.text('Continue automatically when the video ends'));
        Focus.of(t.element(find.text('Kesaksian'))).requestFocus();
        await t.pump();
        await key(t, LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        Focus.of(t.element(find.descendant(of: where, matching: find.text('5')))).requestFocus();
        await t.pump();
        await key(t, LogicalKeyboardKey.enter);
      }
      await t.pumpAndSettle();
      final items = edits.single.segments[2].items;
      expect(items.length, 5);
      expect(items[1].id, original.id);
      expect(items[1].presentation.slideRange.lastSlideId, animated ? 'canva-r-s6' : 'r-4');
      expect(items[3].presentation.slideRange.firstSlideId, animated ? 'canva-r-s7' : 'r-5');
      expect(items[3].presentation.presentationId, 'r');
      expect(items[1].durationSeconds + items[3].durationSeconds, 120);
      expect(items[2].media.path, 'films/story.mp4');
      expect(items[2].media.playback.onEnd, animated ? pb.MediaEnd.MEDIA_END_HOLD : pb.MediaEnd.MEDIA_END_NEXT);
      expect(items[2].libraryCategory, 'Media');
      expect(find.text(animated ? 'Slides 2–5' : 'Slides 1–5'), findsWidgets);
      expect(find.text('Slides 6–15'), findsWidgets);
      expect(show.note.value?.onUndo, isNotNull);
      expect(items[1].sequenceId, isNotEmpty);
      expect(items[1].sequenceId, items[2].sequenceId);
      expect(items[1].sequenceId, items[3].sequenceId);
      if (!animated) {
        await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Move later')).last);
        expect(edits.last.segments[2].items[1].presentation.slideRange.lastSlideId, 'r-5');
        await key(t, LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        // The inserted clip also opens the same grid, with the clip selected.
        await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Kesaksian')).first);
        await open();
        expect(find.byKey(ValueKey('piece-${items[2].id}')), findsOneWidget);
        expect(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Remove Kesaksian')), findsOneWidget);
        final two = find.byKey(const ValueKey('piece-r-1'));
        final three = find.byKey(const ValueKey('piece-r-2'));
        final start = t.getCenter(two), end = t.getCenter(three) + const Offset(28, 0);
        final mouse = await t.startGesture(start, kind: PointerDeviceKind.mouse);
        await mouse.moveTo(Offset.lerp(start, end, .4)!);
        await t.pump();
        await mouse.moveTo(end);
        await t.pump();
        await mouse.up();
        await t.pumpAndSettle();
        final moved = edits.last.segments[2].items;
        expect(moved[1].presentation.slideRange.slideOrder.take(3), ['r-0', 'r-2', 'r-1']);
        expect(moved[3].presentation.slideRange.slideOrder, moved[1].presentation.slideRange.slideOrder);
        expect(source.groups.single.slides[1].id, 'r-1');
        await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Undo')).last);
        expect(edits.last.segments[2].items[1].presentation.slideRange.slideOrder, isEmpty);
        await tap(t, find.byKey(ValueKey('piece-${items[2].id}')));
        await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Remove Kesaksian')));
      } else {
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await key(t, LogicalKeyboardKey.keyZ);
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      }
      await t.pumpAndSettle();
      expect(edits.last.segments[2].items[1], original);
      expect(edits.last.segments[2].items.length, 3);
      if (animated) {
        // Do not create a first section with no playable slides.
        final savedCount = edits.length;
        await tap(t, find.text('Kesaksian'));
        await tap(t, find.byKey(const ValueKey('piece-canva-r-s0')));
        expect(edits, hasLength(savedCount));
        expect(find.text('Slide unavailable. Select another slide in the reference.'), findsOneWidget);
      }
      show.librarySession.value = core.session = 'restarted';
      await t.pumpAndSettle();
      expect(find.textContaining('The presentation changed.'), findsOneWidget);
      await key(t, LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(core.sent, isEmpty);
      await done(t);
    });
  }

  Finder k(String name) => find.byKey(ValueKey(name));

  test('Only unique page text can move the sermon range across a revision', () {
    final pages = [for (var n = 1; n <= 40; n++) 'Slide $n'];
    Doc file(List<String> lines) => Doc(deck('deck', 'Message', lines), Int64.ONE);
    final compare = DeckComparison(file(pages), file([...pages.take(16), 'New', ...pages.skip(16)]));
    expect((compare.added, compare.removed, compare.moved), (1, 0, 24));
    expect(compare.pairs[16], 17);
    final ambiguous = DeckComparison(file(['One', '', 'Two']), file(['One', 'Two', '', 'Two']));
    expect(ambiguous.pairs, {0: 0});
    expect(ambiguous.uncertain, isTrue);
    final corrected = DeckComparison(file(['One', 'Two']), file(['Two', 'Two']), corrected: true);
    expect(corrected.pairs, {0: 0, 1: 1});
    expect((corrected.added, corrected.removed, corrected.moved), (0, 0, 0));
    expect(DeckComparison(file(['A']), file(['A', 'B']), corrected: true).samePages, isFalse);
  });

  test('Ordering deck pages keeps repeated groups and newly added pages in booth order', () {
    final doc = Doc(deck('r', 'Message', ['Start', 'Second', 'Third']), Int64.ONE);
    final card = pb.PresentationItem(presentationId: 'r', groupOrder: ['slides', 'slides'],
        slideRange: pb.SlideRange(slideOrder: ['r-2']));
    final pages = doc.orderForItem(card);
    expect(pages.map((p) => (p.slide.id, p.occurrence)), [
      ('r-2', 1), ('r-2', 2), ('r-0', 1), ('r-1', 1), ('r-0', 2), ('r-1', 2),
    ]);
    card.slideRange.lastSlideId = 'r-0';
    expect(doc.orderForItem(card).map((p) => p.index), [0, 1, 2, 3, 4]);
    expect(doc.order.map((p) => p.slide.id), ['r-0', 'r-1', 'r-2']);
  });

  testWidgets('A split PDF uses its source page in Live, the picker and the Stage preview', (t) async {
    window(t, booth);
    final source = deck('r', 'Message', ['Start', 'Second', 'Third', 'Fourth']);
    final initial = sundayRundownSnapshot();
    initial.presentations.firstWhere((p) => p.id == 'r')
      ..library = 'PPT'
      ..slides = 4;
    final range = pb.SlideRange(slideOrder: ['r-3', 'r-1'], firstSlideId: 'r-3', lastSlideId: 'r-1');
    initial.rundowns.first.segments[2].items[1].presentation.slideRange = range;
    final core = FakeCore()..protocolMinor = 62;
    core.answer = (r) => r.hasGetPresentation() && r.getPresentation.id == 'r'
        ? pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE)) : null;
    final show = ShowController(core)..onSnapshot(initial);
    show.onTelemetry(rundownTelemetry(id: 'r', slide: 0, item: 'i4')
      ..slides = 2..slideRange = range..deckBoundary = true);
    await show.loadDoc('r');
    show.showLiveItem();
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    final s = S.of(t.element(find.byType(SlideTile).first));
    final order = show.orderOf(show.liveItem, 'r');
    expect(deckPageCount(order), 2);
    expect(confirmedCue(show, s)?.position, s.slideOf(4, 4));
    expect(t.getSemantics(find.byType(SlideTile).first).label, contains(s.slideOf(4, 4)));
    expect(slidePosition(s, order, 1, order.length, compact: true), '2 / 4');
    final stage = speakerPosition(order, 1, s, deck: true)!;
    expect((stage.page, stage.pages), (2, 4));
    core.sent.clear();
    await key(t, LogicalKeyboardKey.digit1);
    await key(t, LogicalKeyboardKey.enter);
    expect(core.sent, isEmpty, reason: 'Page 1 belongs to a different card');
    await key(t, LogicalKeyboardKey.digit4);
    await key(t, LogicalKeyboardKey.enter);
    expect(core.sent.single.goSlide.index, 0);
    await key(t, LogicalKeyboardKey.digit2);
    await key(t, LogicalKeyboardKey.enter);
    expect(core.sent.last.goSlide.index, 1);
    await done(t);
  });

  testWidgets('The return from a verse names the original PowerPoint page and step', (t) async {
    window(t, booth);
    final source = deck('a', 'Message', ['Start', 'Second', 'Build', 'End']);
    source.deck.pictures = pb.DeckPictures.DECK_PICTURES_RENDERER;
    for (final (i, slide) in source.groups.single.slides.indexed) {
      slide.id = 'deck-a-$i';
      slide.label = ['1', '2', '2.1', '3'][i];
      slide.elements.first.image.name = 'PowerPoint';
    }
    final initial = sundayRundownSnapshot();
    initial.presentations.firstWhere((p) => p.id == 'a')
      ..name = source.name..library = 'PPT'..slides = 4;
    initial.rundowns.first.segments[2].items.first.presentation.name = source.name;
    final core = FakeCore()..protocolMinor = 62;
    core.answer = (r) => r.hasGetPresentation() && r.getPresentation.id == 'a'
        ? pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE)) : null;
    final show = ShowController(core)..onSnapshot(initial);
    final reading = rundownTelemetry(id: 'r', item: 'i4', slide: 2)
      ..cuePreview = pb.CuePreview(itemId: 'i3', presentationId: 'a', slide: 2,
        revision: Int64.ONE, presentationRevision: Int64.ONE, position: Int64(45),
        returning: true, returnItemId: 'i3', returnSlide: 2);
    show.onTelemetry(reading);
    await show.loadDoc('a');
    show.showLiveItem();
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    final s = S.of(t.element(find.byType(SlideTile).first));
    core.sent.clear();
    show.onTelemetry(reading.deepCopy()..cuePreview.revision = Int64(2));
    await t.pumpAndSettle();
    expect(find.text(s.cueReturnStep), findsNothing);
    expect(find.text(s.endOfPlaylist), findsNothing);
    expect(find.text(s.planCheckOld), findsOneWidget);
    show.onTelemetry(reading);
    await t.pumpAndSettle();
    await tap(t, find.text('${s.resumeInterruptedPage(2)} · ${s.deckStepName} 2'));
    expect(core.sent.single.goSlide.index, 2);
    expect(core.sent.single.expected.fromPosition, Int64(45));
    await done(t);
  });

  for (final canva in [false, true]) {
    testWidgets('Typing a sermon slide number skips the builds of earlier pages (Canva $canva)', (t) async {
      window(t, booth);
      final source = deck('r', 'Message', ['Start', 'First', 'More', 'Last']);
      source.deck.pictures = canva ? pb.DeckPictures.DECK_PICTURES_CANVA : pb.DeckPictures.DECK_PICTURES_RENDERER;
      final slides = source.groups.single.slides;
      for (final (i, label) in ['1', '2', '2.1', '3'].indexed) {
        slides[i].label = label;
        slides[i].id = canva ? 'canva-sermon-$i' : ['deck-r-s1', 'deck-r-s2', 'deck-r-s2-b1', 'deck-r-s3'][i];
        if (!canva) slides[i].elements.first.image.name = 'PowerPoint';
      }
      final core = FakeCore()..protocolMinor = 56;
      core.answer = (r) => r.hasGetPresentation() && r.getPresentation.id == source.id
          ? pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE)) : null;
      final initial = sundayRundownSnapshot();
      final info = initial.presentations.firstWhere((e) => e.id == source.id);
      info..library = 'PPT'..slides = 4;
      final card = initial.rundowns.first.segments[2].items[1];
      final show = ShowController(core)..onSnapshot(initial);
      show.onTelemetry(rundownTelemetry(id: source.id, slide: 0, item: card.id)..slides = 4..deckBoundary = true);
      await show.loadDoc(source.id);
      show.showLiveItem();
      await t.pumpWidget(app(show));
      await t.pumpAndSettle();
      core.sent.clear();
      await key(t, LogicalKeyboardKey.digit3);
      await key(t, LogicalKeyboardKey.enter);
      expect(core.sent.single.goSlide.index, 3, reason: 'The third cue is still on slide 2');
      await key(t, LogicalKeyboardKey.arrowLeft);
      expect(core.sent.last.goSlide.index, 2);
      await key(t, LogicalKeyboardKey.digit2);
      await key(t, LogicalKeyboardKey.enter);
      expect(core.sent.last.goSlide.index, 1, reason: 'A number starts at the first step');
      await key(t, LogicalKeyboardKey.space);
      expect(core.sent.last.goSlide.index, 2, reason: 'Space advances just one step');
      await key(t, LogicalKeyboardKey.digit4);
      await key(t, LogicalKeyboardKey.enter);
      expect(core.sent, hasLength(4), reason: 'An out-of-range number cannot select a build');
      final range = pb.SlideRange(firstSlideId: slides[1].id, lastSlideId: slides[2].id);
      final excerpt = show.doc(source.id)!.orderFor(null, const [], range);
      expect(deckPageCount(excerpt), 1);
      expect(excerpt.first.deckPosition, (page: 2, step: 1));
      show.onTelemetry(rundownTelemetry(id: source.id, slide: 1, item: card.id)
        ..slides = 2..slideRange = range..deckBoundary = true);
      await t.pumpAndSettle();
      expect(show.deckPage.value, isNull);
      final s = S.of(t.element(find.byType(SlideTile).first));
      expect(confirmedCue(show, s)?.position, '${s.slideOf(2, 3)} · ${s.deckStepName} 2');
      core.sent.clear();
      await show.goToNumber(1);
      await show.goToNumber(3);
      expect(core.sent, isEmpty, reason: 'A number outside this card cannot take a page from the full deck');
      await show.goToNumber(2);
      expect(core.sent.single.goSlide.index, 0);
      await done(t);
    });
  }

  testWidgets('The held sermon and the corrected copy stay distinct until the next confirmed page', (t) async {
    final source = deck('r', 'Message', ['First', 'Second', 'Third']);
    final copy = deck('new', 'Message', ['Welcome', 'Hope', 'Third']);
    final initial = sundayRundownSnapshot();
    initial.presentations.removeWhere((p) => p.id == 'r');
    for (final d in [source, copy]) {
      initial.presentations.add(pb.PresentationSummary(
        id: d.id, name: d.name, library: 'PPT', revision: Int64.ONE, slides: 3));
    }
    final card = initial.rundowns.first.segments[2].items[1];
    card.presentation.presentationId = copy.id;
    final core = FakeCore()..protocolMinor = 50;
    core.answer = (r) => r.hasGetPresentation()
        ? pb.Response(presentation: pb.PresentationDoc(
            presentation: r.getPresentation.id == copy.id ? copy : source, revision: Int64.ONE))
        : null;
    final show = ShowController(core)..onSnapshot(initial);
    final held = rundownTelemetry(id: source.id, slide: 1, item: card.id)
      ..segment = pb.SegmentState(rundownId: 'r1', itemId: card.id, segmentId: initial.rundowns.first.segments[2].id)
      ..deckBoundary = true;
    show.onTelemetry(held);
    await show.loadDoc(copy.id);
    await show.loadDoc(source.id);
    expect(show.needsDeckPage, isTrue);
    expect(show.next, isNull);
    expect(show.previous, isNull);
    await show.goNext();
    expect(core.sent, isEmpty);
    show.onTelemetry(held.deepCopy()..deckCopyId = copy.id);
    expect(show.needsDeckPage, isFalse);
    expect(show.air.value.presentationId, source.id);
    expect(show.previous?.presentationId, copy.id);
    expect(show.previous?.index, 0);
    await show.goNext();
    final cmd = core.sent.single;
    expect((cmd.goSlide.presentationId, cmd.goSlide.itemId, cmd.goSlide.index), (copy.id, card.id, 2));
    expect(cmd.expected.presentationId, copy.id);
    show.onTelemetry(held.deepCopy()..clearDeckCopyId()..presentationId = copy.id..slide = 2);
    expect(show.revisedDeck, isNull);
    expect(show.pending.value, isNull);
    await done(t);
  });

  testWidgets('Skipping a repeat later in the service does not hide this occurrence from Live', (t) async {
    final (show, _) = await loadedRundown(t);
    final board = flat(show.lib.value.rundown('r1')!);
    final items = board.node.items;
    show.skipped.value = {'i6'};
    final here = board.ids.indexOf('i4');
    final next = show.followingCard(items, here, null, withinSegment: true, live: true);
    expect(next, same(items[board.ids.indexOf('i5')]));
    show.skipped.value = {'i5'};
    expect(show.followingCard(items, here, null, withinSegment: true, live: true), isNull);
    expect(show.followingCard(items, here, null, live: true), same(items[board.ids.indexOf('i6')]));
  });

  testWidgets('Graphics stay off air until taken, then one action and F4 use the confirmed layer', (t) async {
    final (show, core, edits) = await live(
      t,
      rundownTelemetry(slide: 0),
      fake: FakeCore()..protocolMinor = 49,
      locale: const Locale('id'),
    );
    window(t, booth);
    await t.pumpAndSettle();
    await tap(t, find.text('Alat Live'));
    await tap(t, find.text('Nama pembicara atau pokok khotbah'));
    expect(k('graphicPosition'), findsNothing, reason: 'A 1.49 booth always places the name below');
    expect(t.widget<MpButton>(k('takeGraphic')).onPressed, isNull);
    await key(t, LogicalKeyboardKey.space);
    expect(core.sent, isEmpty, reason: 'The review cannot advance Live.');
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(k('takeGraphic'), findsNothing);
    await tap(t, find.text('Alat Live'));
    await tap(t, find.text('Nama pembicara atau pokok khotbah'));
    await t.enterText(k('graphicHeadline'), 'W' * 50);
    await t.pump();
    expect(t.widget<MpButton>(k('takeGraphic')).onPressed, isNull);
    await t.enterText(k('graphicHeadline'), 'Pdt. Andreas Gunawan');
    await t.enterText(k('graphicDetail'), 'Gembala Sidang');
    await t.pumpAndSettle();
    expect(t.widget<MpButton>(k('takeGraphic')).onPressed, isNotNull);
    expect(core.sent, isEmpty);
    await tap(t, k('saveGraphic'));
    expect(show.graphicDraft.value?.screenId, 'bc');
    expect(core.sent, isEmpty);
    await tap(t, k('graphicAction'));
    final layer = core.sent.single.prop.graphic;
    expect((layer.screenId, layer.seconds, layer.detail), ('bc', 8, 'Gembala Sidang'));
    show.onTelemetry(rundownTelemetry(slide: 0)..graphic = layer);
    await t.pumpAndSettle();
    expect(show.air.value.has(pb.Layer.LAYER_PROPS), isTrue);
    await key(t, LogicalKeyboardKey.f4);
    expect(core.sent.last.clear_8, pb.Layer.LAYER_PROPS);
    expect(show.air.value.slide, 0);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('Before the first cue, a speaker name can be prepared for the only available screen', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(item: '', done: const []), fake: FakeCore()..protocolMinor = 75);
    final snap = sundayRundownSnapshot()..screens.removeWhere((screen) => screen.id == 'scr');
    snap.rundowns.first.segments[3].items.add(pb.Item(id: 'talk', placeholder: 'Khotbah', speaker: 'Pdt. Yohanes'));
    show.onSnapshot(snap);
    await t.pumpAndSettle();
    expect(show.livePositionFor('r1'), isNull);
    await tap(t, find.text('Live tools'));
    await tap(t, find.text('Speaker name or sermon point'));
    expect(t.widget<EditableText>(find.descendant(of: k('graphicHeadline'), matching: find.byType(EditableText))).controller.text, 'Pdt. Yohanes');
    expect(find.text('BG Only'), findsNothing);
    await tap(t, k('saveGraphic'));
    expect(show.graphicDraft.value?.screenId, 'bc');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('The name banner starts from the next speaker card and stays off air', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 75);
    final r = show.lib.value.rundown('r1')!.deepCopy()..revision += 1;
    show.lib.value.screens.firstWhere((s) => s.id == 'bc').name = 'broadcast';
    r.segments[3].items.add(pb.Item(id: 'talk', placeholder: 'Khotbah', speaker: 'Pdt. Yohanes', topic: 'Hidup dalam kasih'));
    show.onEvent(pb.Event(rundownChanged: pb.RundownChanged(id: r.id, revision: r.revision, rundown: r)));
    window(t, booth);
    await t.pumpAndSettle();
    await tap(t, find.text('Live tools'));
    await tap(t, find.text('Speaker name or sermon point'));
    expect(t.widget<EditableText>(find.descendant(of: k('graphicHeadline'), matching: find.byType(EditableText))).controller.text, 'Pdt. Yohanes');
    expect(t.widget<EditableText>(find.descendant(of: k('graphicDetail'), matching: find.byType(EditableText))).controller.text, 'Hidup dalam kasih');
    expect(show.air.value.has(pb.Layer.LAYER_PROPS), isFalse);
    await tap(t, k('saveGraphic'));
    expect(show.graphicDraft.value?.screenId, 'bc');
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('Move a name above the lyrics, type a duration and check the draft before it airs', (t) async {
    final (show, core, _) = await live(t, rundownTelemetry(slide: 1),
        locale: const Locale('id'), fake: FakeCore()..protocolMinor = 50);
    window(t, const Size(1024, 560));
    await t.pumpAndSettle();
    await tap(t, find.text('Alat Live'));
    await tap(t, find.text('Nama pembicara atau pokok khotbah'));
    await t.enterText(k('graphicHeadline'), 'Pdt. Andreas');
    await t.pumpAndSettle();
    expect(k('graphicTime').hitTestable(), findsOneWidget);
    expect(k('graphicPosition').hitTestable(), findsOneWidget);
    final initial = t.getCenter(find.text('Pdt. Andreas').first);
    await tap(t, k('graphicPosition'));
    await tap(t, find.text('Atas').last);
    final above = t.getCenter(find.text('Pdt. Andreas').first);
    expect(above.dy, lessThan(initial.dy));
    await tap(t, k('graphicTime'));
    await tap(t, find.text('Durasi lain…').last);
    await t.enterText(k('graphicDuration'), '601');
    await t.pump();
    expect(find.text('Masukkan durasi 1 sampai 600 detik.'), findsOne);
    expect(t.widget<MpButton>(k('saveGraphic')).onPressed, isNull);
    expect(t.widget<MpButton>(k('takeGraphic')).onPressed, isNull);
    await t.enterText(k('graphicDuration'), '17');
    await t.pump();
    expect(find.text('Masukkan durasi 1 sampai 600 detik.'), findsNothing);
    await tap(t, k('saveGraphic'));
    expect(core.sent, isEmpty);
    expect(show.graphicDraft.value!.top, isTrue);
    expect(show.graphicDraft.value!.seconds, 17);
    await tap(t, k('graphicAction'));
    expect(core.sent.single.prop.graphic, show.graphicDraft.value);
    expect(show.air.value.slide, 1);
    await done(t);
  });

  testWidgets('A double click cannot undo a graphic as the booth confirms it', (t) async {
    final (show, core, _) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 50);
    window(t, booth);
    final layer = pb.LiveGraphic(screenId: 'bc', headline: 'Pdt. Andreas', seconds: 8);
    show.graphicDraft.value = layer;
    await t.pumpAndSettle();
    final button = k('graphicAction');
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 40));
    final taken = pb.LiveGraphic.fromBuffer(layer.writeToBuffer())..takeId = 'first';
    show.onTelemetry(rundownTelemetry(slide: 0)..graphic = taken);
    await t.pump(const Duration(milliseconds: 40));
    await t.tap(button);
    await t.pump();
    expect(core.sent, hasLength(1));
    expect(core.sent.single.prop.graphic, layer);
    await t.pump(const Duration(milliseconds: 420));
    await t.tap(button);
    await t.pump();
    expect(core.sent, hasLength(2));
    expect(core.sent.last.prop.graphic.takeId, 'first');
    expect(core.sent.last.prop.on, isFalse);
    expect(core.sent.last.hasClear_8(), isFalse);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await t.pump(const Duration(milliseconds: 40));
    await t.tap(button);
    await t.pump();
    expect(core.sent, hasLength(2), reason: 'a second tap cannot start it again');
    await done(t);
  });

  testWidgets('A late graphic confirmation cannot replace the next saved speaker', (t) async {
    final (show, core, _) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 50);
    core.hold = true;
    final first = pb.LiveGraphic(screenId: 'bc', headline: 'First');
    final sending = show.takeGraphic(first);
    expect(await show.takeGraphic(first), isFalse);
    expect(core.sent, hasLength(1));
    final draft = pb.LiveGraphic(screenId: 'bc', headline: 'Second');
    show.graphicDraft.value = draft;
    core.release();
    expect(await sending, isTrue);
    expect(show.graphicDraft.value, draft);
    await done(t);
  });

  pb.Snapshot interruptedService() {
    final initial = sundayRundownSnapshot();
    final mark = pb.ResumePoint(
      segmentId: 'g3',
      presentationId: 'a',
      revision: Int64.ONE,
      index: 6,
      occurrence: 2,
      slideId: 'a3',
      confirmedMs: Int64(20000),
      preset: 'Lirik',
    );
    initial.rundowns.first.progress = pb.RundownProgress(itemId: 'i3', run: 1, resume: mark);
    return initial;
  }

  testWidgets('A recovery review expires on booth time and never resumes future checkpoints', (t) async {
    final initial = interruptedService();
    final show = ShowController(FakeCore()..protocolMinor = 49)..onSnapshot(initial);
    await t.pump();
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(30000)));
    await t.pump();
    expect(show.resumeOffer.value, isNotNull);
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(20001 + const Duration(hours: 12).inMilliseconds)));
    expect(show.resumeOffer.value, isNull);
    final other = ShowController(FakeCore()..protocolMinor = 49)..onSnapshot(initial);
    other.onTelemetry(pb.Telemetry(wallClockMs: Int64(10000)));
    expect(other.resumeOffer.value, isNull);
    await t.pump();
  });

  testWidgets('A live background keeps its own label while the foreground stays on air', (t) async {
    window(t, booth);
    final initial = sundayRundownSnapshot();
    final background = initial.rundowns.first.segments.first.items.first.media;
    final show = ShowController(FakeCore()..protocolMinor = 62)..onSnapshot(initial);
    final state = rundownTelemetry(item: 'i1', slide: 3)..background = background.path;
    show.onTelemetry(state);
    show.showLiveItem();
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    final tile = find.byWidgetPredicate((w) => w is MpCard && w.title == 'Background');
    final s = S.of(t.element(tile.first));
    expect(confirmedCue(show, s)?.position, s.background);
    expect(confirmedCue(show, s)?.title, background.name);
    show.onTelemetry(state.deepCopy()
      ..playingMedia = pb.MediaItem(name: 'Previous picture', path: 'old.png', standalone: true));
    await t.pumpAndSettle();
    expect(t.widget<MpCard>(tile.first).semanticLabel, contains(background.name));
    expect(confirmedCue(show, s)?.title, background.name);
  });

  testWidgets('A background from an older booth cannot offer to resume the previous lyric', (t) async {
    window(t, booth);
    final initial = interruptedService();
    initial.rundowns.first.progress
      ..itemId = 'i1'
      ..resume.segmentId = 'g1';
    final show = ShowController(FakeCore()..protocolMinor = 62)..onSnapshot(initial);
    await t.pump();
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(30000)));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    expect(find.text('Resume session'), findsNothing);
    expect(show.resumeOffer.value, isNull);
  });

  testWidgets('Skipping the saved card in a new rundown revision invalidates the open offer', (t) async {
    final initial = interruptedService();
    final show = ShowController(FakeCore()..protocolMinor = 49)..onSnapshot(initial);
    await t.pump();
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(30000)));
    await t.pump();
    final saved = show.resumeOffer.value!;
    final fresh = pb.Rundown.fromBuffer(saved.writeToBuffer())..revision = Int64(2);
    fresh.progress.skipped.add(saved.progress.itemId);
    show.onEvent(pb.Event(rundownChanged: pb.RundownChanged(id: fresh.id, rundown: fresh)));
    expect(show.recoveryPosition(saved), isNull);
    expect(await show.prepareRecovery(saved), isFalse);
    expect(show.resumeOffer.value, isNull);
    expect(show.cue.value, isNull);
  });

  testWidgets('Escape cancels recovery while selection is waiting for the booth', (t) async {
    window(t, booth);
    final core = FakeCore()..protocolMinor = 49;
    final show = ShowController(core)..onSnapshot(interruptedService());
    await t.pump();
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(30000)));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    await tap(t, find.text('Resume session'));
    core.hold = true;
    await t.tap(find.text('Cue this slide'));
    await t.pump();
    expect(core.sent.last.hasSelectRundown(), isTrue);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Cue this slide'), findsNothing);
    core.release();
    await t.pumpAndSettle();
    expect(show.cue.value, isNull);
    expect(show.resumeOffer.value, isNotNull);
    await done(t);
  });

  testWidgets('Restore the second chorus to Next without replay. A new live position cancels the offer', (t) async {
    window(t, booth);
    final core = FakeCore()..protocolMinor = 49;
    final initial = interruptedService();
    final show = ShowController(core)..onSnapshot(initial);
    await t.pump();
    show.onTelemetry(pb.Telemetry(wallClockMs: Int64(30000)));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    expect(show.resumeOffer.value, isNotNull);
    await tap(t, find.text('Resume session'));
    expect(show.recoveryPosition(initial.rundowns.first)?.ref.index, 6);
    final changed = pb.Rundown.fromBuffer(initial.rundowns.first.writeToBuffer());
    changed.progress.resume.occurrence = 1;
    expect(show.recoveryPosition(changed), isNull);
    await tap(t, find.text('Cue this slide'));
    expect(show.cue.value?.index, 6);
    expect(core.sent.every((c) => c.hasSelectRundown()), isTrue);
    show.resumeOffer.value = initial.rundowns.first;
    show.onTelemetry(rundownTelemetry(slide: 3));
    expect(show.resumeOffer.value, isNull);
    expect(show.air.value.slide, 3);
    await done(t);
  });

  for (final format in ['Canva', 'PDF', 'PowerPoint', 'PowerPoint builds', 'images', 'PDF after restart']) {
    testWidgets('Arrange slides by dragging and keyboard controls for $format', (t) async {
      window(t, booth);
      final canva = format == 'Canva';
      final animated = format == 'PowerPoint builds';
      final grouped = canva || animated;
      final source = deck('r', 'Sunday sermon', ['Opening', 'Prayer', if (grouped) 'Build', 'Closing']);
      if (canva) source.deck.pictures = pb.DeckPictures.DECK_PICTURES_CANVA;
      if (format == 'PowerPoint') source.deck.pictures = pb.DeckPictures.DECK_PICTURES_POWERPOINT;
      if (format == 'images') source.clearDeck();
      final slides = source.groups.single.slides;
      for (final (i, label) in ['1','2',if (grouped) '2.1','3'].indexed) {
        slides[i].label = label;
        if (canva) slides[i].id = 'canva-r-s$i';
        if (animated) {
          source.deck.pictures = pb.DeckPictures.DECK_PICTURES_RENDERER;
          slides[i].id = ['deck-r-s1', 'deck-r-s2', 'deck-r-s2-b1', 'deck-r-s3'][i];
          slides[i].elements.first.image.name = 'PowerPoint';
        }
      }
      if (grouped) {
        final cues = slidesInOrder(source);
        expect(deckPageCount(cues), 3);
        expect(cues.map((r) => r.deckPosition), [
          (page: 1, step: null), (page: 2, step: 1), (page: 2, step: 2), (page: 3, step: null),
        ]);
      }
      if (source.hasDeck()) source.deck.reviewPages.add(2);
      final initial = sundayRundownSnapshot();
      initial.presentations.removeWhere((p) => p.id == 'r');
      initial.presentations.add(pb.PresentationSummary(
          id: 'r', name: source.name, library: 'PPT', revision: Int64.ONE, slides: slides.length));
      initial.rundowns.first.segments[2].items[1].planningTitle = source.name;
      final core = FakeCore()..protocolMinor = 53;
      final show = ShowController(core);
      final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
      pb.EditPresentation? edit;
      core.answer = (r) {
        if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
        if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
          return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
        }
        if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
        if (r.hasEditPresentation()) {
          edit = r.editPresentation;
          if (edit!.baseRevision == Int64(3)) {
            throw CoreError(pb.ErrorCode.ERROR_CODE_STALE_REVISION, 'Changed at the booth');
          }
          return pb.Response(done: pb.Done(id: 'r', revision: edit!.baseRevision + Int64.ONE));
        }
        return null;
      };
      show.onSnapshot(initial);
      show.onTelemetry(rundownTelemetry(slide: 0));
      await t.pumpWidget(app(show));
      await t.pumpAndSettle();
      await key(t, LogicalKeyboardKey.f12);
      await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text(source.name)).first);
      await tap(t, find.text('Arrange slides'));
      final handles = find.byType(ReorderableDragStartListener);
      expect(handles, findsNWidgets(3));
      if (format == 'PDF after restart') {
        show.librarySession.value = core.session = 'restarted';
        await t.pumpAndSettle();
        final down = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Move down · Original position 2'));
        if (t.widget<MpButton>(down).onPressed != null) await tap(t, down);
        expect(edit, isNull);
        expect(find.textContaining('The presentation changed.'), findsOneWidget);
        expect(t.widget<MpButton>(down).onPressed, isNull);
        expect(t.widget<ReorderableDragStartListener>(handles.first).enabled, isFalse);
        await key(t, LogicalKeyboardKey.escape);
        await done(t);
        return;
      }
      final start = t.getCenter(handles.at(1)), end = t.getCenter(handles.last);
      final mouse = await t.startGesture(start, kind: PointerDeviceKind.mouse);
      for (var i = 1; i <= 6; i++) {
        await mouse.moveTo(Offset.lerp(start, end, i/6)!);
        await t.pump(const Duration(milliseconds: 32));
      }
      await t.pumpAndSettle();
      await mouse.up();
      await t.pumpAndSettle();
      expect(find.text('Save order'), findsNothing);
      expect(edit?.baseRevision, Int64.ONE);
      final saved = edit!.ops.single.replace;
      expect(saved.groups.single.slides.map((s) => s.id),
          animated ? ['deck-r-s1', 'deck-r-s3', 'deck-r-s2', 'deck-r-s2-b1']
              : canva ? ['canva-r-s0', 'canva-r-s3', 'canva-r-s1', 'canva-r-s2'] : ['r-0','r-2','r-1']);
      if (grouped) expect(saved.groups.single.slides.map((s) => s.label), ['1','2','3','3.1']);
      if (source.hasDeck()) expect(saved.deck.reviewPages, [3]);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await key(t, LogicalKeyboardKey.keyZ);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(edit?.baseRevision, Int64(2));
      expect(edit!.ops.single.replace, source);
      final down = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Move down · Original position 2'));
      await tap(t, down);
      expect(find.textContaining('The presentation changed.'), findsOneWidget);
      expect(t.widget<MpButton>(down).onPressed, isNull);
      expect(t.getCenter(down).dy, t.getCenter(handles.at(1)).dy);
      await key(t, LogicalKeyboardKey.escape);
      expect(handles, findsNothing);
      expect(core.sent, isEmpty);
      await done(t);
    });
  }


  testWidgets('Space keeps Canva cards anchored when the entrance video clock disappears and returns', (t) async {
    window(t, booth);
    final source = deck('canva-test', 'Sermon', ['', '', '']);
    source.deck.pictures = pb.DeckPictures.DECK_PICTURES_CANVA;
    for (final (i, slide) in source.groups.single.slides.indexed) {
      slide.label = (i + 1).toString();
      slide.elements.add(pb.Element(video: pb.Video(name: 'Canva', path: '$i.mov')));
    }
    final initial = sundayRundownSnapshot();
    final service = initial.rundowns.first;
    final card = service.segments[2].items.removeAt(1);
    card.presentation..presentationId = source.id..name = source.name;
    service.segments[3].items.add(card);
    initial.presentations.add(pb.PresentationSummary(
        id: source.id, name: source.name, library: 'PPT', revision: Int64.ONE, slides: 3));
    final core = FakeCore()..protocolMinor = 56;
    final show = ShowController(core);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    var posters = 0;
    core.answer = (r) {
      if (r.hasGetPresentation() && r.getPresentation.id == source.id) {
        return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
      }
      if (r.hasMediaPoster()) {
        posters++;
        return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
      }
      return null;
    };
    show.onSnapshot(initial);
    void frame(int n, {bool clip = false}) {
      final data = rundownTelemetry(id: source.id, item: card.id, slide: n)..slides = 3;
      if (clip) data..videoStart = 1..videoEnd = 2.7..time = 1.1;
      show.onTelemetry(data);
    }
    frame(0, clip: true);
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    final tile = find.byType(SlideTile).first;
    final rect = t.getRect(tile);
    final initialRequests = posters;
    await t.sendKeyEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(core.sent, hasLength(1));
    for (final active in [false, true, false]) {
      frame(1, clip: active);
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getRect(tile), rect);
      expect(posters, initialRequests);
    }
    await done(t);
  });

  testWidgets('A native text slide shares its Library link from Edit without import or reorder controls', (t) async {
    window(t, booth);
    final source = pb.Presentation(id: 'r', name: 'Sunday sermon', library: 'PPT',
        groups: [group('talk', 'Talk', [slide('one', 'Hope')])]);
    final initial = sundayRundownSnapshot();
    initial.presentations.firstWhere((p) => p.id == 'r')..name = source.name..library = source.library..slides = 1;
    initial.rundowns.first.segments[2].items[1].planningTitle = source.name;
    final core = FakeCore()..protocolMinor = 56;
    final show = ShowController(core);
    core.answer = (r) {
      if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
      if (r.hasGetPresentation() && r.getPresentation.id == source.id) {
        return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
      }
      if (r.hasDeckPhone()) {
        expect(r.deckPhone.presentationId, source.id);
        return pb.Response(done: pb.Done(id: 'https://remote.mypresenter.app/a123'));
      }
      return null;
    };
    show.onSnapshot(initial);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    core.sent.clear();
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text(source.name)).first);
    expect(find.byKey(const ValueKey('reviewDeck')), findsNothing);
    expect(find.text('Arrange slides'), findsNothing);
    await tap(t, find.text('Speaker remote'));
    expect(find.text('/a123'), findsOneWidget);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(t.widget<MpButton>(find.widgetWithText(MpButton, 'Speaker remote')).focusNode!.hasFocus, isTrue);
    expect(core.sent, isEmpty);
    await done(t);
  });

  for (final from in ['Canva', 'Google Slides']) {
    testWidgets('$from updates its own card and shares the persistent link without a live take', (t) async {
      window(t, booth);
      final source = deck('r', 'Sunday sermon', ['Opening', 'Closing']);
      source.deck.pictures = pb.DeckPictures.DECK_PICTURES_CANVA;
      source.deck.googleSlides = from != 'Canva';
      final initial = sundayRundownSnapshot();
      initial.presentations.removeWhere((p) => p.id == 'r');
      initial.presentations.add(pb.PresentationSummary(
          id: 'r', name: source.name, library: 'PPT', revision: Int64.ONE, slides: 2, googleSlides: from != 'Canva'));
      initial.rundowns.first.segments[2].items[1].planningTitle = 'Sunday sermon';
      final core = FakeCore()..protocolMinor = 53;
      final show = ShowController(core);
      final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
      final copies = <pb.ImportDeck>[];
      core.answer = (r) {
        if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
        if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
          return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
        }
        if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
        if (r.hasDeckPhone()) {
          expect(r.deckPhone.presentationId, 'r');
          return pb.Response(done: pb.Done(id: 'https://remote.mypresenter.app/a123'));
        }
        if (r.hasImportDeck()) {
          copies.add(r.importDeck);
          throw CoreError(pb.ErrorCode.ERROR_CODE_REJECTED, 'Canva: viewer');
        }
        return null;
      };
      show.onSnapshot(initial);
      show.onTelemetry(rundownTelemetry(slide: 0));
      await t.pumpWidget(app(show));
      await t.pumpAndSettle();
      core.sent.clear();
      await key(t, LogicalKeyboardKey.f12);
      await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Sunday sermon')).first);
      await tap(t, find.text('Update from $from'));
      expect(copies.single, pb.ImportDeck(library: 'PPT', sourceId: 'r', refreshCanva: true));
      expect(find.textContaining('Could not check $from'), findsOneWidget);
      show.onTelemetry(rundownTelemetry(slide: 0)..canvaSync = pb.CanvaSync(presentationId: 'r', busy: true));
      await t.pump();
      expect(find.textContaining('Checking $from'), findsOneWidget);
      show.onTelemetry(rundownTelemetry(slide: 0)..canvaSync = pb.CanvaSync(presentationId: 'other', busy: true));
      await t.pump();
      expect(find.textContaining('Checking $from'), findsNothing);
      show.onTelemetry(rundownTelemetry(slide: 0)..canvaSync = pb.CanvaSync(
          presentationId: 'r', updated: true, checkedAt: Int64(1700000000)));
      await t.pumpAndSettle();
      expect(find.textContaining('Update applied'), findsOneWidget);
      await tap(t, find.text('Speaker remote'));
      expect(find.text('remote.mypresenter.app'), findsOneWidget);
      expect(find.text('/a123'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Hide QR code')), findsOneWidget);
      await key(t, LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.text('/a123'), findsNothing);
      expect(t.widget<MpButton>(find.widgetWithText(MpButton, 'Speaker remote')).focusNode!.hasFocus, isTrue);
      expect(core.sent, isEmpty);
      await done(t);
    });

    for (final reduced in [false, true]) {
      testWidgets('PowerPoint object edits autosave in order in one file (reduced motion $reduced)', (t) async {
        window(t, reduced ? const Size(900, 640) : booth, text: reduced ? 1.5 : 1);
        final source = deck('r', 'Sunday sermon', ['Opening', 'Closing']);
        source.deck..editableSource = true..file = 'Sunday.pptx'..pictures = pb.DeckPictures.DECK_PICTURES_RENDERER;
        source.deck.missingFonts.add(pb.MissingFont(family: 'Example', slides: [1, 2], substitutes: ['Noto Sans']));
        source.groups.first.slides.first.sourceText.paragraphs.add('Greeting');
        final initial = sundayRundownSnapshot();
        initial.presentations.removeWhere((p) => p.id == 'r');
        initial.presentations.add(pb.PresentationSummary(
            id: 'r', name: source.name, library: 'PPT', revision: Int64.ONE, slides: 2, googleSlides: from != 'Canva'));
        initial.rundowns.first.segments[2].items[1].planningTitle = 'Sunday sermon';
        final edits = <pb.Rundown>[];
        final core = _SlowDeckCore()..protocolMinor = reduced ? 56 : 63;
        final show = ShowController(core);
        final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
        final copies = <pb.ImportDeck>[];
        core.answer = (r) {
          if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
          if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
            return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64(copies.length + 1)));
          }
          if (r.hasEditRundown()) {
            final value = r.editRundown.replace.deepCopy()..revision = Int64(edits.length + 2);
            edits.add(value);
            show.onEvent(pb.Event(rundownChanged: pb.RundownChanged(id: value.id, revision: value.revision, rundown: value)));
            return pb.Response(done: pb.Done(id: value.id, revision: value.revision));
          }
          if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
          if (r.hasGetDeckPage()) {
            expect(r.getDeckPage.changes.editBase, Int64.ONE);
            final page = r.getDeckPage.changes.pageEdits.firstOrNull;
            return pb.Response(deckPage: pb.DeckPagePreview(size: [1920,1080], alpha: page?.alpha, animations: 2, videos: 1, layers: [
              pb.DeckLayer(label: 'Opening title', rect: [160,340,1600,220], png: bytes, element: 2, removable: true,
                  paragraphs: [0], fontSize: 42, kind: reduced ? pb.DeckLayer_Kind.PICTURE : pb.DeckLayer_Kind.TEXT),
            ]));
          }
          if (r.hasImportDeck()) {
            copies.add(r.importDeck);
            final version = Int64(copies.length + 1);
            final summary = pb.PresentationSummary(id: 'r', name: source.name, library: 'PPT', revision: version, slides: 2);
            show.onEvent(pb.Event(presentationChanged: pb.PresentationChanged(id: 'r', revision: version, summary: summary)));
            return pb.Response(deckImported: pb.DeckImported(presentationId: 'r', revision: version));
          }
          return null;
        };
        show.onSnapshot(initial);
        show.onTelemetry(rundownTelemetry(slide: 0));
        await t.pumpWidget(MpApp(show: show, animationsOff: () => reduced));
        await t.pumpAndSettle();
        core.sent.clear();
        await key(t, LogicalKeyboardKey.f12);
        final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Sunday sermon')).first;
        if (reduced) {
          await tap(t, card);
          await tap(t, k('reviewDeck'));
        } else {
          await t.ensureVisible(card);
          await t.pumpAndSettle();
          final point = t.getCenter(card);
          await t.tapAt(point, kind: PointerDeviceKind.mouse);
          await t.pump(const Duration(milliseconds: 70));
          await t.tapAt(point, kind: PointerDeviceKind.mouse);
          await t.pumpAndSettle();
          expect(copies, isEmpty);
          expect(edits, isEmpty);
        }
        expect(k('pptxOutput'), reduced ? findsNothing : findsOneWidget);
        final layout = find.text('Layout').last;
        final close = find.widgetWithText(MpButton, 'Close').last;
        final closeBounds = t.getRect(close);
        expect(find.text('Preview a copy'), findsNothing);
        expect(find.text('Use on this card'), findsNothing);
        core.gate = Completer<void>();
        final tabs = t.getRect(layout);
        final canvas = find.byType(EditCanvas);
        expect(canvas, findsOneWidget);
        final start = t.getTopLeft(canvas) + Offset(t.getSize(canvas).width * .5, t.getSize(canvas).height * .4);
        await t.dragFrom(start, const Offset(22, 24));
        await t.pumpAndSettle();
        Rect box() => t.widget<EditCanvas>(canvas).items.single.rect;
        final moved = box();
        if (reduced) {
          await t.pump(const Duration(milliseconds: 550));
          // This save is still in flight when the next keyboard change arrives.
          expect(find.text('Saving'), findsOneWidget);
        }
        expect(moved.left, greaterThan(160));
        expect(moved.top, greaterThan(340));
        await key(t, LogicalKeyboardKey.arrowRight);
        expect(box().left, moved.left + 1);
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await key(t, LogicalKeyboardKey.keyZ);
        expect(box(), moved);
        await key(t, LogicalKeyboardKey.keyY);
        expect(box().left, moved.left + 1);
        await key(t, LogicalKeyboardKey.arrowRight);
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        expect(box().width, greaterThan(moved.width));
        expect(box().size.aspectRatio, closeTo(moved.size.aspectRatio, .001));
        final adjusted = box();
        await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Page 2')));
        expect(box().left, 160);
        await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Page 1')));
        expect(box(), adjusted);
        expect(t.getRect(close), closeBounds);
        expect(t.getRect(layout).center, tabs.center);
        await tap(t, find.text('Text and fonts').last);
        expect(t.getRect(layout).center, tabs.center);
        expect(t.getRect(close), closeBounds);
        expect(canvas, findsNothing);
        await tap(t, layout);
        expect(box(), adjusted);
        expect(copies, isEmpty);
        if (reduced) {
          await tap(t, close);
          expect(canvas, findsOneWidget);
        }
        core.gate!.complete();
        await t.pump(const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(copies, isNotEmpty);
        expect(copies.last.sourceId, 'r');
        expect(copies.last.editBase, Int64.ONE);
        expect(copies.last.editSession, reduced ? '' : core.session);
        expect(copies.last.sourceRevision, Int64(copies.length));
        expect(copies.last.editCard.itemId, initial.rundowns.first.segments[2].items[1].id);
        expect(edits, isEmpty);
        expect(show.lib.value.presentations['r']!.revision, Int64(copies.length + 1));
        final edit = copies.last.moves.single;
        expect(find.text('Compare pages'), findsNothing);
        if (reduced) {
          expect(canvas, findsNothing);
          expect(copies.length, 2);
        } else {
          expect(find.text('PPTX saved. The live slide stays the same.'), findsOneWidget);
          await tap(t, k('pptxAddText'));
          await t.enterText(find.descendant(of: k('pptxBoxText'), matching: find.byType(EditableText)), 'New title & subtitle');
          await t.pump(const Duration(milliseconds: 1000));
          await t.pumpAndSettle();
          expect(copies.last.inserts.single.text, 'New title & subtitle');
          expect(copies.last.moves, hasLength(1));
          expect(t.widget<EditCanvas>(canvas).items, hasLength(2));
          await tap(t, k('pptxDelete'));
          await t.pump(const Duration(milliseconds: 500));
          await t.pumpAndSettle();
          expect(copies.last.inserts, isEmpty);
          expect(copies.last.removals, isEmpty);
          await t.tapAt(t.getTopLeft(canvas) + Offset(t.getSize(canvas).width * .5, t.getSize(canvas).height * .4));
          await t.pumpAndSettle();
          await key(t, LogicalKeyboardKey.delete);
          await t.pump(const Duration(milliseconds: 500));
          await t.pumpAndSettle();
          expect(copies.last.moves, isEmpty);
          expect(copies.last.removals.single.element, 2);
          expect(t.widget<EditCanvas>(canvas).items, isEmpty);
          await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Undo')).last);
          await t.pump(const Duration(milliseconds: 500));
          await t.pumpAndSettle();
          expect(copies.last.removals, isEmpty);
          expect(copies.last.moves.single, edit);
          await tap(t, k('pptxFormat'));
          await tap(t, k('pptxBold'));
          await t.pump(const Duration(milliseconds: 550));
          await t.pumpAndSettle();
          expect(copies.last.styles.single.bold, isTrue);
          final corner = t.getTopLeft(canvas) + const Offset(24, 24);
          await t.tapAt(corner);
          await t.pumpAndSettle();
          await tap(t, k('pptxOutput'));
          await tap(t, k('pptxAlpha'));
          await t.pump(const Duration(milliseconds: 550));
          await t.pumpAndSettle();
          expect(copies.last.pageEdits.single.alpha, isTrue);
          expect(copies.last.styles.single.element, 2);
          // A style refresh includes the current draft. It must not redefine the original background.
          await t.tapAt(t.getTopLeft(canvas) + Offset(t.getSize(canvas).width * .5, t.getSize(canvas).height * .4));
          await t.pumpAndSettle();
          await tap(t, k('pptxItalic'));
          await t.pump(const Duration(milliseconds: 550));
          await t.pumpAndSettle();
          await t.tapAt(corner);
          await t.pumpAndSettle();
          await tap(t, k('pptxTransition'));
          await tap(t, find.text('Fade').last);
          await t.pump(const Duration(milliseconds: 550));
          await t.pumpAndSettle();
          expect(copies.last.styles.single.italic, isTrue);
          expect(copies.last.pageEdits.single.transition, 'fade');
          expect(copies.last.pageEdits.single.alpha, isTrue);
          await tap(t, k('pptxAddRect'));
          await t.pump(const Duration(milliseconds: 550));
          await t.pumpAndSettle();
          expect(copies.last.inserts.single.hasRectangleRgb(), isTrue);
          expect(edits, isEmpty);
          await tap(t, close);
          expect(canvas, findsNothing);
        }
        expect((edit.page, edit.element), (1, 2));
        expect(edit.rect.first, adjusted.left);
        expect(core.sent, isEmpty);
        await done(t);
      });
    }
  }

  testWidgets('Review a single-page PDF without page navigation, then return to the same card', (t) async {
    final original = docs['r']!;
    addTearDown(() => docs['r'] = original);
    docs['r'] = deck('r', 'Sunday sermon', ['Opening']);
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 60);
    await key(t, LogicalKeyboardKey.f12);
    final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Sunday sermon')).first;
    await tap(t, card);
    final actions = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Presentation actions'));
    await tap(t, actions);
    await tap(t, k('reviewDeck'));
    expect(find.text('Sunday sermon.pdf'), findsWidgets);
    expect(find.text('Current card'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Page 1')), findsNothing);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(actions.hitTestable(), findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('PowerPoint autosave holds invalid text and keeps failed edits through retry and dismissal', (t) async {
    window(t, booth);
    final source = deck('r', 'Sunday sermon', ['Opening', 'Closing']);
    source.deck..editableSource = true..file = 'Sunday.pptx'..pictures = pb.DeckPictures.DECK_PICTURES_RENDERER;
    source.deck.missingFonts.add(pb.MissingFont(family: 'Example', slides: [1, 2], substitutes: ['Noto Sans']));
    source.groups.first.slides.first.sourceText.paragraphs.add('Greeting');
    final initial = sundayRundownSnapshot();
    initial.presentations.removeWhere((p) => p.id == 'r');
    initial.presentations.add(pb.PresentationSummary(
        id: 'r', name: source.name, library: 'PPT', revision: Int64.ONE, slides: 2));
    initial.rundowns.first.segments[2].items[1].planningTitle = 'Sunday sermon';
    final core = FakeCore()..protocolMinor = 50;
    final show = ShowController(core);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final copies = <pb.ImportDeck>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
      if (r.hasGetPresentation() && r.getPresentation.id == 'r') {
        return pb.Response(presentation: pb.PresentationDoc(presentation: source, revision: Int64.ONE));
      }
      if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
      if (r.hasImportDeck()) {
        copies.add(r.importDeck);
        return pb.Response(deckImported: pb.DeckImported(presentationId: 'missing'));
      }
      return null;
    };
    show.onSnapshot(initial);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    core.sent.clear();
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Sunday sermon')).first);
    await tap(t, k('reviewDeck'));
    await tap(t, find.text('Correct text').last);
    await tap(t, find.text('Opening').last);
    final input = find.byType(EditableText).last;
    final entry = t.widget<EditableText>(input).controller;
    expect(entry.selection.textInside(entry.text), 'Opening');
    await t.enterText(input, 'Welcome');
    await t.pump();
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Page 2')));
    await tap(t, find.text('Correct text').last);
    await tap(t, find.text('Closing').last);
    await t.enterText(input, 'Blessing');
    await t.pump();
    await tap(t, find.text('Replace').last);
    await tap(t, find.text('Noto Sans').last);
    expect(t.widget<EditableText>(input).controller.text, 'Blessing', reason: 'Keep the current affected page');
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(copies.last.fonts.single.replacement, 'Noto Sans');
    final changes = copies.last.paragraphs;
    expect(changes.map((p) => (p.page, p.paragraph, p.original, p.replacement)),
        [(1, 0, 'Opening', 'Welcome'), (2, 0, 'Closing', 'Blessing')]);
    await tap(t, k('deckPendingText'));
    await tap(t, find.textContaining('Page 1 · Welcome').last);
    expect(t.widget<EditableText>(input).controller.text, 'Welcome');
    await tap(t, k('deckParagraph'));
    await tap(t, find.text('Greeting').last);
    await t.enterText(input, 'Good morning');
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(t, find.text('Keep editing'));
    expect(t.widget<EditableText>(input).controller.text, 'Good morning');
    await tap(t, find.text('Try again'));
    expect(copies.last.paragraphs.map((e) => e.replacement), ['Welcome', 'Blessing', 'Good morning']);
    await t.enterText(input, '');
    await t.pumpAndSettle();
    final count = copies.length;
    await t.pump(const Duration(seconds: 2));
    expect(copies, hasLength(count));
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Restore original paragraph')));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(copies.length, greaterThan(count));
    final attempts = copies.length;
    core.session = 'after restart';
    await tap(t, find.text('Try again'));
    await t.pumpAndSettle();
    expect(copies, hasLength(attempts), reason: 'The new booth can have the same revision');
    expect(find.textContaining('The booth session changed.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await tap(t, k('deckPendingText'));
    await tap(t, find.textContaining('Page 1 · Welcome').last);
    expect(t.widget<EditableText>(input).controller.text, 'Welcome');
    await t.tapAt(const Offset(2, 2));
    await t.pumpAndSettle();
    await tap(t, find.text('Discard changes').last);
    expect(k('deckCorrectionText'), findsNothing);
    expect(k('reviewDeck'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Replacing a file skips comparison. Undo keeps notes, title, preset and range', (t) async {
    window(t, booth);
    final old = deck('r', 'Sunday message', ['First', 'Second', 'Third']);
    final revised = deck('v2', 'Revised message', ['First', 'Inserted', 'Second', 'Third']);
    final initial = sundayRundownSnapshot();
    initial.presentations.removeWhere((p) => p.id == 'r');
    for (final d in [old, revised]) {
      initial.presentations.add(
        pb.PresentationSummary(
          id: d.id,
          name: d.name,
          library: 'PPT',
          revision: Int64.ONE,
          slides: d.groups.first.slides.length,
        ),
      );
    }
    final card = initial.rundowns.first.segments[2].items[1]
      ..planningTitle = 'The message'
      ..operatorNote = 'Hand over microphone';
    card.presentation
      ..name = old.name
      ..displayPresetId = 'khotbah'
      ..slideRange = pb.SlideRange(firstSlideId: 'r-1', lastSlideId: 'r-2');
    final core = FakeCore()..protocolMinor = 49;
    final show = ShowController(core);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final edits = <pb.Rundown>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return pb.Response(looks: editorLooks());
      if (r.hasGetPresentation()) {
        final id = r.getPresentation.id;
        if (id == 'r' || id == 'v2') {
          return pb.Response(
            presentation: pb.PresentationDoc(presentation: id == 'r' ? old : revised, revision: Int64.ONE),
          );
        }
      }
      if (r.hasMediaPoster()) return pb.Response(mediaPoster: pb.MediaPoster(jpeg: bytes));
      if (r.hasEditRundown()) {
        final value = pb.Rundown.fromBuffer(r.editRundown.replace.writeToBuffer())..revision = Int64(edits.length + 2);
        edits.add(value);
        show.onEvent(
          pb.Event(
            rundownChanged: pb.RundownChanged(id: value.id, revision: value.revision, rundown: value),
          ),
        );
        return pb.Response(
          done: pb.Done(id: value.id, revision: value.revision),
        );
      }
      return null;
    };
    show.onSnapshot(initial);
    show.onTelemetry(rundownTelemetry(slide: 0));
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    core.sent.clear();
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('The message')).first);
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Presentation actions')));
    await tap(t, find.text('Prepare sermon point'));
    expect(k('takeGraphic'), findsNothing);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(k('saveGraphic'), findsNothing);
    expect(k('reviewDeck'), findsNothing);
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Presentation actions')));
    await tap(t, k('reviewDeck'));
    await tap(t, find.text('Replace from library'));
    await tap(t, find.text('Revised message · 4'));
    expect(find.text('Use on this card'), findsNothing);
    final next = edits.single.segments[2].items[1];
    expect((next.id, next.planningTitle, next.operatorNote), (card.id, card.planningTitle, card.operatorNote));
    expect((next.presentation.presentationId, next.presentation.displayPresetId), ('v2', 'khotbah'));
    expect((next.presentation.slideRange.firstSlideId, next.presentation.slideRange.lastSlideId), ('v2-2', 'v2-3'));
    await tap(t, find.text('Undo').last);
    expect(edits.last.segments[2].items[1].presentation.presentationId, 'r');
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('A Broadcast-only lyric animation survives save, reopen and return to shared', (t) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 49);
    window(t, booth);
    final previous = core.answer;
    final looks = editorLooks();
    core.answer = (r) => r.hasGetLooks() ? pb.Response(looks: looks) : previous?.call(r);
    await t.pumpAndSettle();
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    await tap(t, find.text('Edit lyrics'));
    await tap(t, find.text('Audience'));
    await tap(t, find.text('Broadcast').last);
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    await tap(t, find.text('Audience and Broadcast').first);
    await tap(t, find.text('Only Broadcast'));
    await tap(t, find.text('Use the slide transition'));
    await tap(t, find.text('Word by word').last);
    await tap(t, find.text('Direction and motion'));
    await tap(t, find.text('Shorten for dense lyrics'));
    await tap(t, find.text('Save to card'));
    final rows = edits.single.replace.segments[2].items.first.presentation.displayOverride.look.screens;
    final own = rows.singleWhere((r) => r.screenId == 'bc').design.motion;
    expect(own.entrance, pb.Entrance.ENTRANCE_WORDS);
    expect(own.adaptive, isTrue);
    expect(rows.where((r) => r.screenId != 'bc').any((r) => r.design.hasMotion()), isFalse);
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    expect(t.widget<EntranceField>(find.byType(EntranceField)).effect, pb.Entrance.ENTRANCE_WORDS);
    await tap(t, find.text('Only Broadcast').first);
    await tap(t, find.text('Audience and Broadcast').last);
    await tap(t, find.text('Save to card'));
    expect(
      edits.last.replace.segments[2].items.first.presentation.displayOverride.look.screens.any(
        (r) => r.design.hasMotion(),
      ),
      isFalse,
    );
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Host layout is confined to the stage draft and can return to the worship view', (t) async {
    window(t, booth);
    final (show, core) = await editorsLoaded(t);
    core.protocolMinor = 49;
    await t.pumpWidget(app(show));
    await t.pumpAndSettle();
    core.sent.clear();
    await toScreens(t);
    await tap(t, find.text('Stage').first);
    await tap(t, find.text('Text & notes').first);
    await tap(t, find.text('Host').first);
    pb.StageLayoutInfo stage() => t
        .widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280)
        .request!
        .preset
        .stage;
    expect(stage().elements.any((e) => e.link.hasNextTitle()), isTrue);
    expect(stage().elements.any((e) => e.link.hasMessage()), isTrue);
    await tap(t, find.text('Worship leader').first);
    expect(stage().elements.any((e) => e.link.hasSection()), isTrue);
    expect(stage().elements.any((e) => e.link.hasNextTitle()), isFalse);
    expect(core.sent, isEmpty);
    await done(t);
  });
}
