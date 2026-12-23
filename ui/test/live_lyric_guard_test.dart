import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, TextRange;
import 'package:flutter/widgets.dart' show Size, TextEditingValue, TextSelection;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/edit/edit_controller.dart';
import 'package:mypresenter_ui/edit/edit_screen.dart';
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/state/show.dart';

import 'live_safety_test.dart' show done, key, live;
import 'support.dart';

class _Booth extends FakeCore {
  _Booth() {
    protocolMinor = 35;
  }
  final writes = <EditPresentation>[];
  CoreError? reject;
  Completer<Response>? delay;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (!r.hasEditPresentation()) return super.request(r, timeout: timeout);
    writes.add(r.editPresentation);
    if (reject != null) throw reject!;
    final reply = delay;
    delay = null;
    return reply == null ? Response(done: Done(revision: Int64(writes.length + 1))) : await reply.future;
  }
}

Future<(EditController, _Booth)> _song({int at = 0}) async {
  final core = _Booth();
  final show = ShowController(core)
    ..onSnapshot(snapshot())
    ..onTelemetry(telemetry(slide: at, item: 1));
  final edit = EditController(show);
  await edit.open('a');
  core.sent.clear();
  return (edit, core);
}

void _word(EditController edit, String from, String to) {
  final text = edit.field.text.replaceFirst(from, to);
  edit.field.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.indexOf(to) + to.length),
  );
}

