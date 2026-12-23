import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/live_lyrics.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/show/keys.dart' show Keys, keyName;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

class _Booth extends CoreClient {
  @override
  int get protocolMinor => 51;

  _Booth() : super(Uri.parse('ws://127.0.0.1/')) {
    link.value = Link.ok;
  }
  final song = songA();
  final edits = <EditPresentation>[];
  final commands = <LiveCommand>[];
  final pane = GlobalKey<LiveLyricsPaneState>();
  late final show = ShowController(this)..onSnapshot(snapshot());
  int rev = 1;
  int closed = 0;
  String epoch = 'first';
  Completer<void>? delay;
  CoreError? reject;

  @override
  String get session => epoch;

  @override
  Future<Response> live(LiveCommand c) async {
    commands.add(c);
    return Response(done: Done());
  }

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetPresentation() && r.getPresentation.id == 'a') {
      return Response(presentation: PresentationDoc(presentation: song.deepCopy(), revision: Int64(rev)));
    }
    if (!r.hasEditPresentation()) return Response(done: Done());
    final edit = r.editPresentation;
    edits.add(edit);
    await delay?.future;
    if (reject case final error?) {
      reject = null;
      throw error;
    }
    if (edit.baseRevision != Int64(rev)) throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, 'refresh');
    final op = edit.ops.single;
    if (op.hasReplace()) {
      song..clear()..mergeFromMessage(op.replace);
    } else {
      final t = op.setSlideText;
      final page = song.groups.expand((g) => g.slides).singleWhere((s) => s.id == t.slideId);
      page.elements[t.element].text.text = t.text;
    }
    changed();
    return Response(done: Done(id: 'a', revision: Int64(rev)));
  }

  void changed() {
    rev++;
    show.onEvent(Event(presentationChanged: PresentationChanged(id: 'a', revision: Int64(rev),
      summary: PresentationSummary(id: 'a', library: 'Song', name: song.name, revision: Int64(rev)))));
  }

  Future<void> open(WidgetTester tester, {String id = 'a1', int? live, bool insert = false, double width = 318,
      String language = 'en', bool reduced = false, List<String> order = const []}) async {
    window(tester, const Size(1024, 690));
    show.air.value = Air(presentationId: 'a', slide: live, groupOrder: order);
    await tester.pumpWidget(WidgetsApp(
      color: MpColor.bgBase, debugShowCheckedModeBanner: false, locale: Locale(language),
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      supportedLocales: S.supportedLocales,
      builder: (context, _) {
        final theme = MpTheme(textScale: 1, reducedMotion: reduced, highContrast: false, child: const SizedBox());
        return MpTheme(textScale: 1, reducedMotion: reduced, highContrast: false,
          child: DefaultTextStyle(style: theme.body, child: Overlay(initialEntries: [
            OverlayEntry(builder: (context) => ColoredBox(color: theme.c.bgBase, child: Align(
              alignment: Alignment.topRight,
              child: SizedBox(width: width, height: 510, child: LiveLyricsPane(
                key: pane, show: show, songId: 'a', slideId: id, insertAfter: insert, onClose: () => closed++,
              )),
            ))),
          ])),
        );
      },
    ));
    await tester.pumpAndSettle();
    commands.clear();
  }
}

