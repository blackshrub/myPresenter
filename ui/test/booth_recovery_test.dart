import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/edit/edit_controller.dart';
import 'package:mypresenter_ui/edit/edit_screen.dart';
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/plan/plan.dart' show PlanController;
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart' show RundownRail;
import 'package:mypresenter_ui/state/live_edit.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'live_safety_test.dart' show done, key, live;
import 'support.dart' hide group;

class _DelayedCore extends FakeCore {
  final replies = <Completer<Response>>[];
  final edits = <EditPresentation>[];
  String? delayDocument;
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    if (r.hasEditPresentation()) {
      edits.add(r.editPresentation);
    } else if (!r.hasGetPresentation() || r.getPresentation.id != delayDocument) {
      return super.request(r, timeout: timeout);
    }
    final reply = Completer<Response>();
    replies.add(reply);
    return reply.future;
  }

  void saved(int index) => replies[index].complete(Response(done: Done(revision: Int64(index + 2))));
  void offline(int index) => replies[index].completeError(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline'));
}

class _RestartingCore extends CoreClient {
  _RestartingCore({this.protocolMinor = 0}) : super(Uri.parse('ws://127.0.0.1/'));
  @override
  final int protocolMinor;
  final backend = _DelayedCore();
  String epoch = 'first';
  @override
  String get session => epoch;
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) =>
      backend.request(r, timeout: timeout);
}

class _RejectSelection extends FakeCore {
  final selection = Completer<Response>();

  @override
  Future<Response> live(LiveCommand c) {
    if (!c.hasSelectPlaylist()) return super.live(c);
    sent.add(c);
    return selection.future;
  }
}

