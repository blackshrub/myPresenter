import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Element;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/live_add.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/recovery.dart';
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

class _Booth extends CoreClient {
  _Booth() : super(Uri.parse('ws://127.0.0.1/')) {
    link.value = Link.ok;
  }
  String epoch = 'initial';
  @override
  String get session => epoch;
  @override
  int get protocolMinor => 35;
  final pane = GlobalKey<LiveAddPaneState>();
  final recovery = EditRecovery((_) {});
  late final show = ShowController(this, recovery: recovery)..onSnapshot(sundayRundownSnapshot());
  final commands = <LiveCommand>[];
  final searches = <String>[];
  final proposals = <ProposeSong>[];
  final saved = <Presentation>[];
  final edits = <EditRundown>[];
  Completer<void>? saving;
  int closed = 0;

  @override
  Future<Response> live(LiveCommand c) async {
    commands.add(c);
    return Response(done: Done());
  }

  void update(Rundown next) {
    next.revision += Int64.ONE;
    show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
  }

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetPresentation() && docs.containsKey(r.getPresentation.id)) {
      return Response(presentation: PresentationDoc(presentation: docs[r.getPresentation.id], revision: Int64.ONE));
    }
    if (r.hasListMedia()) {
      return Response(mediaShelf: MediaShelf(assets: [MediaAsset(name: 'Announcements', path: 'D:/A.mp4', video: true)]));
    }
    if (r.hasMediaPoster()) {
      return Response(mediaPoster: MediaPoster(jpeg: File('test/fixtures/media-poster.jpg').readAsBytesSync()));
    }
    if (r.hasSearchLibrary()) {
      final q = r.searchLibrary;
      searches.add(q.library);
      final p = q.library == 'PPT' ? reading() : songB();
      return Response(libraryHits: LibraryHits(hits: [
        LibraryHit(id: p.id, name: p.name, library: q.library, slides: 3, title: true),
      ], total: 1));
    }
    if (r.hasProposeSong()) {
      proposals.add(r.proposeSong);
      final p = songB()..id = 'fresh'..name = 'New music';
      return Response(songProposal: SongProposal(presentation: p, itemGroupOrder: ['b-v', 'b-c', 'b-v']));
    }
    if (r.hasEditPresentation()) {
      saved.add(r.editPresentation.ops.single.replace);
      await saving?.future;
    }
    if (r.hasEditRundown()) {
      edits.add(r.editRundown);
      final next = r.editRundown.replace.deepCopy();
      update(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    }
    return Response(done: Done());
  }

  Future<void> open(WidgetTester tester, LiveAddKind kind, {String segment = 'g4', String? after, double width = 310,
      String language = 'en', bool reduced = false}) async {
    window(tester, const Size(1024, 690));
    show.onTelemetry(rundownTelemetry(slide: 0));
    final setup = SetupController(show);
    recovery.set('compose', {'separate': true});
    final panel = LiveAddPane(key: pane, setup: setup, planId: 'r1', segmentId: segment,
      kind: kind, afterItemId: after, onClose: () => closed++);
    await tester.pumpWidget(WidgetsApp(
      color: MpColor.bgBase, debugShowCheckedModeBanner: false, locale: Locale(language),
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      supportedLocales: S.supportedLocales,
      builder: (context, _) => MpTheme(textScale: 1, reducedMotion: reduced, highContrast: false,
        child: Builder(builder: (context) => DefaultTextStyle(
          style: MpTheme.of(context).body, child: Overlay(initialEntries: [
            OverlayEntry(builder: (context) => Align(alignment: Alignment.topRight,
              child: SizedBox(width: width, height: 510, child: panel))),
          ]),
        )),
      ),
    ));
    await tester.pumpAndSettle();
    commands.clear();
  }

  Future<void> verify(WidgetTester tester) async {
    expect(commands, isEmpty);
    expect(closed, 1);
    expect(recovery.read('compose'), {'separate': true});
    expect(edits.single.replace.id, 'r1');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Item get added => edits.single.replace.segments.singleWhere((s) => s.id == 'g4').items.single;
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.widgetWithText(MpButton, label);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Live song picker respects a fixed target and a prepared cue, even in a presentation segment', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.song);
    expect(booth.searches.last, 'Song');
    expect(find.text('Create song'), findsOneWidget);
    expect(find.text('Paste song list'), findsNothing);
    booth.show.onTelemetry(rundownTelemetry(slide: 1));
    final before = flat(booth.show.lib.value.rundown('r1')!).ids.indexOf('i6');
    booth.show.cue.value = booth.show.slideTarget(before, 'b', 2);
    await tester.pump();
    MpButton add() => tester.widget(find.widgetWithText(MpButton, 'Add to Firman'));
    expect(add().onPressed, isNull, reason: 'the first song of the list is not a choice');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(booth.edits, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await _tap(tester, 'Add to Firman');
    expect(find.text('Lagu Kedua added to the rundown'), findsOneWidget);
    expect(booth.closed, 0, reason: 'the panel waits for the next song');
    expect(add().onPressed, isNull, reason: 'a second click cannot add the song again');
    booth.pane.currentState!.requestClose();
    await tester.pumpAndSettle();
    await booth.verify(tester);
    expect(booth.added.presentation.presentationId, 'b');
    expect(booth.saved, isEmpty);
    expect(booth.show.air.value.slide, 1);
    expect(booth.show.cue.value?.index, 2);
    expect(booth.show.cue.value?.item, before + 1);
    expect(flat(booth.show.lib.value.rundown('r1')!).ids[booth.show.cue.value!.item!], 'i6');
  });

  testWidgets('Songs added one after another keep their order after the card that opened the panel', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.song, segment: 'g3', after: 'i4');
    for (var i = 0; i < 2; i++) {
      await tester.enterText(find.byType(EditableText).first, 'lagu');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(booth.closed, 0);
    final ids = [for (final item in booth.edits.last.replace.segments.singleWhere((s) => s.id == 'g3').items) item.id];
    final first = booth.edits.first.replace.segments.singleWhere((s) => s.id == 'g3').items;
    final added = first[first.indexWhere((item) => item.id == 'i4') + 1].id;
    expect(ids.indexOf(added), ids.indexOf('i4') + 1);
    expect(ids.length, first.length + 1);
    expect(ids[ids.indexOf(added) + 1], isNot(anyOf('i5', 'i6')), reason: 'the second song follows the first');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Live text survives Next, cancel, a lost link and a segment rename. It never airs the text', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.text);
    const line = 'Offerings are at the exit.';
    await tester.enterText(find.byType(EditableText), line);
    await tester.pump();
    booth.pane.currentState!.requestClose();
    await tester.pumpAndSettle();
    await _tap(tester, 'Keep editing');
    booth.show.onTelemetry(rundownTelemetry(slide: 1));
    booth.link.value = Link.lost;
    await tester.pump();
    expect(booth.closed, 0);
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Add to Firman')).onPressed, isNull);
    final doc = booth.show.lib.value.rundown('r1')!.deepCopy();
    doc.segments.singleWhere((s) => s.id == 'g4').name = 'Guest speaker';
    booth.update(doc);
    booth.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, line);
    await _tap(tester, 'Add to Guest speaker');
    await booth.verify(tester);
    expect(booth.saved.single.library, 'Teks rundown');
    expect(booth.added.presentation.presentationId, booth.saved.single.id);
    expect(booth.added.presentation.displayPresetId, isEmpty);
    expect(booth.show.air.value.slide, 1);
    expect(booth.recovery.read('liveAdd/r1/g4/text'), isNull);
  });

  testWidgets('New Live song requires Refine Lyrics before saving the order into the destination', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.song);
    await _tap(tester, 'Create song');
    await tester.enterText(find.byType(EditableText).last, 'First line');
    await tester.pump();
    expect(find.text('Add to Firman'), findsNothing);
    expect(booth.saved, isEmpty);
    await _tap(tester, 'Refine lyrics');
    expect(booth.proposals.single.autoReflow, isTrue);
    final preview = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Slide previews'));
    await tester.tap(preview);
    await tester.pumpAndSettle();
    await _tap(tester, 'Lyrics');
    await _tap(tester, 'Add to Firman');
    await booth.verify(tester);
    expect(booth.saved.single.id, 'fresh');
    expect(booth.added.presentation.groupOrder, ['b-v', 'b-c', 'b-v']);
    expect(booth.recovery.read('liveAdd/r1/g4/song'), isNull);
  });

  testWidgets('Add content opens presentations in a sermon and keeps the on-air card', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.content, language: 'id', width: 420, reduced: true);
    expect(booth.searches.last, 'PPT');
    await tester.tap(find.text(reading().name));
    await tester.pumpAndSettle();
    await _tap(tester, 'Tambah ke Firman');
    await booth.verify(tester);
    expect(booth.added.presentation.presentationId, 'r');
    expect(booth.show.air.value.presentationId, 'a');
  });

  testWidgets('Prepare media uses the booth library and follows the original card across reorders', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.media, segment: 'g3', after: 'i3', width: 420);
    expect(find.text('Prepare media'), findsOneWidget);
    await tester.tap(find.text('Announcements').first);
    await tester.pumpAndSettle();
    expect(find.text('Add after Lagu Pembuka'), findsOneWidget);
    expect(booth.edits, isEmpty);
    final changed = booth.show.lib.value.rundown('r1')!.deepCopy();
    final group = changed.segments[2];
    group.items.insert(0, group.items.removeLast());
    group.items[1].planningTitle = 'Renamed';
    booth.update(changed);
    await tester.pumpAndSettle();
    await _tap(tester, 'Add after Renamed');
    await booth.verify(tester);
    final items = booth.edits.single.replace.segments[2].items;
    expect(items[1].id, 'i3');
    expect(items[2].media.path, 'D:/A.mp4');
    expect(items[2].id, isNotEmpty);
    expect(items[3].id, 'i4');
  });

  testWidgets('Prepare media never redirects a pending selection to a replacement card', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.media, segment: 'g3', after: 'i3', width: 420);
    await tester.tap(find.text('Announcements').first);
    await tester.pumpAndSettle();
    final changed = booth.show.lib.value.rundown('r1')!.deepCopy();
    changed.segments[2].items.removeAt(0);
    booth.update(changed);
    await tester.pumpAndSettle();
    expect(find.textContaining('target card moved'), findsOneWidget);
    expect(find.textContaining('Add after '), findsNothing);
    booth.pane.currentState!.requestClose();
    expect(booth.closed, 1);
    expect(booth.edits, isEmpty);
    expect(booth.commands, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Add content opens media in announcements and adds a selected clip without firing it', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.content, segment: 'g6', width: 420);
    await tester.tap(find.text('Announcements').first);
    await tester.pumpAndSettle();
    await _tap(tester, 'Add to Pengumuman');
    await booth.verify(tester);
    final item = booth.edits.single.replace.segments.singleWhere((s) => s.id == 'g6').items.last;
    expect(item.media.path, 'D:/A.mp4');
    expect(item.media.standalone, isTrue);
  });

  testWidgets('A booth restart during a draft save cannot write a rundown in the new session', (tester) async {
    final booth = _Booth()..saving = Completer<void>();
    await booth.open(tester, LiveAddKind.text);
    await tester.enterText(find.byType(EditableText), 'Do not reroute this note');
    await tester.pump();
    await tester.tap(find.widgetWithText(MpButton, 'Add to Firman'));
    await tester.pump();
    booth.pane.currentState!.requestClose();
    expect(booth.saved, hasLength(1));
    booth.link.value = Link.lost;
    booth.epoch = 'restart';
    booth.link.value = Link.ok;
    booth.saving!.complete();
    await tester.pumpAndSettle();
    expect(booth.closed, 0);
    expect(booth.edits, isEmpty);
    expect(booth.commands, isEmpty);
    expect(find.text('Details changed. Reopen this form.'), findsOneWidget);
  });

  testWidgets('A removed segment leaves an editable draft but no active destination', (tester) async {
    final booth = _Booth();
    await booth.open(tester, LiveAddKind.text);
    final doc = booth.show.lib.value.rundown('r1')!.deepCopy();
    doc.segments.removeWhere((s) => s.id == 'g4');
    booth.update(doc);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Guest speaker');
    await tester.pump();
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Add to Firman')).onPressed, isNull);
    booth.pane.currentState!.requestClose();
    await tester.pumpAndSettle();
    await _tap(tester, 'Discard changes');
    await tester.pump(const Duration(seconds: 1));
    expect(booth.closed, 1);
    expect(booth.saved, isEmpty);
    expect(booth.edits, isEmpty);
    expect(booth.commands, isEmpty);
    expect(booth.recovery.read('liveAdd/r1/g4/text'), isNull);
  });

  testWidgets('A file dialog cannot reserve a Live card after the destination becomes stale', (tester) async {
    final booth = _Booth();
    var current = true;
    final edit = EditView(booth.show, liveDestinationValid: () => current)..show_(EditKind.rundown, id: 'r1');
    final tx = edit.deckTransfer;
    expect(tx.available, isTrue);
    current = false;
    await tx.upload((planId: 'r1', segmentId: 'g4', name: 'Firman', kind: AddTextKind.song),
      (name: 'Notes.pdf', size: 100, send: (_, _, _) async => throw StateError('Unexpected upload'),
        stage: (_) async => throw StateError('Unexpected upload')),
      await S.delegate.load(const Locale('en')));
    expect(booth.edits, isEmpty);
    expect(tx.error, isNotNull);
    edit.dispose();
    await tester.pump();
  });
}