Future<void> _type(WidgetTester tester, String words) async {
  await tester.enterText(find.byType(EditableText), words);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String text) async {
  final button = find.descendant(of: find.byType(MpButton), matching: find.text(text));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Next does not retarget an edit. Repeated lyrics need approval on every live occurrence', (tester) async {
    final booth = _Booth();
    await booth.open(tester, id: 'a3', live: 0, order: ['a-c', 'a-c', 'a-v1']);
    await _type(tester, 'Chorus in both places');
    await tester.pump(const Duration(seconds: 2));
    expect(booth.edits, isEmpty);
    expect(find.textContaining('every repeat'), findsOneWidget);
    booth.show.air.value = const Air(presentationId: 'a', slide: 2, groupOrder: ['a-c', 'a-c', 'a-v1']);
    await tester.pumpAndSettle();
    await _tap(tester, 'Apply to Live');
    final edit = booth.edits.single;
    expect(edit.protectLiveLyrics, isFalse);
    expect(edit.baseRevision, Int64(1));
    expect(edit.ops.single.setSlideText.slideId, 'a3');
    expect(edit.ops.single.setSlideText.text, 'Chorus in both places');
    expect(find.text('Saved'), findsOneWidget, reason: 'the booth has not shown it yet');
    booth.show.air.value = Air(presentationId: 'a', slide: 2, groupOrder: const ['a-c', 'a-c', 'a-v1'], onAirRevision: Int64(2));
    await tester.pumpAndSettle();
    expect(find.text('On air now'), findsOneWidget);
    await _type(tester, 'Hold after Next');
    booth.show.air.value = const Air(presentationId: 'a', slide: 3, groupOrder: ['a-c', 'a-c', 'a-v1']);
    await tester.pump(const Duration(seconds: 2));
    expect(booth.edits, hasLength(1));
    await _tap(tester, 'Save changes');
    expect(booth.edits.last.ops.single.setSlideText.slideId, 'a3');
    expect(booth.edits.last.protectLiveLyrics, isTrue);
    expect(booth.edits.last.baseRevision, Int64(2));
    expect(booth.commands, isEmpty);
  });

  testWidgets('Off-air saves debounce, serialize, preserve newer typing and never cue Live', (tester) async {
    final booth = _Booth()..delay = Completer<void>();
    await booth.open(tester, live: 1);
    await _type(tester, 'First');
    await tester.pump(const Duration(milliseconds: 600));
    await _type(tester, 'First draft');
    await tester.pump(const Duration(milliseconds: 849));
    expect(booth.edits, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    expect(booth.edits.single.ops.single.setSlideText.text, 'First draft');
    await _type(tester, 'Last draft');
    await tester.pump(const Duration(seconds: 2));
    expect(booth.edits, hasLength(1));
    booth.delay!.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    expect(booth.edits.last.ops.single.setSlideText.text, 'Last draft');
    expect(booth.edits.map((e) => e.baseRevision.toInt()), [1, 2]);
    expect(booth.edits.every((e) => e.protectLiveLyrics), isTrue);
    expect(booth.commands, isEmpty);
  });

  testWidgets('Insertion needs an explicit click, keeps the anchor and uses a new ID for subsequent edits', (tester) async {
    final booth = _Booth();
    final source = booth.song.groups.first.slides.first;
    source..notes = 'Never copy this'..completion = Completion(seconds: 5);
    source.elements.first.text..bold = true..font = 'Segoe UI';
    source.actions.add(Action(message: 'Do not replay'));
    final before = booth.song.deepCopy();
    await booth.open(tester, insert: true, live: 0, width: 390, language: 'id', reduced: true);
    await _type(tester, 'Lirik baru');
    await tester.pump(const Duration(seconds: 2));
    expect(booth.edits, isEmpty);
    booth.show.air.value = const Air(presentationId: 'a', slide: 1);
    await tester.pumpAndSettle();
    await _tap(tester, 'Sisipkan slide');
    final edit = booth.edits.single;
    expect(edit.protectLiveLyrics, isTrue);
    final changed = edit.ops.single.replace.deepCopy();
    final added = changed.groups.first.slides.removeAt(1);
    expect(changed, before);
    expect(added.id, isNotEmpty);
    expect(before.groups.expand((g) => g.slides).map((s) => s.id), isNot(contains(added.id)));
    expect(added.notes, isEmpty);
    expect(added.hasCompletion(), isFalse);
    expect(added.actions.single.audienceLook, 'Lirik');
    expect(added.elements.single.text.bold, isTrue);
    expect(added.elements.single.text.text, 'Lirik baru');
    booth.show.air.value = const Air(presentationId: 'a', slide: 2);
    await tester.pump();
    await _type(tester, 'Teks selanjutnya');
    await tester.pump(const Duration(seconds: 1));
    expect(booth.edits.last.ops.single.setSlideText.slideId, added.id);
    expect(booth.edits.last.baseRevision, Int64(2));
    expect(booth.commands, isEmpty);
  });

  testWidgets('Live movement before and after the debounce requires explicit approval', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 1);
    await _type(tester, 'Soon on air');
    booth.show.air.value = const Air(presentationId: 'a', slide: 0);
    await tester.pump(const Duration(seconds: 1));
    expect(booth.edits, isEmpty);
    await _tap(tester, 'Apply to Live');
    booth.show.air.value = const Air(presentationId: 'a', slide: 1);
    await tester.pump();
    booth.reject = CoreError(ErrorCode.ERROR_CODE_REJECTED, 'LIVE_LYRICS_CHANGED');
    await _type(tester, 'Moved just before saving');
    await tester.pump(const Duration(seconds: 1));
    expect(booth.edits.last.protectLiveLyrics, isTrue);
    booth.show.air.value = const Air(presentationId: 'a', slide: 0);
    await tester.pumpAndSettle();
    expect(find.text('Apply to Live'), findsOneWidget);
    expect(booth.edits, hasLength(2));
    await _tap(tester, 'Apply to Live');
    expect(booth.edits.last.protectLiveLyrics, isFalse);
  });

  testWidgets('Apply to Live leads and keeps the key, also in a review that began with the quiet button', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 0);
    await _type(tester, 'Corrected words');
    MpButton button(String label) => tester.widget<MpButton>(find.widgetWithText(MpButton, label));
    void leads() {
      expect(tester.getTopLeft(find.text('Apply to Live')).dy, lessThan(tester.getTopLeft(find.text('Save without showing')).dy));
      expect((button('Apply to Live').kind, button('Save without showing').kind), (ButtonKind.primary, ButtonKind.quiet));
      expect((button('Apply to Live').keys, button('Save without showing').keys), (keyName(Keys.apply), null));
    }
    leads();
    booth.reject = CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'review');
    await _tap(tester, 'Save without showing');
    leads();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(booth.edits, hasLength(2));
    expect((booth.edits.last.protectLiveLyrics, booth.edits.last.confirmMeaningChange), (false, true));
    expect(booth.commands, isEmpty);
  });

  testWidgets('A quick correction can wait for a take, including during review', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 0);
    await _type(tester, 'Reviewed later');
    await tester.pump(const Duration(seconds: 2));
    expect(booth.edits, isEmpty);
    booth.reject = CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'review');
    await _tap(tester, 'Save without showing');
    await _tap(tester, 'Save without showing');
    expect(booth.edits, hasLength(2));
    expect(booth.edits.every((e) => e.protectLiveLyrics && e.saveLyricsForNextTake), isTrue);
    expect(booth.edits.last.confirmMeaningChange, isTrue);
    expect(booth.commands, isEmpty);
  });

  testWidgets('Reopening the saved version distinguishes it from both the live words and a new draft', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 0);
    booth.show.air.value = const Air(presentationId: 'a', slide: 0, revisedSlide: 0);
    await tester.pumpAndSettle();
    expect(find.text('New version'), findsOneWidget);
    expect(find.text('Shows from the next slide.'), findsOneWidget);
    await _type(tester, 'Later correction');
    expect(find.text('This draft is not on air'), findsOneWidget);
    expect(find.textContaining('Saved.'), findsNothing);
    expect(booth.edits, isEmpty);
    expect(booth.commands, isEmpty);
  });

  testWidgets('A rejected write in Live keeps the words and the decision to defer', (tester) async {
    final booth = _Booth()..reject = CoreError(ErrorCode.ERROR_CODE_SAVE_FAILED, 'disk');
    await booth.open(tester, live: 0, width: 300);
    await _type(tester, 'Revised words');
    await _tap(tester, 'Save without showing');
    await tester.pump(const Duration(seconds: 3));
    expect(find.textContaining('Check the drive'), findsOneWidget);
    expect(booth.edits, hasLength(1));
    await _tap(tester, 'Save without showing');
    expect(booth.edits.last.ops.single.setSlideText.text, 'Revised words');
    expect(booth.edits.every((e) => e.saveLyricsForNextTake && e.protectLiveLyrics), isTrue);
    expect(booth.commands, isEmpty);
  });

  testWidgets('Ctrl+Enter applies this live draft without advancing', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 0, width: 300);
    await _type(tester, 'Revised words');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(booth.edits.single.protectLiveLyrics, isFalse);
    expect(booth.edits.single.ops.single.setSlideText.text, 'Revised words');
    expect(booth.commands, isEmpty);
  });

  testWidgets('Escape protects unsaved text. Conflict reload requires consent', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 0);
    await _type(tester, 'My words');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await _tap(tester, 'Keep editing');
    expect(booth.closed, 0);
    booth.song.groups.first.slides.first.elements.first.text.text = 'Remote words';
    booth.changed();
    await tester.pumpAndSettle();
    await _tap(tester, 'Use booth version…');
    await _tap(tester, 'Discard changes');
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'Remote words');
    expect(booth.edits, isEmpty);
    booth.pane.currentState!.requestClose();
    expect(booth.closed, 1);
  });

  testWidgets('A new booth session at the same revision cannot take an old draft', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 1);
    await _type(tester, 'My draft');
    booth.epoch = 'next';
    booth.show.onSnapshot(snapshot());
    await tester.pump(const Duration(seconds: 1));
    expect(booth.edits, isEmpty);
    expect(find.text('Use booth version…'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, 'My draft');
  });

  testWidgets('Blank, composing and offline drafts are never published by the timer', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 2);
    await _type(tester, '');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Enter lyrics to save this slide'), findsOneWidget);
    final input = tester.widget<EditableText>(find.byType(EditableText)).controller;
    input.value = const TextEditingValue(text: 'jia', composing: TextRange(start: 0, end: 3));
    await tester.pump(const Duration(seconds: 1));
    booth.link.value = Link.lost;
    await _type(tester, '家');
    await tester.pump(const Duration(seconds: 1));
    booth.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(booth.edits, isEmpty);
    await _tap(tester, 'Save changes');
    expect(booth.edits.single.ops.single.setSlideText.text, '家');
    expect(booth.edits.single.protectLiveLyrics, isTrue);
  });

  testWidgets('A verified song requires a second choice before a meaning change', (tester) async {
    final booth = _Booth();
    await booth.open(tester, live: 1);
    booth.reject = CoreError(ErrorCode.ERROR_CODE_CONFIRM_MEANING_CHANGE, 'Review', meaningChanges: [
      MeaningChange(before: 'Your', after: 'My'),
    ]);
    await _type(tester, 'My song');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('“Your” to “My”'), findsOneWidget);
    expect(booth.edits.single.confirmMeaningChange, isFalse);
    await _tap(tester, 'Keep my change');
    expect(booth.edits.last.confirmMeaningChange, isTrue);
    expect(booth.edits.last.protectLiveLyrics, isTrue);
    expect(booth.edits.last.baseRevision, Int64(1));
  });

  testWidgets('Read-only never writes. Closing during a save waits for the actual receipt', (tester) async {
    final booth = _Booth()..readOnly = true;
    await booth.open(tester, live: 1);
    expect(tester.widget<EditableText>(find.byType(EditableText)).readOnly, isTrue);
    booth.readOnly = false;
    booth.show.onSnapshot(snapshot());
    await tester.pumpAndSettle();
    await _type(tester, 'Save then close');
    booth.delay = Completer<void>();
    booth.pane.currentState!.requestClose();
    await tester.pump();
    expect(booth.closed, 0);
    expect(booth.edits.single.protectLiveLyrics, isTrue);
    booth.delay!.complete();
    await tester.pumpAndSettle();
    expect(booth.closed, 1);
  });
}
