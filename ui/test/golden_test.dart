// Golden images of the main components in their states and of the Show workspace per layout class.
// Rendered on Linux with Selawik standing in for Segoe UI Variable; regenerate with
// flutter test --update-goldens test/golden_test.dart and review the diff.
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/design/icons.dart';
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/paste.dart' show LyricScopeMenu;
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/show/air_pane.dart';
import 'package:mypresenter_ui/show/chrome.dart';
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/state/slides.dart';

import 'support.dart';

/// Components on the panel colour, in a dark-theme MpTheme, English strings.
Widget board(Widget child, {bool highContrast = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: Localizations(
    locale: const Locale('en'),
    delegates: const [S.delegate, DefaultWidgetsLocalizations.delegate],
    child: MpTheme(
      textScale: 1,
      reducedMotion: true,
      highContrast: highContrast,
      child: Builder(
        builder: (context) => DefaultTextStyle(
          style: MpTheme.of(context).body,
          child: ColoredBox(
            color: MpTheme.of(context).c.bgPanel,
            child: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    ),
  ),
);

void main() {
  final linux = Platform.isLinux; // goldens are Linux renders; other platforms rasterise text differently
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 7, 30, 15));

  testWidgets('slide tile states', (tester) async {
    window(tester, const Size(1240, 420));
    final order = slidesInOrder(songA());
    final badges = badgesFor(order, stageOnly: 'Stage only');
    Widget tile(int i, Tally t) => SizedBox(
      width: 272,
      child: SlideTile(slide: order[i], count: order.length, tally: t, badges: badges[i], onPressed: () {}),
    );
    await tester.pumpWidget(
      board(
        Wrap(
          spacing: 24,
          runSpacing: 24,
          children: [
            tile(0, Tally.none),
            tile(2, Tally.live),
            tile(3, Tally.next),
            tile(4, Tally.sent),
            tile(6, Tally.cleared),
            tile(5, Tally.none), // disabled
            tile(8, Tally.none),
          ],
        ),
      ),
    );
    await expectLater(find.byType(Wrap), matchesGoldenFile('goldens/slide_tiles.png'));
  }, skip: !linux);

  testWidgets('buttons, tags, chips, segmented, switch, tally labels', (tester) async {
    window(tester, const Size(760, 300));
    await tester.pumpWidget(
      board(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              children: [
                MpButton(label: 'Clear all', keys: 'F1', keyCap: true, large: true, strong: true, onPressed: () {}),
                MpButton(label: 'Clear slide', keys: 'F2', keyCap: true, large: true, onPressed: () {}),
                const MpButton(label: 'Clear background', keys: 'F3', keyCap: true, large: true), // disabled: layer empty
                MpButton(label: 'Lirik', keys: 'Alt+1', selected: true, onPressed: () {}),
                MpButton(label: 'Start', icon: MpIcons.play, onPressed: () {}, busy: true),
                MpButton(icon: MpIcons.reset, onPressed: () {}),
              ],
            ),
            const SizedBox(height: 16),
            const Wrap(
              spacing: 8,
              children: [Tag('Live', kind: TagKind.live), Tag('Next', kind: TagKind.next), Tag('vMix PGM'), KeyCap('Ctrl+K')],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                MpChip(label: '5 menit lagi', onPressed: () {}),
                MpChip(label: 'Chorus', outline: MpColor.live, trailing: const KeyCap('C'), onPressed: () {}),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 320,
              child: Segmented<String>(values: const [('a', 'Multiview'), ('b', 'Full'), ('c', 'Lirik')], selected: 'c', onSelect: (_) {}),
            ),
            const SizedBox(height: 16),
            SizedBox(width: 200, child: MpSwitch(value: true, label: 'VIGNETE', onChanged: (_) {})),
            const SizedBox(height: 16),
            Row(
              children: [
                TallyLabel(OutputState(receivers: 1, program: true)),
                const SizedBox(width: 16),
                TallyLabel(OutputState(receivers: 2)),
                const SizedBox(width: 16),
                TallyLabel(OutputState(receivers: 0)),
              ],
            ),
          ],
        ),
      ),
    );
    await expectLater(find.byType(Column).first, matchesGoldenFile('goldens/controls.png'));
  }, skip: !linux);

  for (final (name, size, text) in [
    ('show_wide', const Size(1920, 1032), 1.0),
    ('show_compact_short', const Size(1093, 566), 1.0),
    ('show_wide_150_text', const Size(1920, 1032), 1.5),
  ]) {
    testWidgets('Show workspace: $name', (tester) async {
      window(tester, size, text: text);
      final (show, _) = await loaded(tester);
      show.onTelemetry(
        telemetry(
          slide: 2,
          item: 1,
          message: 'Ulangi chorus',
          audio: r'D:\Audio\Piano 01.mp3',
          timers: [TimerState(name: 'P&W', remaining: 95, running: true), TimerState(name: 'Khotbah', remaining: -83)],
        )..audioState = AudioState(trackElapsed: 42, trackDuration: 214, peakLeft: -9, peakRight: -4, device: 'Radial USB Pro', deviceOk: true),
      );
      await tester.pumpWidget(app(show));
      await tester.pump(const Duration(milliseconds: 200));
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/$name.png'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }, skip: !linux);
  }

  testWidgets('Edit workspace: the song on air, a correction and a suggestion', (tester) async {
    window(tester, const Size(1920, 1032));
    EditableText.debugDeterministicCursor = true;
    addTearDown(() => EditableText.debugDeterministicCursor = false);
    final (show, core) = await loaded(tester);
    core.answer = (r) => r.hasGetSuggestions()
        ? Response(
            suggestions: Suggestions(
              presentationId: 'a',
              items: [Correction(slideId: 'a3', rule: 'god.kau', at: 11, before: 'chorus', after: 'Chorus')],
            ),
          )
        : null;
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 400));
    final field = find.byType(EditableText).last;
    final typed = tester.widget<EditableText>(field).controller;
    typed.text = typed.text.replaceFirst('Baris empat bait pertama', 'Baris empat dikalvari');
    await tester.pump(const Duration(milliseconds: 100));
    // the core corrected the typed word: the field shows it quietly, the status line has Undo
    show.onEvent(
      Event(
        presentationChanged: PresentationChanged(
          id: 'a',
          revision: Int64(2),
          ops: [PresentationOp(setSlideText: SlideText(slideId: 'a2', text: 'Baris tiga bait pertama\nBaris empat di Kalvari'))],
          corrections: [
            Correction(id: Int64(1), slideId: 'a2', rule: 'di.split', at: 36, before: 'dikalvari', after: 'di Kalvari', auto: true),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    typed.selection = TextSelection.collapsed(offset: typed.text.indexOf('chorus') + 2);
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/edit_wide.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, skip: !linux);

  testWidgets('New song, including the proposed order before saving', (tester) async {
    window(tester, const Size(1920, 1032));
    EditableText.debugDeterministicCursor = true;
    addTearDown(() => EditableText.debugDeterministicCursor = false);
    final (show, core) = await loaded(tester);
    final proposed = songA()
      ..id = 'new'
      ..name = 'Lagu Pembuka';
    core.answer = (r) => r.hasProposeSong()
        ? Response(
            songProposal: SongProposal(
              presentation: proposed,
              corrections: [
                Correction(slideId: 'a1', rule: 'line.caps', before: 'baris', after: 'Baris'),
                Correction(slideId: 'a2', rule: 'di.split', before: 'dikalvari', after: 'di Kalvari'),
              ],
            ),
          )
        : null;
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create song'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(EditableText).last,
      'Bait 1:\nbaris satu bait pertama\nBaris dua bait pertama\n\nReff:\nBaris satu chorus\nBaris dua chorus\n\nReff',
    );
    await tester.pump();
    await tester.tap(find.text('Refine lyrics'));
    await tester.pumpAndSettle();
    expect(find.text('Save in Songs'), findsOneWidget);
    expect(find.text('Song order'), findsOneWidget);
    await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/edit_paste.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, skip: !linux);

  testWidgets('Saved lyrics preview slide breaks and keep the live song safe', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    final fitted = songA();
    final parts = fitted.groups.first.slides.first.elements.first.text.text.split('\n');
    fitted.groups.first.slides.first.elements.first.text.text = parts.first;
    fitted.groups.first.slides.insert(1, slide('a1-split', parts.last));
    final split = LyricSplit(slideId: 'a1', offsets: [parts.first.length]);
    var applied = false;
    core.answer = (request) {
      if (!request.hasFitSavedLyrics()) return null;
      final fit = request.fitSavedLyrics;
      expect(fit.presentationId, 'a');
      if (fit.baseRevision == Int64.ZERO) {
        return Response(songProposal: SongProposal(presentation: fitted, baseRevision: Int64(1), splits: [split]));
      }
      expect(fit.baseRevision, Int64(1));
      expect(fit.splits.single, split);
      applied = true;
      return Response(done: Done(revision: Int64(2)));
    };
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Check slide breaks'));
    await tester.pump();
    final apply = find.widgetWithText(MpButton, 'Apply breaks');
    expect(tester.widget<MpButton>(apply).onPressed, isNull);
    expect(find.text('Apply the breaks when this song is off air'), findsOneWidget);
    show.onTelemetry(Telemetry());
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<MpButton>(apply).onPressed, isNotNull);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/edit_saved_lyric_fit.png'));
    await tester.tap(apply);
    await tester.pump();
    expect(applied, isTrue);
    expect(find.text('Slide breaks saved'), findsOneWidget);
    expect(core.sent, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Olah Lirik offers focused review without requesting unselected work', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 14;
    final checks = <CheckLyrics>[];
    var fitChecks = 0;
    var edits = 0;
    core.answer = (r) {
      if (r.hasEditPresentation()) edits++;
      if (r.hasFitSavedLyrics()) fitChecks++;
      if (!r.hasCheckLyrics()) return null;
      checks.add(r.checkLyrics);
      return Response(lyricReview: LyricReview(
        baseRevision: Int64(1),
        status: LyricReferenceStatus.LYRIC_REFERENCE_STATUS_MATCHED,
      ));
    };
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Pilihan olah lirik')));
    await tester.pumpAndSettle();
    expect(find.text('Cocokkan lirik dengan referensi yang tersedia'), findsOneWidget);
    expect(find.descendant(of: find.byType(LyricScopeMenu), matching: find.text('Periksa kata dan ejaan')).hitTestable(), findsOneWidget);
    expect(find.text('Bagi lirik per slide'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/edit_lyric_review_id.png'));
    await tester.tap(find.text('Periksa kata dan ejaan'));
    await tester.pumpAndSettle();
    expect(find.text('Referensi cocok'), findsWidgets);
    expect(checks.single.skipSections, isTrue);
    expect(checks.single.skipWording, isFalse);
    expect(fitChecks, 0);
    expect(edits, 0);
    expect(core.sent, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
