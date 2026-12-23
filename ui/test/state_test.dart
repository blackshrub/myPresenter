// The pure parts: playing order, group letters, and the live-edit send path (owner's safeguard: the
// slide on air updates per finished word or after a 1 s pause, never mid-word).
import 'package:fake_async/fake_async.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/state/live_edit.dart';
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/state/slides.dart';

import 'support.dart';

class EditCore extends FakeCore {
  final edits = <EditPresentation>[];
  var revision = Int64(1);
  var stale = false;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (!r.hasEditPresentation()) return super.request(r);
    edits.add(r.editPresentation);
    if (stale || r.editPresentation.baseRevision != revision) {
      stale = false;
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'stale', currentRevision: revision);
    }
    revision += 1;
    return Response(done: Done(revision: revision));
  }
}

void main() {
  test('Live video progress accepts booth updates in JavaScript and on the desktop', () {
    final core = FakeCore();
    final show = ShowController(core)..onSnapshot(snapshot());
    void frame(double time, {double end = 48.125}) {
      show.onTelemetry(telemetry(id: 'a', slide: 0, item: 1)
        ..videoStart = 42
        ..videoEnd = end
        ..time = time
        ..hiddenOutputs.add('bc'));
    }
    frame(41.95);
    expect(show.video.value, (0, 6125));
    frame(44.38);
    expect(show.video.value, (2300, 6125));
    frame(48.13);
    expect(show.video.value, (6125, 6125));
    expect(show.hiddenOutputs.value, {'bc'}, reason: 'an update must also reach the monitor controls');
    frame(43.8, end: 42 + 5000000);
    expect(show.video.value, (1000, 5000000000));
    show.onTelemetry(telemetry(id: 'a', slide: 1, item: 1));
    expect(show.video.value, isNull);
    expect(show.hiddenOutputs.value, isEmpty);
  });

  test('slides play in the selected arrangement, as the core plays them', () {
    final order = slidesInOrder(songA());
    expect(order.map((s) => s.slide.id), ['a1', 'a2', 'a3', 'a4', 'a5', 'a6', 'a3', 'a4', 'a7']);
    expect(order.map((s) => s.index), List.generate(9, (i) => i));
    expect(order[2].partName, 'Chorus');
    expect(order[6].partName, 'Chorus · 2');
    expect(order[7].atIndex(1).partName, 'Chorus · 2');
    expect(order[6].group.name, 'Chorus', reason: 'stage output keeps the original group name');
    expect(slidesInOrder(songB()).map((s) => s.slide.id), ['b1', 'b2', 'b3'], reason: 'no arrangement: every group once');
  });

  test('group letters', () {
    expect(['Verse 1', 'Chorus', 'PreChorus', 'Pre-Chorus', 'Bridge 2', 'Ending', 'Tag', 'Outro', 'Refrain', 'Reff', 'Group'].map(jumpLetter),
        ['V', 'C', 'P', 'P', 'B', 'E', 'T', 'O', 'R', 'C', null]);
    final order = slidesInOrder(songA());
    expect(groupJump(order, 0, 'C'), 2);
    expect(groupJump(order, 2, 'C'), 6, reason: 'the next chorus after the one on air');
    expect(groupJump(order, 7, 'C'), 2, reason: 'wraps to the first');
    final waiting = songParts(order, 0, jumpFrom: 2);
    expect(waiting.singleWhere((p) => p.key == 'C').slide, 6);
    expect(waiting.singleWhere((p) => p.active).slide, 0, reason: 'only telemetry can change the live section');
    expect(groupJump(order, 3, 'V'), 4);
    expect(groupJump(order, null, 'B'), 8);
    expect(groupJump(order, 0, 'E'), isNull);
    final edited = songA();
    edited.groups[1].slides.first.enabled = false;
    final played = slidesInOrder(edited);
    expect(groupJump(played, 0, 'C'), 3, reason: 'skip the disabled first slide of a chorus');
    expect(groupJump(played, 3, 'C'), 7);
    expect(songParts(played, 3).singleWhere((p) => p.key == 'C').first.partName, 'Chorus · 2');
    edited.groups[1].slides.last.enabled = false;
    expect(groupJump(played, 3, 'C'), isNull, reason: 'the complete chorus is disabled');
    expect(songParts(played, 3).where((p) => p.slide == null), hasLength(2));
  });

  test('live edits leave per finished word or after a 1 s pause, never mid-word', () {
    fakeAsync((async) {
      final core = EditCore();
      final edits = LiveEdits(core)..opened('a', Int64(1));
      String sent() => core.edits.last.ops.single.setSlideText.text;

      for (final text in ['T', 'Tu', 'Tuh']) {
        edits.typed('a', 'a1', 0, text);
        async.elapse(const Duration(milliseconds: 250));
      }
      expect(core.edits, isEmpty, reason: '"Tuh" must not reach the screens');
      edits.typed('a', 'a1', 0, 'Tuhan');
      edits.typed('a', 'a1', 0, 'Tuhan ');
      async.flushMicrotasks();
      expect(sent(), 'Tuhan ', reason: 'a space finishes the word');

      edits.typed('a', 'a1', 0, 'Tuhan baik');
      async.elapse(const Duration(milliseconds: 900));
      expect(core.edits.length, 1);
      async.elapse(const Duration(milliseconds: 200));
      expect(sent(), 'Tuhan baik', reason: 'a 1 s pause means typing stopped');
      expect(core.edits.last.baseRevision, Int64(2), reason: 'each edit names the revision it was made on');

      edits.typed('a', 'a1', 0, 'Tuhan baik.');
      async.flushMicrotasks();
      expect(sent(), 'Tuhan baik.');

      core.stale = true; // someone else changed the song: the edit goes again on the current revision
      edits.typed('a', 'a1', 0, 'Tuhan baik!');
      async.flushMicrotasks();
      expect(core.edits.length, 5);
      expect(sent(), 'Tuhan baik!');
      edits.dispose();
    });
  });

  // The spelling net (docs/text/spelling.md): the core corrects text that comes in, the event lists
  // what it changed, and the operator gets a quiet note with Undo.
  test('spelling corrections show as a note whose Undo gives the typed text back', () async {
    final core = EditCore()..revision = Int64(3);
    final show = ShowController(core);
    final fix = Correction(id: Int64(7), slideId: 'a1', element: 0, rule: 'god.hyphen', at: 6, before: 'rencanaMu', after: 'rencana-Mu', auto: true);
    show.onEvent(
      Event(
        presentationChanged: PresentationChanged(id: 'a', revision: Int64(3), summary: PresentationSummary(id: 'a', name: 'Indah RencanaMu'), corrections: [fix]),
      ),
    );
    final n = show.note.value!;
    expect((n.note, n.count, n.arg, n.undo), (Note.corrected, 1, 'Indah RencanaMu', true));
    await show.undo();
    final undo = core.edits.single;
    expect((undo.id, undo.baseRevision), ('a', Int64(3)));
    expect(undo.ops.single.undoCorrections.ids, [Int64(7)]);
    expect(show.note.value, isNull);

    // what the operator accepted himself needs no note
    show.onEvent(
      Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(4), corrections: [fix.deepCopy()..decidedBy = 'operator'])),
    );
    expect(show.note.value, isNull);
  });

  test('corrections reach text still waiting to be sent', () {
    fakeAsync((async) {
      final core = EditCore();
      final edits = LiveEdits(core)..opened('a', Int64(1));
      edits.typed('a', 'a1', 0, 'Indah rencanaMu Tuh');
      edits.corrected(
        PresentationChanged(
          id: 'a',
          corrections: [Correction(slideId: 'a1', element: 0, rule: 'god.hyphen', at: 6, before: 'rencanaMu', after: 'rencana-Mu')],
        ),
      );
      async.elapse(const Duration(seconds: 2));
      expect(core.edits.last.ops.single.setSlideText.text, 'Indah rencana-Mu Tuh');
    });
    expect(applyCorrections('kasihMu dan kasihMu', [Correction(at: 12, before: 'kasihMu', after: 'kasih-Mu')]), 'kasihMu dan kasih-Mu');
  });
}