void main() {
  testWidgets('The second chorus holds its source. Cancel keeps a separate slide that already saved', (tester) async {
    final (edit, core) = await _song(at: 6);
    _word(edit, 'satu chorus', 'chorus.');
    expect(edit.liveDraft.value, isTrue);
    _word(edit, 'satu bait pertama', 'verse.');
    await tester.pump(const Duration(seconds: 2));
    expect(core.writes.single.protectLiveLyrics, isTrue);
    expect(core.writes.single.ops.single.setSlideText.slideId, 'a1');
    await edit.open('b');
    edit.close();
    expect(edit.id.value, 'a');
    expect(edit.field.text, contains('chorus.'));
    expect(await edit.cancelLiveDraft(), isTrue);
    expect(edit.field.text, contains('satu chorus'));
    expect(edit.field.text, contains('verse.'));
    expect(edit.edits.busy.value, isFalse);
    edit.dispose();
    await tester.pump();
    expect(core.writes, hasLength(1));
    expect(core.sent, isEmpty);
  });

  testWidgets('Live during debounce holds the draft across Next and reconnect', (tester) async {
    final (edit, core) = await _song();
    _word(edit, 'tiga bait pertama', 'changed');
    expect(edit.liveDraft.value, isFalse);
    await tester.pump(const Duration(milliseconds: 700));
    edit.show.onTelemetry(telemetry(slide: 1, item: 1));
    expect(edit.liveDraft.value, isTrue);
    edit.show.onTelemetry(telemetry(slide: 3, item: 1));
    core.link.value = Link.lost;
    expect(await edit.applyLiveDraft(), isFalse);
    core.link.value = Link.ok;
    edit.show.onSnapshot(snapshot());
    await tester.pump(const Duration(seconds: 3));
    await edit.edits.flush();
    expect(core.writes, isEmpty);
    expect(edit.liveDraftOnAir, isFalse);
    expect(await edit.applyLiveDraft(), isTrue);
    expect(core.writes.single.protectLiveLyrics, isTrue, reason: 'a save after Next still needs the booth check');
    expect(core.writes.single.ops.single.setSlideText.slideId, 'a2');
    expect(edit.liveDraft.value, isFalse);
    edit.dispose();
  });

  testWidgets('A split on air holds the entire draft. Deleting all lyrics also stays local', (tester) async {
    final (edit, core) = await _song();
    final original = edit.field.text;
    _word(edit, 'satu bait pertama', 'one\n\ntwo');
    _word(edit, 'one', 'new.');
    await tester.pump(const Duration(seconds: 3));
    expect(edit.liveDraft.value, isTrue);
    expect(await edit.cancelLiveDraft(), isTrue);
    expect(edit.field.text, original);
    edit.field.clear();
    await tester.pump();
    expect(edit.liveDraft.value, isTrue);
    expect(core.writes, isEmpty);
    edit.dispose();
    await tester.pump();
    expect(core.writes, isEmpty, reason: 'disposal must never publish a draft');
  });

  testWidgets('An earlier split that preserves the live slide still autosaves', (tester) async {
    final (edit, core) = await _song(at: 3);
    _word(edit, 'satu bait pertama', 'one\n\ntwo');
    await tester.pump(const Duration(seconds: 2));
    expect(edit.liveDraft.value, isFalse);
    expect(core.writes.single.ops.single.hasReplace(), isTrue);
    expect(core.writes.single.protectLiveLyrics, isTrue);
    edit.dispose();
  });

  testWidgets('Live order and slide range both override the stored song order', (tester) async {
    final (edit, core) = await _song();
    edit.show.onTelemetry(
      telemetry(item: 1, slide: 0)
        ..groupOrder.addAll(['a-c', 'a-v1', 'a-c'])
        ..slideRange = SlideRange(firstSlideId: 'a4'),
    );
    _word(edit, 'tiga chorus', 'changed.');
    await tester.pump();
    expect(edit.liveDraftOnAir, isTrue);
    expect(core.writes, isEmpty);
    expect(await edit.applyLiveDraft(), isTrue);
    expect(core.writes.single.protectLiveLyrics, isFalse);
    expect(core.writes.single.ops.single.setSlideText.slideId, 'a4');
    expect(core.sent, isEmpty);
    edit.dispose();
  });

  testWidgets('Next protects an edit queued behind an earlier save', (tester) async {
    final (edit, core) = await _song();
    final pending = core.delay = Completer<Response>();
    _word(edit, 'satu chorus', 'first.');
    await tester.pump();
    _word(edit, 'tiga bait pertama', 'second.');
    edit.show.onTelemetry(telemetry(item: 1, slide: 1));
    edit.show.onTelemetry(telemetry(item: 1, slide: 2));
    pending.complete(Response(done: Done(revision: Int64(2))));
    await tester.pump(const Duration(seconds: 2));
    expect(core.writes, hasLength(1));
    expect(edit.liveDraft.value, isTrue);
    edit.dispose();
  });

  testWidgets('Next holds one queued lyric without losing other words from the same paste', (tester) async {
    final (edit, core) = await _song();
    final pending = core.delay = Completer<Response>();
    _word(edit, 'satu chorus', 'first.');
    await tester.pump();
    _word(edit, 'tiga bait pertama', 'next');
    _word(edit, 'satu bridge', 'safe');
    await tester.pump(const Duration(seconds: 1));
    edit.show.onTelemetry(telemetry(item: 1, slide: 1));
    pending.complete(Response(done: Done(revision: Int64(2))));
    await tester.pump();
    expect(core.writes.last.ops.single.setSlideText.slideId, 'a7');
    expect(await edit.cancelLiveDraft(), isTrue);
    expect(edit.field.text, contains('tiga bait pertama'));
    expect(edit.field.text, contains('safe'));
    expect(edit.edits.busy.value, isFalse);
    edit.dispose();
  });

  testWidgets('Another operator changing this lyric does not overwrite or publish our draft', (tester) async {
    final (edit, core) = await _song();
    _word(edit, 'satu bait pertama', 'local.');
    edit.show.onEvent(
      Event(
        presentationChanged: PresentationChanged(
          id: 'a',
          revision: Int64(3),
          ops: [
            PresentationOp(
              setSlideText: SlideText(slideId: 'a1', text: 'other'),
            ),
          ],
        ),
      ),
    );
    expect(edit.edits.conflict.value?.revision, Int64(3));
    expect(edit.field.text, contains('local.'));
    expect(await edit.applyLiveDraft(), isFalse);
    await edit.edits.overwrite('a');
    expect(core.writes, isEmpty);
    expect(await edit.applyLiveDraft(), isTrue);
    expect(core.writes.single.baseRevision, Int64(3));
    expect(core.writes.single.protectLiveLyrics, isFalse);
    edit.dispose();
  });

  testWidgets('A title that the booth could not store cannot overwrite another edit on retry', (tester) async {
    final (edit, core) = await _song();
    core.reject = CoreError(ErrorCode.ERROR_CODE_SAVE_FAILED, 'disk');
    await edit.rename('New name');
    expect(edit.edits.busy.value, isTrue);
    expect(edit.doc!.name, 'New name');
    core.reject = CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'conflict', currentRevision: Int64(4));
    await tester.pump(const Duration(seconds: 3));
    expect(core.writes, hasLength(2));
    expect(edit.edits.conflict.value?.revision, Int64(4));
    expect(edit.doc!.name, 'New name');
    core.reject = null;
    await edit.retrySave();
    expect(core.writes, hasLength(2));
    await edit.edits.overwrite('a');
    expect(core.writes.last.baseRevision, Int64(4));
    expect(core.writes.last.ops.single.setName, 'New name');
    expect(edit.edits.busy.value, isFalse);
    expect(edit.failure.value, isNull);
    expect(core.sent, isEmpty);
    edit.dispose();
  });

  testWidgets('A queued title keeps the newest spelling if an earlier save fails', (tester) async {
    final (edit, core) = await _song();
    final wait = core.delay = Completer<Response>();
    final first = edit.rename('First');
    await tester.pump();
    final second = edit.rename('Last');
    wait.completeError(CoreError(ErrorCode.ERROR_CODE_SAVE_FAILED, 'disk'));
    await Future.wait([first, second]);
    expect(edit.doc!.name, 'Last');
    expect(core.writes, hasLength(1));
    await edit.retrySave();
    expect(core.writes.last.ops.single.setName, 'Last');
    expect(edit.failure.value, isNull);
    expect(edit.edits.busy.value, isFalse);
    await tester.pump(const Duration(seconds: 4));
    expect(core.writes, hasLength(2));
    edit.dispose();
  });

  testWidgets('A late booth rejection and a failed Apply keep the draft without a retry', (tester) async {
    final (edit, core) = await _song();
    core.reject = CoreError(ErrorCode.ERROR_CODE_REJECTED, 'LIVE_LYRICS_CHANGED');
    _word(edit, 'tiga bait pertama', 'rejected.');
    await tester.pump();
    expect(edit.liveDraftOnAir, isTrue);
    expect(core.writes.single.protectLiveLyrics, isTrue);
    core.reject = CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'offline');
    expect(await edit.applyLiveDraft(), isFalse);
    expect(core.writes.last.protectLiveLyrics, isFalse);
    await tester.pump(const Duration(seconds: 4));
    expect(core.writes, hasLength(2));
    expect(edit.liveDraft.value, isTrue);
    expect(edit.field.text, contains('rejected.'));
    core.reject = null;
    expect(await edit.applyLiveDraft(), isTrue);
    expect(core.writes, hasLength(3));
    edit.dispose();
  });

  testWidgets('Ctrl+E follows the saved occurrence when a page moved before the live chorus', (tester) async {
    final report = rundownTelemetry(slide: 5)..revisedSlide = 6;
    final (_, core, edits) = await live(tester, report, fake: _Booth()..protocolMinor = 51);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    expect(edit.selectedSlideId, 'a3');
    expect(edit.orderSection.value, 3);
    expect(edit.liveSlideId, edit.selectedSlideId);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(tester);
  });

  testWidgets('Ctrl+E starts at the live chorus. F8 waits for composition and never moves the draft', (tester) async {
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 6), fake: _Booth());
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(tester, LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    final edit = tester.widget<EditScreen>(find.byType(EditScreen)).edit;
    expect(edit.selectedSlideId, 'a3');
    expect(edit.orderSection.value, 3);
    expect(tester.widget<LyricsEditor>(find.byType(LyricsEditor)).focus.hasFocus, isTrue);
    _word(edit, 'satu chorus', 'koor');
    final cursor = edit.field.selection;
    edit.field.value = edit.field.value.copyWith(
      composing: TextRange(start: cursor.baseOffset - 4, end: cursor.baseOffset),
    );
    await tester.pump();
    await key(tester, LogicalKeyboardKey.f8);
    expect(core.sent, isEmpty);
    edit.field.clearComposing();
    await key(tester, LogicalKeyboardKey.f8);
    expect(core.sent, hasLength(1));
    show.onTelemetry(rundownTelemetry(slide: 7));
    await tester.pumpAndSettle();
    expect(edit.selectedSlideId, 'a3');
    expect(edit.field.selection, cursor);
    expect(edit.liveDraft.value, isTrue);
    expect((core as _Booth).writes, isEmpty);
    expect(find.text('Save changes'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Undo to the saved lyric clears the draft without a write', (tester) async {
    final (edit, core) = await _song();
    final original = edit.field.value;
    _word(edit, 'satu bait pertama', 'one.');
    edit.field.value = original;
    await tester.pump(const Duration(seconds: 2));
    expect(edit.liveDraft.value, isFalse);
    expect(edit.edits.busy.value, isFalse);
    expect(core.writes, isEmpty);
    edit.dispose();
  });

  testWidgets('Meaning review stays separate from live approval on a verified song', (tester) async {
    final (edit, core) = await _song();
    _word(edit, 'satu bait pertama', 'one.');
    core.reject = CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'check');
    expect(await edit.applyLiveDraft(), isFalse);
    expect(edit.edits.confirming.value, isNotNull);
    core.reject = null;
    await edit.keepChange();
    expect(core.writes, hasLength(2));
    expect(core.writes.last.confirmMeaningChange, isTrue);
    expect(edit.liveDraft.value, isFalse);
    expect(edit.edits.confirming.value, isNull);
    edit.dispose();
  });

  testWidgets('Saving a correction for the next take keeps its guard through meaning review', (tester) async {
    final (edit, core) = await _song();
    _word(edit, 'satu bait pertama', 'one.');
    expect(await edit.applyLiveDraft(forNextTake: true), isFalse, reason: 'older booth');
    expect(core.writes, isEmpty);
    core.protocolMinor = 51;
    expect(edit.canSaveForNextTake, isTrue);
    core.reject = CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'review');
    expect(await edit.applyLiveDraft(forNextTake: true), isFalse);
    expect(edit.edits.confirming.value, isNotNull);
    core.reject = null;
    await edit.keepChange();
    expect(core.writes, hasLength(2));
    expect(core.writes.every((e) => e.protectLiveLyrics && e.saveLyricsForNextTake), isTrue);
    expect(core.writes.last.confirmMeaningChange, isTrue);
    expect(edit.liveDraft.value, isFalse);
    expect(core.sent, isEmpty);
    edit.dispose();
  });

  testWidgets('Full editor shows Apply to Live and Cancel without sending any cue', (tester) async {
    await tester.runAsync(loadFonts);
    final (show, core, _) = await live(tester, rundownTelemetry(slide: 0), fake: _Booth());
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
    final original = edit.field.text;
    final bounds = tester.getRect(find.byType(LyricsEditor));
    _word(edit, 'satu bait pertama', 'new.');
    await tester.pump(const Duration(seconds: 2));
    expect(tester.getRect(find.byType(LyricsEditor)), bounds);
    expect(find.text('Apply to Live'), findsOneWidget);
    expect(find.text('Save without showing'), findsNothing);
    expect(find.text('Saving…'), findsNothing);
    expect(tester.getRect(find.text('Apply to Live')).left, lessThan(tester.getRect(find.text('Cancel')).left), reason: 'the main button comes first');
    await tap(find.text('Cancel'));
    expect(edit.field.text, original);
    expect((core as _Booth).writes, isEmpty);
    _word(edit, 'satu bait pertama', 'new.');
    await tester.pumpAndSettle();
    await tap(find.text('Apply to Live'));
    expect(core.writes.single.ops.single.setSlideText.slideId, 'a1');
    expect(find.text('Apply to Live'), findsNothing);
    expect(core.sent, isEmpty);
    expect(find.text('On air now'), findsNothing, reason: 'the booth has not shown it yet');
    final revision = edit.edits.savedRevision(edit.id.value!)!;
    show.onTelemetry(rundownTelemetry(slide: 0)..onAirRevision = revision);
    await tester.pumpAndSettle();
    expect(find.text('On air now'), findsOneWidget);
    expect(find.text('Saved').hitTestable(), findsNothing);
    expect(find.textContaining('until you select Apply to Live'), findsNothing);
    show.onTelemetry(rundownTelemetry(slide: 1)..onAirRevision = revision);
    await tester.pumpAndSettle();
    expect(find.text('On air now'), findsNothing, reason: 'another slide is on air');
    expect(find.textContaining('until you select Apply to Live'), findsOneWidget);
    await done(tester);
  });
}