void main() {
  group('Booth recovery', () {
    testWidgets('a new booth supplies its own presets, font list and mask paths', (tester) async {
      final core = _RestartingCore(protocolMinor: 66);
      addTearDown(core.close);
      final show = ShowController(core)..onSnapshot(snapshot());
      final setup = SetupController(show);
      addTearDown(setup.dispose);
      var library = 'morning';
      var reads = 0;
      core.backend.answer = (r) {
        if (r.hasGetLooks()) return Response(looks: LookList(looks: [LookInfo(id: 'a', name: library)]));
        if (r.hasGetUsage()) {
          reads++;
          return Response(usage: Usage(fonts: [FontInfo(name: library)], masks: [MaskInfo(path: library)]));
        }
        return null;
      };
      show.onSnapshot(snapshot());
      expect(reads, 0, reason: 'do not scan unused editor data');
      await setup.loadLooks();
      await setup.loadUsage();
      expect(setup.usage.value!.masks.single.path, 'morning');
      final late = setup.loadUsage();
      core.epoch = 'second';
      library = 'evening';
      show.onSnapshot(snapshot());
      expect(setup.looks.value, isNull, reason: 'a preset ID can be reused by another booth');
      expect(setup.usage.value, isNull);
      await late;
      await tester.pump();
      expect(setup.looks.value!.looks.single.name, 'evening');
      expect(setup.usage.value!.masks.single.path, 'evening');
      expect(setup.usage.value!.fonts.single.name, 'evening');

      // A library restore also sends a snapshot without restarting the process.
      library = 'restored';
      show.onSnapshot(snapshot());
      await tester.pump();
      expect(setup.usage.value!.masks.single.path, 'restored');
      expect(reads, 4);
    });

    testWidgets('a new library session must wait for its own on-air position', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)
        ..onSnapshot(snapshot())
        ..onTelemetry(telemetry(item: 1, slide: 1))
        ..onTelemetry(telemetry(item: 1, slide: 0)..advanceAt = 6);
      show.onSnapshot(snapshot());
      expect(show.air.value.active, isTrue, reason: 'a new snapshot can come from the same booth session');
      expect(show.lastSlide, 1);
      expect(show.advance.value, isNotNull);
      expect(show.done.value, isNotEmpty);
      show.cueItem(2);
      expect(show.cue.value, isNotNull);
      show.onSnapshot(snapshot());
      expect(show.cue.value, isNotNull, reason: 'reconnecting to the same booth preserves Next');

      core.epoch = 'second';
      show.onSnapshot(snapshot());
      await tester.pump();
      expect(show.air.value.active, isFalse);
      expect(show.lastSlide, isNull);
      expect(show.advance.value, isNull);
      expect(show.done.value, isEmpty);
      expect(show.cue.value, isNull, reason: 'a new process must confirm its own documents and position');
      show.onTelemetry(telemetry(id: 'b', item: 2, slide: 0));
      expect(show.air.value.presentationId, 'b');
      expect(show.liveItem, 2);
      expect(core.backend.sent, isEmpty);
      await core.close();
    });

    testWidgets('a fresh booth cannot reuse the old output report, level meter or Undo receipt', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)..onSnapshot(snapshot());
      var undone = false;
      show.onTelemetry(telemetry(item: 1, slide: 2, audio: 'old.wav')
        ..audioState = AudioState(peakLeft: -1, peakRight: 0, clip: true, device: 'old')
        ..hiddenOutputs.add('bc')
        ..updateReady = 'old');
      show.say(StatusNote(Note.editor, undo: true, onUndo: () async { undone = true; }));
      show.onSnapshot(snapshot());
      expect(show.note.value?.undo, isTrue);
      expect(show.audio.value.track, 'old.wav');
      expect(show.clip.value, isTrue);
      expect(show.hiddenOutputs.value, {'bc'});
      expect(show.outputs.value, isNotEmpty);
      expect(show.meter.value, (-1.0, 0.0));

      core.epoch = 'second';
      show.onSnapshot(snapshot());
      await show.undo();
      expect(undone, isFalse);
      expect(show.audio.value, const AudioView());
      expect(show.meter.value, (-120.0, -120.0));
      expect(show.clip.value, isFalse);
      expect(show.hiddenOutputs.value, isEmpty);
      expect(show.outputs.value, isEmpty);
      expect(show.updateReady.value, isEmpty);

      show.onTelemetry(telemetry(audio: 'new.wav')..audioState = AudioState(peakLeft: -26, peakRight: -17));
      expect(show.meter.value, (-26.0, -17.0));
      expect(show.audio.value.track, 'new.wav');
      expect(core.backend.sent, isEmpty);
      await core.close();
    });

    testWidgets('Edit cannot undo old rundown work on a new booth with the same IDs and revision', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
      final plan = PlanController(show)..choosePlaylist('r1');
      var undone = false;
      final receipt = StatusNote(Note.editor, undo: true, onUndo: () async { undone = true; });
      await plan.remove(flat(plan.document!).ids.indexOf('i4'));
      plan.rememberEdit('r1', plan.document!.revision, receipt);
      show.onSnapshot(sundayRundownSnapshot());
      expect(plan.canUndo, isTrue);
      expect(plan.lastEdit, same(receipt));
      core.epoch = 'second';
      show.onSnapshot(sundayRundownSnapshot());
      await plan.undoEdit();
      expect(undone, isFalse);
      expect(plan.canUndo, isFalse);
      expect(plan.lastEdit, isNull);
      plan.dispose();
      await tester.pump(const Duration(seconds: 10));
      await core.close();
    });

    testWidgets('a queued edit and an incoming passage stay on their original booth', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)..onSnapshot(snapshot());
      final writes = <Request>[];
      core.backend.answer = (r) {
        if (r.hasMakeScripture()) {
          final passage = reading()..id = 'old-passage';
          return Response(presentation: PresentationDoc(presentation: passage, revision: Int64(1)));
        }
        if (r.hasEditPlaylist()) writes.add(r);
        return null;
      };
      final queued = show.editPlaylist('pl', [PlaylistOp(remove: 1)]);
      final incoming = show.addScripture('John 3:16', 'John 3:16');
      core.epoch = 'second';
      show.onSnapshot(snapshot());
      await Future.wait([
        expectLater(queued, throwsA(isA<CoreError>())),
        expectLater(incoming, throwsA(isA<CoreError>())),
      ]);
      expect(writes, isEmpty);
      expect(show.lib.value.presentations, isNot(contains('old-passage')));
      expect(show.doc('old-passage'), isNull);
      await core.close();
    });

    testWidgets('a replacement booth cannot confirm a pending edit by reusing its revision', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
      core.backend.answer = (r) => r.hasEditRundown() ? Response(done: Done(revision: Int64(2))) : null;
      final saved = show.editRundown(show.lib.value.rundown('r1')!.deepCopy()..name = 'Revised');
      final rejected = expectLater(saved, throwsA(isA<CoreError>().having((e) => e.code, 'code',
          ErrorCode.ERROR_CODE_STALE_REVISION)));
      await tester.pump();
      core.epoch = 'second';
      show.onSnapshot(sundayRundownSnapshot()..rundowns.first.revision = Int64(2));
      await rejected;
      expect(show.lib.value.rundown('r1')!.name, isNot('Revised'));
      await core.close();
    });

    testWidgets('a restarted booth replaces a clean song even when the revision is identical', (tester) async {
      final core = _RestartingCore();
      final show = ShowController(core)..onSnapshot(snapshot());
      final edit = EditController(show);
      await edit.open('a');
      await tester.pump();
      final original = show.cachedDoc('a')!;
      final changed = songA()..name = 'Updated at the booth';
      changed.groups.first.slides.first.elements.first.text.text = 'Updated words';
      var fetched = 0;
      core.backend.answer = (r) {
        if (!r.hasGetPresentation() || r.getPresentation.id != 'a') return null;
        fetched++;
        return Response(presentation: PresentationDoc(presentation: changed, revision: Int64.ONE));
      };
      show.onSnapshot(snapshot());
      await tester.pump();
      expect(show.cachedDoc('a'), same(original));
      expect(fetched, 0, reason: 'same process, same revision');
      core.epoch = 'second';
      show.onSnapshot(snapshot());
      await tester.pump();
      expect(fetched, 1, reason: 'the grid and editor share the same request');
      expect(show.cachedDoc('a')!.presentation.name, changed.name);
      expect(edit.doc!.name, changed.name);
      expect(edit.field.text, contains('Updated words'));
      expect(core.backend.edits, isEmpty);
      expect(edit.edits.conflict.value, isNull);
      edit.dispose();
      await core.close();
    });

    for (final typingDuringFetch in [false, true]) {
      testWidgets('a restart cannot overwrite a local draft (typing during fetch: $typingDuringFetch)', (tester) async {
        final core = _RestartingCore();
        final show = ShowController(core)..onSnapshot(snapshot());
        final edit = EditController(show);
        await edit.open('a');
        await tester.pump();
        final draft = '${edit.field.text}\n\nLocal draft';
        if (!typingDuringFetch) edit.field.text = draft;
        core.backend.delayDocument = 'a';
        core.epoch = 'second';
        show.onSnapshot(snapshot());
        if (typingDuringFetch) edit.field.text = draft;
        await edit.edits.flush();
        final fresh = songA()..name = 'The booth copy';
        core.backend.replies.single.complete(Response(
          presentation: PresentationDoc(presentation: fresh, revision: Int64.ONE),
        ));
        await tester.pump(const Duration(seconds: 3));
        expect(core.backend.edits, isEmpty);
        expect(edit.field.text, draft);
        expect(edit.edits.conflict.value, (id: 'a', revision: Int64.ONE));
        core.backend.delayDocument = null;
        if (typingDuringFetch) {
          final save = edit.edits.overwrite('a');
          await tester.pump();
          expect(core.backend.edits.single.baseRevision, Int64.ONE);
          core.backend.saved(1);
          await save;
        } else {
          expect(await edit.reloadConflict(), isTrue);
          expect(edit.field.text, isNot(draft));
          expect(core.backend.edits, isEmpty);
        }
        expect(edit.edits.conflict.value, isNull);
        expect(edit.edits.busy.value, isFalse);
        edit.dispose();
        await core.close();
      });
    }

    testWidgets('fast keys do not use the outgoing card length while a presentation is opening', (tester) async {
      final core = _DelayedCore()..delayDocument = 'b'..protocolMinor = 35;
      final data = snapshot();
      data.presentations.firstWhere((p) => p.id == 'b').library = 'PPT';
      final show = ShowController(core)..onSnapshot(data)..onTelemetry(telemetry(item: 1, slide: 0));
      await tester.pump();
      core.hold = true;
      final take = show.clickTarget(show.itemTarget(2)!);
      expect(show.pending.value?.presentationId, 'b');
      await show.goNext();
      await show.goPrevious();
      expect(core.sent, [goItem(2)]);
      core.release();
      await take;
      show.onTelemetry(telemetry(id: 'b', item: 2, slide: 0)..deckBoundary = true);
      expect(show.next?.index, 1);
      core.replies.single.complete(Response(presentation: PresentationDoc(presentation: songB())));
      await tester.pump();
      expect(show.next?.presentationId, 'b');
      await done(tester);
    });

    testWidgets('a refused playlist cannot send an item against the previous playlist', (tester) async {
      final core = _RejectSelection();
      final data = snapshot();
      data.playlists.add(data.playlists.first.deepCopy()..id = 'other');
      final show = ShowController(core)..onSnapshot(data)..onTelemetry(telemetry(item: 1, slide: 0));
      final selection = show.selectPlaylist('other');
      show.cueItem(2);
      final take = show.goNext();
      expect(core.sent, [LiveCommand(selectPlaylist: 'other')]);
      core.selection.completeError(CoreError(ErrorCode.ERROR_CODE_REJECTED, 'changed'));
      await Future.wait([selection, take]);
      expect(show.playlistId.value, 'pl');
      expect(core.sent, hasLength(1));
      expect(show.pending.value, isNull);
      await done(tester);
    });

    testWidgets('a failed take retains the explicit cue until the operator retries', (tester) async {
      final core = FakeCore();
      final show = ShowController(core)..onSnapshot(snapshot())..onTelemetry(telemetry(item: 1, slide: 0));
      show.cueItem(2);
      final target = show.cue.value!;
      core.link.value = Link.lost;
      await show.goNext();
      expect(show.next, target);
      core.link.value = Link.ok;
      await show.goNext();
      expect(show.cue.value, isNull);
      expect(core.sent.last, target.commands.last);
      await done(tester);
    });

    test('a stale canvas stays local and a second conflict requires a new decision', () {
      fakeAsync((clock) {
        final core = _DelayedCore();
        final edits = LiveEdits(core)..opened('a', Int64.ONE);
        void changed(int request, int revision) {
          core.replies[request].completeError(CoreError(ErrorCode.ERROR_CODE_STALE_REVISION,
              'changed', currentRevision: Int64(revision)));
          clock.flushMicrotasks();
        }

        edits.elements('a', 'a1', [Element(text: TextBox(text: 'mine'))], finished: true);
        clock.flushMicrotasks();
        changed(0, 4);
        edits.elements('a', 'a1', [Element(text: TextBox(text: 'newer'))], finished: true);
        edits.flush();
        clock.flushMicrotasks();
        expect(core.edits, hasLength(1));
        expect(edits.busy.value, isTrue);
        edits.overwrite('a');
        clock.flushMicrotasks();
        expect(core.edits.last.baseRevision, Int64(4));
        expect(core.edits.last.ops.single.setSlideElements.elements.single.text.text, 'newer');
        changed(1, 7);
        expect(edits.conflict.value?.revision, Int64(7));
        expect(core.edits, hasLength(2));
        edits.useLatest('a', Int64(7));
        expect(edits.busy.value, isFalse);
        edits.dispose();
      });
    });

    testWidgets('a folded Live segment follows its identity when an earlier card moves', (tester) async {
      await tester.runAsync(loadFonts);
      final (show, core, _) = await live(tester, rundownTelemetry(slide: 0));
      Finder inRail(String name) => find.descendant(of: find.byType(RundownRail), matching: find.text(name));
      await tester.pumpAndSettle();
      expect(inRail('Lagu Pembuka'), findsOneWidget);
      await tester.tap(inRail('Praise & Worship'));
      await tester.pumpAndSettle();
      expect(inRail('Lagu Pembuka'), findsNothing);
      final r = sundayRundownSnapshot().rundowns.first..revision = Int64(2);
      r.segments.last.items.add(r.segments[1].items.removeLast());
      show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
      await tester.pumpAndSettle();
      expect(inRail('Lagu Pembuka'), findsNothing);
      await tester.tap(inRail('Praise & Worship'));
      await tester.pumpAndSettle();
      expect(inRail('Lagu Pembuka'), findsOneWidget);
      expect(core.sent, isEmpty);
      await done(tester);
    });

    testWidgets('a conflicting song stays editable until the operator confirms a successful reload', (tester) async {
      await tester.runAsync(loadFonts);
      final (_, core, _) = await live(tester, rundownTelemetry(slide: 0));
      tester.view.physicalSize = const Size(1366, 768);
      await key(tester, LogicalKeyboardKey.f12);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }
      await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
      await tap(find.text('Edit lyrics'));
      final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
      const liveEdit = 'Changes to the live slide stay off the screens until you select Apply to Live';
      expect(find.text(liveEdit), findsOneWidget);
      core.link.value = Link.lost;
      await tester.pump();
      expect(find.text(liveEdit), findsNothing);
      expect(find.text('Last known data. Live controls are paused.'), findsWidgets);
      core.link.value = Link.ok;
      await tester.pump();
      expect(find.text(liveEdit), findsOneWidget);
      final previous = core.answer;
      final stored = edit.doc!.deepCopy()..name = 'Booth copy';
      var saves = 0;
      var online = false;
      core.answer = (r) {
        if (r.hasEditPresentation()) {
          saves++;
          throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'changed', currentRevision: Int64(9));
        }
        if (r.hasGetPresentation() && r.getPresentation.id == stored.id) {
          if (!online) throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline');
          return Response(presentation: PresentationDoc(presentation: stored, revision: Int64(9)));
        }
        return previous?.call(r);
      };
      final original = edit.field.text;
      edit.field.text = '$original\n\nDraft';
      await edit.edits.flush();
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('Use booth version…'), findsOneWidget);
      core.link.value = Link.lost;
      await tester.pump();
      expect(find.text(liveEdit), findsNothing);
      expect(edit.field.text, endsWith('Draft'));
      core.link.value = Link.ok;
      await tester.pump();
      await tap(find.text('Use my version…'));
      await key(tester, LogicalKeyboardKey.escape);
      expect(saves, 1);
      await tap(find.text('Use booth version…'));
      await tap(find.text('Discard changes and reload'));
      expect(edit.field.text, endsWith('Draft'));
      expect(find.text('Could not load the booth version. Your draft is still here.'), findsOneWidget);
      online = true;
      await tap(find.text('Use booth version…'));
      await tap(find.text('Discard changes and reload'));
      expect(edit.field.text, original);
      expect(edit.doc!.name, 'Booth copy');
      expect(edit.edits.busy.value, isFalse);
      expect(find.text('Use booth version…'), findsNothing);
      expect(saves, 1);
      expect(core.sent, isEmpty);
      await done(tester);
    });

    test('saving lasts until the final queued word is acknowledged', () {
      fakeAsync((clock) {
        final core = _DelayedCore();
        final edits = LiveEdits(core)..opened('a', Int64.ONE);
        edits.typed('a', 'a1', 0, 'first ');
        edits.typed('a', 'a1', 0, 'first second ');
        clock.flushMicrotasks();
        core.saved(0);
        clock.flushMicrotasks();
        expect(core.edits, hasLength(2));
        expect(edits.busy.value, isTrue);
        core.saved(1);
        clock.flushMicrotasks();
        expect(edits.busy.value, isFalse);
        edits.dispose();
      });
    });

    test('retry cannot restore older text over a newer word', () {
      fakeAsync((clock) {
        final core = _DelayedCore();
        final edits = LiveEdits(core)..opened('a', Int64.ONE);
        edits.typed('a', 'a1', 0, 'first ');
        clock.flushMicrotasks();
        edits.typed('a', 'a1', 0, 'first second ');
        core.offline(0);
        clock.flushMicrotasks();
        if (core.replies.length == 2) core.saved(1);
        clock.flushMicrotasks();
        edits.flush();
        clock.flushMicrotasks();
        expect(core.edits.last.ops.last.setSlideText.text, 'first second ');
        if (!core.replies.last.isCompleted) core.saved(core.replies.length - 1);
        clock.flushMicrotasks();
        expect(edits.busy.value, isFalse);
        edits.dispose();
      });
    });

    test('a meaning warning holds words already queued behind the first request', () {
      fakeAsync((clock) {
        final core = _DelayedCore();
        final edits = LiveEdits(core)..opened('a', Int64.ONE);
        edits.typed('a', 'a1', 0, 'Engkau ');
        edits.typed('a', 'a1', 0, 'Engkau baik ');
        clock.flushMicrotasks();
        core.replies.first.completeError(CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'confirm'));
        clock.flushMicrotasks();
        expect(edits.confirming.value?.id, 'a');
        expect(core.edits, hasLength(1));
        edits.keep('a');
        clock.flushMicrotasks();
        expect(core.edits[1].confirmMeaningChange, isTrue);
        core.saved(1);
        clock.flushMicrotasks();
        expect(core.edits.last.ops.last.setSlideText.text, 'Engkau baik ');
        core.saved(2);
        clock.flushMicrotasks();
        expect(edits.busy.value, isFalse);
        edits.dispose();
      });
    });

    test('a late document response cannot resurrect a removed song', () async {
      final core = _DelayedCore()..delayDocument = 'a';
      final show = ShowController(core)..onSnapshot(snapshot());
      final load = show.loadDoc('a');
      show.onEvent(Event(presentationRemoved: PresentationRemoved(id: 'a')));
      core.replies.single.complete(Response(presentation: PresentationDoc(presentation: songA(), revision: Int64.ONE)));
      expect(await load, isNull);
      expect(show.cachedDoc('a'), isNull);
    });

    test('a newer revision during initial load replaces the obsolete reply', () async {
      final core = _DelayedCore()..delayDocument = 'a';
      final show = ShowController(core)..onSnapshot(snapshot());
      final load = show.loadDoc('a');
      final summary = snapshot().presentations.first..revision = Int64(2);
      show.onEvent(Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(2), summary: summary)));
      core.delayDocument = null;
      core.answer = (r) => Response(presentation: PresentationDoc(presentation: songA()..name = 'latest', revision: Int64(2)));
      core.replies.single.complete(Response(presentation: PresentationDoc(presentation: songA(), revision: Int64.ONE)));
      expect((await load)?.presentation.name, 'latest');
    });

    test('removing the prepared card removes its command, even before telemetry', () async {
      final core = FakeCore();
      final show = ShowController(core)..onSnapshot(sundayRundownSnapshot())..onTelemetry(rundownTelemetry(slide: 0));
      await show.loadDoc('a');
      show.cueItem(flat(show.lib.value.rundown('r1')!).ids.indexOf('i4'));
      expect(show.cue.value!.commands.single.goItemId, 'i4');
      final r = sundayRundownSnapshot().rundowns.first..revision = Int64(2);
      r.segments[2].items.removeAt(1);
      show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
      expect(show.cue.value, isNull);
      expect(show.next!.commands.single.goSlide.itemId, 'i3');
      expect(core.sent, isEmpty);
    });

    test('the prepared playlist command follows the card when a header is inserted', () async {
      final core = FakeCore();
      final show = ShowController(core)..onSnapshot(snapshot())..onTelemetry(telemetry(slide: 0, item: 1));
      await show.loadDoc('b');
      show.cueItem(2);
      show.onEvent(Event(playlistChanged: PlaylistChanged(id: 'pl', revision: Int64(2), ops: [
        PlaylistOp(insert: ItemInsert(index: 1, item: PlaylistItem(header: 'Welcome'))),
      ])));
      expect(show.cue.value?.item, 3);
      expect(show.next!.commands.single.goItem, 3);
    });

    test('reconnecting follows the prepared occurrence and clears it if its material changed', () async {
      final core = FakeCore();
      final show = ShowController(core)..onSnapshot(sundayRundownSnapshot())..onTelemetry(rundownTelemetry(slide: 0));
      await show.loadDoc('b');
      show.cueItem(flat(show.lib.value.rundown('r1')!).ids.indexOf('i6'));
      final sync = sundayRundownSnapshot();
      final r = sync.rundowns.first..revision = Int64(2);
      r.segments[2].items.removeAt(1);
      show.onSnapshot(sync);
      expect(show.cue.value?.item, flat(r).ids.indexOf('i6'));
      expect(show.next!.commands.single.goItemId, 'i6');
      final updated = r.deepCopy()..revision = Int64(3);
      updated.segments[4].items.single.presentation.presentationId = 'a';
      show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: updated.revision, rundown: updated)));
      expect(show.cue.value, isNull);
      expect(core.sent, isEmpty);
    });
  });
}
