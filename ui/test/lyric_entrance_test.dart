import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/backgrounds/browser.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart'
    show
        SongCue,
        SongDirection,
        TextMotion,
        OutputPicture,
        AfterMotion,
        DisplayPreset,
        Done,
        Entrance,
        GeneratedMessageGenericExtensions,
        LookInfo,
        MotionAmount,
        Request,
        Response,
        RevealDirection;
import 'package:mypresenter_ui/design/theme.dart' show MpTheme;
import 'package:mypresenter_ui/l10n/strings.dart' show S;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpTooltip;
import 'package:mypresenter_ui/edit/edit_screen.dart' show EditScreen, LyricsEditor;
import 'package:mypresenter_ui/edit/storyboard.dart' show Storyboard;
import 'package:mypresenter_ui/editors/entrance.dart';
import 'package:mypresenter_ui/editors/look_editor.dart' show LookEditor;
import 'package:mypresenter_ui/editors/output_preview.dart' show CardLayoutLink, OutputPreview;
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu, CommitField, VisualChoice;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu;

import 'editors_fixture.dart' show editorLooks;
import 'live_safety_test.dart' show live, key, done;
import 'settings_test.dart' show SetupCore;
import 'support.dart';

void main() {
  setUpAll(loadFonts);

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> openLyrics(WidgetTester t) async {
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    await tap(t, find.text('Edit lyrics'));
  }

  testWidgets('Section headings and the moving selection end follow the right lyric after a resize', (t) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 48);
    final previous = core.answer;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : previous?.call(r);
    await openLyrics(t);
    final editor = t.widget<EditScreen>(find.byType(EditScreen));
    final field = editor.edit.field;
    final text = field.text;
    int page() => t.widget<OutputPreview>(find.byType(OutputPreview)).start;
    field.selection = TextSelection.collapsed(offset: text.indexOf('[Chorus]') + 3);
    await t.pumpAndSettle();
    expect(page(), 2);
    field.selection = TextSelection(
      baseOffset: text.indexOf('bridge'),
      extentOffset: text.indexOf('tiga bait pertama'),
    );
    await t.pumpAndSettle();
    expect(page(), 1);

    t.view.physicalSize = const Size(1024, 560);
    await t.pumpAndSettle();
    await t.drag(find.byKey(const ValueKey('edit-slide-3')), const Offset(0, -185));
    await t.pumpAndSettle();
    await tap(t, find.byKey(const ValueKey('edit-slide-7')));
    expect(page(), 7);
    expect(editor.editorFocus.hasFocus, isTrue);
    final range = field.activeSlide!;
    expect(range.textInside(text), 'Baris tiga chorus\nBaris empat chorus');
    final area = find.descendant(of: find.byType(LyricsEditor), matching: find.byType(EditableText));
    final box = t.state<EditableTextState>(area).renderEditable;
    expect(box.getLocalRectForCaret(TextPosition(offset: range.start)).top, greaterThanOrEqualTo(0));
    expect(box.getLocalRectForCaret(TextPosition(offset: range.end)).bottom, lessThanOrEqualTo(box.size.height));
    expect(field.text, text);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    await done(t);
  });

  testWidgets('An animation can be previewed on the repeated chorus, undone, saved to one card and reopened', (
    t,
  ) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 48);
    final previous = core.answer;
    final looks = editorLooks();
    final shared = looks.looks.firstWhere((l) => l.name == 'Lirik');
    shared.id = 'mypresenter-preset-Lirik';
    final presets = <DisplayPreset>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: looks);
      if (r.hasEditDisplayPreset()) {
        presets.add(r.editDisplayPreset.preset);
        return Response(done: Done());
      }
      return previous?.call(r);
    };
    await openLyrics(t);
    await tap(t, find.text('Audience'));
    await tap(t, find.text('Broadcast').last);
    await tap(t, find.byKey(const ValueKey('edit-slide-7')));
    await tap(t, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Edit layout'));
    await tap(t, find.text('Edit preset “Songs”'));
    await tap(t, find.text('Text animation'));
    EntranceField field() => t.widget<EntranceField>(find.byType(EntranceField));
    expect(field().onChanged, isNull);
    await tap(t, find.text('Unlock preset'));
    await tap(t, find.text('Use the slide transition'));
    expect(find.text('Character by character'), findsOneWidget);
    await tap(t, find.text('Word by word').last);
    expect(field().sample, contains('tiga chorus'));
    expect(field().effect, Entrance.ENTRANCE_WORDS);
    expect(find.bySemanticsLabel('Preview animation'), findsOneWidget);
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Preview animation')));
    expect(presets, isEmpty);
    expect(edits, isEmpty);
    await tap(t, find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Undo')).first);
    expect(field().effect, Entrance.ENTRANCE_NONE);
    await tap(t, find.text('Back to lyrics'));
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    await tap(t, find.text('Song default'));
    await tap(t, find.text('Line by line').last);
    expect(field().duration, 1440);
    final duration = find.byWidgetPredicate((w) => w is CommitField && w.name == 'Duration (s)');
    await tap(t, duration);
    await t.enterText(find.descendant(of: duration, matching: find.byType(EditableText)), '2,25');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(field().duration, 2250);
    await tap(t, find.text('Direction and motion'));
    await tap(t, find.text('From start'));
    await tap(t, find.text('From end').last);
    expect(find.text('Intensity'), findsNothing);
    await tap(t, find.text('Still'));
    await tap(t, find.text('Move up').last);
    await tap(t, find.text('Subtle'));
    await tap(t, find.text('Moderate').last);
    expect(edits, isEmpty);
    await tap(t, find.text('Save to card'));
    final item = edits.single.replace.segments[2].items.first.presentation;
    expect(item.displayOverride.look.entrance, Entrance.ENTRANCE_LINES);
    expect(shared.entrance, Entrance.ENTRANCE_NONE);
    expect(presets, isEmpty);
    final preview = t.widget<OutputPreview>(find.byType(OutputPreview));
    expect((preview.screen, preview.start), ('bc', 7));
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    expect(field().effect, Entrance.ENTRANCE_LINES);
    expect(field().duration, 2250);
    expect(field().look.revealDirection, RevealDirection.REVEAL_DIRECTION_END);
    expect(field().look.afterMotion, AfterMotion.AFTER_MOTION_UP);
    expect(field().look.motionAmount, MotionAmount.MOTION_AMOUNT_STANDARD);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Saving the song default, opting a card out and restoring inheritance do not send live commands', (
    t,
  ) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 48);
    final previous = core.answer;
    final looks = editorLooks();
    final index = looks.looks.indexWhere((l) => l.name == 'Lirik');
    looks.looks[index].id = 'mypresenter-preset-Lirik';
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: looks.deepCopy());
      if (r.hasEditDisplayPreset()) {
        looks.looks[index] = r.editDisplayPreset.preset.look.deepCopy();
        return Response(done: Done());
      }
      return previous?.call(r);
    };
    EntranceField field() => t.widget<EntranceField>(find.byType(EntranceField));
    await openLyrics(t);
    await tap(t, find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'Edit layout'));
    await tap(t, find.text('Edit preset “Songs”'));
    await tap(t, find.text('Text animation'));
    await tap(t, find.text('Unlock preset'));
    await tap(t, find.text('Use the slide transition'));
    await tap(t, find.text('Word by word').last);
    await tap(t, find.text('Use as the default for all lyrics'));
    expect(looks.looks[index].lyricDefault, isFalse);
    await tap(t, find.text('Save preset'));
    expect(looks.looks[index].lyricDefault, isTrue);
    expect(looks.looks[index].entrance, Entrance.ENTRANCE_WORDS);
    await tap(t, find.text('Back to lyrics'));
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    expect(field().inherits, isTrue);
    expect(field().effect, Entrance.ENTRANCE_WORDS);
    await tap(t, find.byType(ChoiceMenu<Entrance>));
    await tap(t, find.text('No text animation').last);
    expect(find.bySemanticsLabel('Preview animation'), findsNothing);
    await tap(t, find.text('Save to card'));
    expect(
      edits.single.replace.segments[2].items.first.presentation.displayOverride.look.entrance,
      Entrance.ENTRANCE_OFF,
    );
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('Text animation'));
    expect(field().effect, Entrance.ENTRANCE_OFF);
    await tap(t, find.byType(ChoiceMenu<Entrance>));
    await tap(t, find.text('Song default').last);
    expect(field().effect, Entrance.ENTRANCE_WORDS);
    await tap(t, find.text('Save to card'));
    expect(
      edits.last.replace.segments[2].items.first.presentation.displayOverride.look.entrance,
      Entrance.ENTRANCE_NONE,
    );
    expect(looks.looks[index].entrance, Entrance.ENTRANCE_WORDS);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Reduced motion keeps the lyric sample still until explicit replay', (t) async {
    Widget sample(LookInfo look) => WidgetsApp(
      color: const Color(0xff232323),
      locale: const Locale('id'),
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      builder: (_, _) => MpTheme(
        textScale: 1,
        highContrast: false,
        reducedMotion: true,
        child: Overlay(key: ValueKey(look.entrance), initialEntries: [
          OverlayEntry(builder: (_) => Center(child: SizedBox(
            width: 280,
            child: EntranceField(grouped: true, moods: true, dynamicSong: true, sample: 'Satu dua', look: look, onChanged: (_) {}),
          ))),
        ]),
      ),
    );
    await t.pumpWidget(sample(LookInfo()));
    await t.pumpAndSettle();
    await t.pumpWidget(sample(LookInfo(entrance: Entrance.ENTRANCE_FOCUS_CHARACTERS)));
    await t.pump(const Duration(milliseconds: 250));
    expect(find.bySemanticsLabel('Pratinjau animasi'), findsOneWidget);
    expect(t.binding.transientCallbackCount, 0);
    final field = t.widget<CommitField>(find.byType(CommitField));
    expect(field.value, '1,44');
    expect(field.check!('0,09'), isNotNull);
    expect(field.check!('10,1'), isNotNull);
    expect(field.check!('1.75'), isNull);
    await tap(t, find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == 'Cara lirik muncul'));
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(find.byType(VisualChoice), findsWidgets);
    expect(find.descendant(of: find.byType(VisualChoice), matching: find.byType(MpTooltip)), findsNothing);
    expect(find.descendant(of: find.byType(VisualChoice), matching: find.byType(TweenAnimationBuilder<double>)), findsNothing);
    await key(t, LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Pratinjau animasi'));
    await t.pump();
    expect(t.binding.transientCallbackCount, greaterThan(0));
    await t.pumpAndSettle();
    await t.pumpWidget(sample(LookInfo(entrance: Entrance.ENTRANCE_OFF)));
    expect(find.byType(CommitField), findsNothing);
    expect(find.bySemanticsLabel('Pratinjau animasi'), findsNothing);
    expect(find.bySemanticsLabel('Arah dan gerak'), findsNothing);
  });

  testWidgets('Song background saves inline and slide effects cover all repeats on one output', (t) async {
    await songDynamics(t);
  });

  testWidgets('Vertical scroll is chosen for a card, saved, reopened and never offered for Stage', (t) async {
    await scrollingLyrics(t);
  });

  testWidgets('Transparent audience links to its own alpha setting without changing Live', (t) async {
    final core = SetupCore()..protocolMinor = 81;
    // The imported booth lists Broadcast before Screen.
    final outputs = core.info.screensInUse;
    outputs.add(outputs.removeAt(0));
    final (show, _, edits) = await live(t, rundownTelemetry(slide: 0), fake: core);
    show.lib.value.screens.firstWhere((out) => out.id == 'scr').alpha = true;
    await key(t, LogicalKeyboardKey.f12);
    await tap(t, find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
    expect(find.textContaining('Audience shows lyrics without a background.'), findsOneWidget);
    await tap(t, find.text('Output settings'));
    expect(find.text('Alpha'), findsWidgets);
    expect(find.text('Premultiplied'), findsOneWidget);
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
    expect(core.sent, isEmpty);
    expect(edits, isEmpty);
    show.onTelemetry(rundownTelemetry(id: ''));
    await t.pumpAndSettle();
    await tap(t, find.text('Premultiplied'));
    await tap(t, find.text('None').last);
    expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
    await tap(t, find.text('Apply'));
    final saved = core.info.settings.screens;
    expect(saved.firstWhere((r) => r.id == 'scr').alpha, isFalse);
    expect(saved.firstWhere((r) => r.id == 'bc').alpha, isTrue);
    await done(t);
  });

  testWidgets('Older booths keep the three original entrance choices', (t) async {
    final (_, core, _) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 47);
    final previous = core.answer;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: editorLooks()) : previous?.call(r);
    await openLyrics(t);
    await tap(t, find.byType(CardLayoutLink));
    await tap(t, find.text('All outputs except Stage'));
    final choices = t.widget<ChoiceMenu<Entrance>>(find.byType(ChoiceMenu<Entrance>));
    expect(choices.values.map((e) => e.$1), [Entrance.ENTRANCE_NONE, Entrance.ENTRANCE_FADE, Entrance.ENTRANCE_RISE]);
    expect(core.sent, isEmpty);
    await done(t);
  });
}

Future<List<Request>> lyricMotion(WidgetTester t) async {
  final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 80);
  window(t, const Size(1366, 768));
  final previous = core.answer;
  final looks = editorLooks();
  final shared = looks.looks.firstWhere((l) => l.name == 'Lirik')
    ..id = 'mypresenter-preset-Lirik'
    ..entrance = Entrance.ENTRANCE_FADE
    ..lyricDefault = true;
  final requests = <Request>[];
  core.answer = (r) {
    if (r.hasGetLooks()) return Response(looks: looks);
    if (r.hasRenderOutput() || r.hasEditRundown()) requests.add(r.deepCopy());
    return previous?.call(r);
  };
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> choose(String label) async => tap(find.text(label).last);
  Finder menu(String label) => find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == label);
  Future<void> mood(String label) async {
    await tap(menu('How lyrics appear'));
    await choose('By mood');
    t.testTextInput.enterText(label.split(' · ').last);
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
  }

  EntranceField field() => t.widget<EntranceField>(find.byType(EntranceField));
  await key(t, LogicalKeyboardKey.f12);
  await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
  await choose('Edit lyrics');
  await choose('Audience');
  await choose('Broadcast');
  await tap(find.byKey(const ValueKey('edit-slide-7')));
  await tap(find.byType(CardLayoutLink));
  await choose('Text animation');
  expect(field().inherits, isTrue);
  expect(field().effect, Entrance.ENTRANCE_FADE);
  expect(find.textContaining('Next on Broadcast · Song preset'), findsOneWidget);
  await tap(menu('How lyrics appear'));
  await key(t, LogicalKeyboardKey.arrowDown);
  await t.pump(const Duration(milliseconds: 80));
  expect(t.binding.transientCallbackCount, greaterThan(0));
  expect(field().inherits, isTrue);
  expect(edits, isEmpty);
  await key(t, LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  expect(field().inherits, isTrue);
  const moods = {
    'Worship · Reflective': Entrance.ENTRANCE_FOCUS_CHARACTERS,
    'Worship · Peaceful': Entrance.ENTRANCE_FOCUS_WORDS,
    'Worship · Reverent': Entrance.ENTRANCE_ZOOM_LINES,
    'Gospel · Celebration': Entrance.ENTRANCE_WAVE_CHARACTERS,
    'Gospel · Dynamic': Entrance.ENTRANCE_SLIDE_LINES,
    'Gospel · Joyful': Entrance.ENTRANCE_POP_WORDS,
    'Worship · Radiant': Entrance.ENTRANCE_LIGHT_SWEEP,
    'Worship · Hopeful': Entrance.ENTRANCE_UNVEIL_LINES,
    'Worship · Dawn': Entrance.ENTRANCE_CURTAIN_LINES,
    'Worship · Spacious': Entrance.ENTRANCE_GATHER_LINES,
    'Worship · Rain': Entrance.ENTRANCE_CASCADE_LETTERS,
    'Gospel · Playful': Entrance.ENTRANCE_SWING_WORDS,
    'Gospel · Groove': Entrance.ENTRANCE_BOUNCE_WORDS,
    'Gospel · Confident': Entrance.ENTRANCE_FOLD_WORDS,
    'Gospel · Sparkle': Entrance.ENTRANCE_SCATTER_LETTERS,
    'Gospel · Triumphant': Entrance.ENTRANCE_ELASTIC_LINES,
  };
  for (final entry in moods.entries) {
    await mood(entry.key);
    expect(field().effect, entry.value);
  }
  await tap(menu('Apply animation to'));
  await choose('This song card · Broadcast');
  expect(field().inherits, isTrue);
  expect(field().effect, Entrance.ENTRANCE_ELASTIC_LINES);
  for (final entry in moods.entries) {
    await mood(entry.key);
    expect(field().effect, entry.value);
  }
  await mood('Worship · Gentle');
  await tap(menu('Apply animation to'));
  await choose('Slide 8 · Broadcast');
  expect(field().inherits, isTrue);
  await mood('Worship · Reflective');
  expect(field().duration, 1800);
  await choose('Stage');
  await choose('Text animation');
  expect(field().enabled, isFalse);
  await mood('Gospel · Bold');
  expect(field().stage, isTrue);
  expect(field().effect, Entrance.ENTRANCE_LINES);
  expect(field().drifts, isFalse);
  await choose('Broadcast');
  await choose('Text animation');
  expect(field().effect, Entrance.ENTRANCE_FOCUS_CHARACTERS);
  expect(edits, isEmpty);
  await choose('Save to card');
  final saved = edits.single.replace.segments[2].items.first.presentation.displayOverride.look;
  expect(saved.entrance, Entrance.ENTRANCE_ELASTIC_LINES);
  expect(saved.screens.singleWhere((row) => row.screenId == 'bc').design.motion.entrance, Entrance.ENTRANCE_FADE);
  expect(saved.screens.singleWhere((row) => row.screenId == 'st').design.motion.entrance, Entrance.ENTRANCE_LINES);
  final special = saved.slideMotions.single;
  expect(special.slideId, isNotEmpty);
  expect(special.screenId, 'bc');
  expect(special.motion.entrance, Entrance.ENTRANCE_FOCUS_CHARACTERS);
  expect(shared.entrance, Entrance.ENTRANCE_FADE);
  await tap(find.byType(CardLayoutLink));
  await choose('Text animation');
  expect(field().inherits, isFalse);
  expect(field().effect, special.motion.entrance);
  expect(find.text('Slide 8 · Broadcast'), findsOneWidget);
  await tap(menu('How lyrics appear'));
  await choose('Fixed animation');
  await choose('Follow song card');
  expect(field().inherits, isTrue);
  expect(field().effect, Entrance.ENTRANCE_FADE);
  await choose('Save to card');
  expect(edits.last.replace.segments[2].items.first.presentation.displayOverride.look.slideMotions, isEmpty);
  expect(core.sent, isEmpty);
  await done(t);
  return requests;
}

Future<List<Request>> songDynamics(WidgetTester t) async {
  final (_, core, edits) = await live(
    t,
    rundownTelemetry(slide: 0),
    fake: FakeCore()..protocolMinor = 85,
    locale: const Locale("en"),
  );
  window(t, const Size(1366, 768));
  final previous = core.answer;
  final looks = editorLooks();
  final shared = looks.looks.firstWhere((l) => l.name == 'Lirik')
    ..id = 'mypresenter-preset-Lirik'
    ..entrance = Entrance.ENTRANCE_NONE
    ..lyricDefault = false;
  shared.screens.where((r) => r.screenId == 'scr').first.background = true;
  shared.screens.firstWhere((r) => r.screenId == 'bg')
    ..background = true
    ..foreground = false;
  shared.directions.addAll([
    SongDirection(screenId: 'scr', scene: 'latar:sutra-senja'),
    SongDirection(screenId: 'bg', scene: 'latar:aurora'), // ignored legacy destination
  ]);
  final tries = <Request>[];
  final requests = <Request>[];
  core.answer = (r) {
    if (r.hasRenderOutput() && r.renderOutput.hasPlan() && !r.renderOutput.plan.hasPage()) {
      requests.add(r.deepCopy());
      final plan = r.renderOutput.plan;
      return Response(
        outputPicture: OutputPicture(
          cues: [
            for (final (i, _) in plan.pages.indexed)
              SongCue(
                profile: plan.profile == 0 ? 6 : plan.profile,
                energy: 0.3 + 0.15 * (i % 5),
                motion: TextMotion(entrance: Entrance.ENTRANCE_ZOOM_LINES, durationMs: 880),
                broadcast: TextMotion(entrance: Entrance.ENTRANCE_FADE, durationMs: 400),
                scene: 'latar:garis-fajar',
                phrase: 'chorus',
                accent: 1,
                continuity: 2,
              ),
          ],
        ),
      );
    }
    if (r.hasGetLooks()) return Response(looks: looks);
    if (r.hasRenderBackground()) tries.add(r.deepCopy());
    if (r.hasRenderOutput() || r.hasEditRundown()) requests.add(r.deepCopy());
    return previous?.call(r);
  };
  Future<void> tap(Finder f) async {
    if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> choose(String label) async => tap(find.text(label).last);
  Finder menu(String label) => find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == label);

  await key(t, LogicalKeyboardKey.f12);
  await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
  Finder tile(String name) => find.byWidgetPredicate((w) => w is BackgroundTile && w.name == name);
  final field = find.byType(BackgroundField), library = find.byType(BackgroundBrowser);
  await tap(field);
  expect(library, findsOneWidget);
  expect(find.byType(LookEditor), findsNothing);
  await key(t, LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  expect(library, findsNothing);
  expect(edits, isEmpty);
  await tap(field);
  await t.enterText(find.descendant(of: library, matching: find.byType(EditableText)), 'curtain cross');
  await t.pumpAndSettle();
  await tap(tile('Cross on the curtain'));
  expect(library, findsNothing);
  final chosen = edits.single.replace.segments[2].items.first.presentation.displayOverride, direct = chosen.look;
  expect(chosen.own.backgrounds, ['scr'], reason: 'everything else follows the preset of the song');
  expect(direct.screens.map((r) => r.screenId), ['scr']);
  expect(direct.directions.single.scene, 'latar:jumat-agung-salib-di-tirai');
  expect(direct.directions.single.screenId, 'scr');
  expect(find.byType(LookEditor), findsNothing);
  expect(find.text('Cross on the curtain'), findsOneWidget);
  await tap(field);
  expect(t.widget<BackgroundBrowser>(library).selected, 'latar:jumat-agung-salib-di-tirai');
  // The preview writes the lyric as the card does, not as a sample.
  final tried = tries.last.renderBackground;
  expect((tried.path, tried.words, tried.card.screenId), ('latar:jumat-agung-salib-di-tirai', '', 'scr'));
  expect(tried.card.slide.elements.any((e) => e.hasText() && e.text.text.isNotEmpty), isTrue);
  expect(tried.card.preset.look.screens, isNotEmpty);
  await key(t, LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  expect(edits, hasLength(1));
  final picked = requests.lastWhere((r) => r.hasEditRundown());
  edits.clear();
  requests.clear();
  await choose('Edit lyrics');
  await tap(find.byKey(const ValueKey('edit-slide-7')));
  await tap(find.byType(CardLayoutLink));
  expect(find.text('Automatic · Gospel celebration'), findsOneWidget);
  expect(find.text('Channels, gain and delay'), findsNothing);
  await choose('Lyric animation');
  // The row gives its place to the choice, which says the same words.
  expect(find.text('Automatic · Gospel celebration'), findsOneWidget);
  expect(find.text('Duration 0.88 s'), findsOneWidget);
  expect(find.text('Direction From start'), findsOneWidget);
  expect(menu('Highlight words'), findsOneWidget);
  expect(menu('When lyrics change'), findsOneWidget);
  expect(t.widget<EntranceField>(find.byType(EntranceField)).effect, Entrance.ENTRANCE_ZOOM_LINES);
  expect(edits, isEmpty);
  expect(requests.where((r) => r.renderOutput.hasPlan() && !r.renderOutput.plan.hasPage()), hasLength(1));
  final still = requests.map((r) => r.renderOutput.plan).firstWhere((plan) => plan.page == 7);
  expect(still.occurrence, 2);
  expect(still.defaults.single.scene, 'latar:sutra-senja');
  expect(find.text('BG Only'), findsNothing);
  expect(find.text('Screen background'), findsNothing);
  expect(find.text('Shared background'), findsNothing);
  expect(find.text('Entrance style'), findsNothing);
  expect(menu('How lyrics appear'), findsOneWidget);
  expect(menu('Song mood'), findsNothing);
  expect(find.descendant(of: menu('How lyrics appear'), matching: find.text('Automatic · Gospel celebration')), findsOneWidget);
  await tap(menu('Highlight words'));
  await choose('Lift slightly');
  expect(find.text('To choose the words, select a slide in “Background and animation for”.'), findsOneWidget);
  await choose('Reset word effects and transitions');
  await tap(menu('Background and animation for'));
  expect(find.textContaining('This time only'), findsNothing);
  expect(find.text('Slide 8 · Audience'), findsOneWidget);
  await choose('Slide 8 · Audience');
  await tap(menu('How lyrics appear'));
  final samples = find.byType(VisualChoice);
  expect(find.text('Prayer and surrender'), findsOneWidget);
  expect(find.text('Focus by letter'), findsNothing);
  final playing = find.descendant(of: samples, matching: find.byType(TweenAnimationBuilder<double>));
  final untouched = t.widget<VisualChoice>(samples.at(2));
  final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer();
  await mouse.moveTo(t.getCenter(samples.first));
  await t.pump();
  await t.pump(const Duration(milliseconds: 650));
  expect(find.descendant(of: samples, matching: find.byType(MpTooltip)), findsNothing);
  expect(playing, findsOneWidget);
  await key(t, LogicalKeyboardKey.arrowRight);
  expect(playing, findsOneWidget);
  expect(t.widget<VisualChoice>(samples.at(1)).highlighted, isTrue);
  expect(t.widget<VisualChoice>(samples.at(2)), same(untouched));
  await choose('Fixed animation');
  expect(find.text('Prayer and surrender'), findsNothing);
  expect(find.text('Focus by letter'), findsOneWidget);
  await mouse.moveTo(Offset.zero);
  await key(t, LogicalKeyboardKey.tab);
  await key(t, LogicalKeyboardKey.tab);
  await key(t, LogicalKeyboardKey.arrowRight); // the vertical scroll comes first
  expect(find.textContaining('Focus by letter ·'), findsOneWidget);
  await mouse.moveTo(t.getCenter(find.text('Focus by word')));
  await t.pump();
  expect(find.textContaining('Focus by word ·'), findsOneWidget);
  expect(playing, findsOneWidget);
  await mouse.moveTo(Offset.zero);
  await t.pump();
  expect(find.textContaining('Focus by letter ·'), findsOneWidget);
  await mouse.moveTo(t.getCenter(find.text('Focus by letter')));
  await t.pump();
  await t.pump(const Duration(milliseconds: 650));
  expect(playing, findsOneWidget);
  expect(find.descendant(of: samples, matching: find.byType(MpTooltip)), findsNothing);
  await mouse.removePointer();
  await key(t, LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  expect(edits, isEmpty);
  Future<void> select(String label, String name, {String? tab}) async {
    await tap(menu(label));
    if (tab != null) await choose(tab);
    expect(find.descendant(of: samples, matching: find.byType(MpTooltip)), findsNothing, reason: label);
    if (label == 'When lyrics change' || label == 'Highlight words') {
      await choose(name);
      return;
    }
    t.testTextInput.enterText(name);
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
  }

  await select('How lyrics appear', 'Prayer and surrender');
  await select('Highlight words', 'Lift slightly');
  await choose('Baris');
  await choose('empat');
  await select('When lyrics change', 'Hold previous words');
  await tap(field);
  await t.enterText(find.descendant(of: library, matching: find.byType(EditableText)), 'Aurora');
  await t.pumpAndSettle();
  await tap(tile('Aurora'));
  await select('How lyrics appear', 'Focus by letter', tab: 'Fixed animation');
  await choose('Save to card');
  final song = edits.single.replace.segments[2].items.first.presentation.displayOverride.look;
  final correction = song.directions.singleWhere((d) => d.slideId.isNotEmpty);
  expect(song.directions.singleWhere((d) => d.slideId.isEmpty && d.screenId == 'scr').scene, 'latar:jumat-agung-salib-di-tirai');
  expect(correction.screenId, 'scr');
  expect(correction.occurrence, 0);
  expect(correction.profile, 0, reason: 'the selected animation replaces the mood at this scope');
  expect(correction.scene, 'latar:aurora');
  expect(correction.phrase, 'Baris empat');
  expect(correction.accent, 6);
  expect(correction.continuity, 5);
  expect(correction.hasMotion(), isFalse);
  final motion = song.slideMotions.single;
  expect(motion.slideId, correction.slideId);
  expect(motion.screenId, 'scr');
  expect(motion.motion.entrance, Entrance.ENTRANCE_FOCUS_CHARACTERS);
  expect(shared.directions.map((d) => (d.screenId, d.scene)), [('scr', 'latar:sutra-senja'), ('bg', 'latar:aurora')]);
  await tap(find.byType(CardLayoutLink));
  expect(find.text('Focus by letter'), findsOneWidget);
  await choose('Lyric animation');
  expect(find.text('Slide 8 · Audience'), findsOneWidget);
  expect(t.widget<EntranceField>(find.byType(EntranceField)).effect, motion.motion.entrance);
  await select('How lyrics appear', 'Prayer and surrender', tab: 'By mood');
  expect(t.widget<EntranceField>(find.byType(EntranceField)).effect, Entrance.ENTRANCE_ZOOM_LINES);
  await choose('Save to card');
  final byMood = edits.last.replace.segments[2].items.first.presentation.displayOverride.look;
  expect(byMood.slideMotions, isEmpty);
  final direction = byMood.directions.singleWhere((d) => d.slideId.isNotEmpty);
  expect(direction.profile, 2);
  expect(direction.scene, 'latar:aurora');
  expect(direction.phrase, 'Baris empat');
  await tap(find.byType(CardLayoutLink));
  await choose('Lyric animation');
  expect(find.text('Prayer and surrender'), findsOneWidget);
  await choose('Broadcast');
  await choose('Text animation');
  expect(t.widget<EntranceField>(find.byType(EntranceField)).effect, Entrance.ENTRANCE_FADE);
  expect(field, findsNothing);
  expect(core.sent, isEmpty);
  await done(t);
  return [picked, ...requests, ...tries];
}

/// Vertical scroll on the song card: one choice, one duration, and a still with the slide before.
Future<List<Request>> scrollingLyrics(WidgetTester t) async {
  final (_, core, edits) = await live(t, rundownTelemetry(slide: 0),
    fake: FakeCore()..protocolMinor = 83, locale: const Locale('en'));
  window(t, const Size(1920, 1032));
  final previous = core.answer;
  final looks = editorLooks();
  looks.looks.firstWhere((l) => l.name == 'Lirik').id = 'mypresenter-preset-Lirik';
  final requests = <Request>[];
  core.answer = (r) {
    if (r.hasGetLooks()) return Response(looks: looks);
    if (r.hasRenderOutput() || r.hasEditRundown()) requests.add(r.deepCopy());
    return previous?.call(r);
  };
  Future<void> tap(Finder f) async {
    if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> choose(String label) async => tap(find.text(label).last);
  Finder menu(String label) => find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == label);
  EntranceField field() => t.widget<EntranceField>(find.byType(EntranceField));
  Future<void> open() async {
    await tap(menu('How lyrics appear'));
    if (find.text('Fixed animation').evaluate().isNotEmpty) await choose('Fixed animation');
  }
  Future<void> pick(String name) async {
    await open();
    t.testTextInput.enterText(name);
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
  }

  await key(t, LogicalKeyboardKey.f12);
  await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Pembuka')).first);
  await choose('Edit lyrics');
  await tap(find.byKey(const ValueKey('edit-slide-7')));
  await tap(find.byType(CardLayoutLink));
  await choose('Lyric animation');
  expect(menu('Highlight words'), findsOneWidget);
  await open();
  t.testTextInput.enterText('Vertical scroll');
  await t.pumpAndSettle();
  expect(find.text('Vertical scroll · Each slide moves up. You also see the lyrics before and after.'), findsOneWidget);
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
  expect(field().effect, Entrance.ENTRANCE_CAROUSEL);
  expect(field().duration, 900);
  expect(field().around, ('Baris dua chorus', 'Baris satu bridge'));
  // What the column cannot do is not offered. The duration and the opacity are the only settings.
  expect(menu('Highlight words'), findsNothing);
  expect(menu('When lyrics change'), findsNothing);
  expect(find.text('Direction and motion'), findsNothing);
  final duration = find.byWidgetPredicate((w) => w is CommitField && w.name == 'Duration (s)');
  await tap(duration);
  await t.enterText(find.descendant(of: duration, matching: find.byType(EditableText)), '1.2');
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
  expect(field().duration, 1200);
  final opacity = find.byWidgetPredicate((w) => w is CommitField && w.name == 'Opacity of lyrics above and below (%)');
  expect(t.widget<CommitField>(opacity).value, '35');
  await tap(opacity);
  await t.enterText(find.descendant(of: opacity, matching: find.byType(EditableText)), '20');
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
  final still = requests.lastWhere((r) => r.renderOutput.hasPlan() && r.renderOutput.plan.hasPage()).renderOutput;
  expect(still.plan.page, 7);
  expect(still.previous.elements.map((e) => e.text.text).join('\n').replaceAll('\u2060', ''), contains(still.plan.pages[6].text));

  await choose('Broadcast');
  await choose('Text animation');
  await open();
  t.testTextInput.enterText('Vertical scroll');
  await t.pumpAndSettle();
  expect(find.text('Vertical scroll · Each slide moves up. Broadcast shows one lyric at a time.'), findsOneWidget);
  expect(opacity, findsNothing);
  await key(t, LogicalKeyboardKey.escape);
  await choose('Stage');
  await choose('Text animation');
  await open();
  expect(find.text('Focus by letter'), findsWidgets);
  expect(find.text('Vertical scroll'), findsNothing);
  await key(t, LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  await choose('Save to card');
  final saved = edits.single.replace.segments[2].items.first.presentation.displayOverride.look;
  final motion = saved.screens.singleWhere((r) => r.design.hasMotion()).design.motion;
  expect((motion.entrance, motion.durationMs, motion.aroundOpacity), (Entrance.ENTRANCE_CAROUSEL, 1200, 20));

  await tap(find.byType(CardLayoutLink));
  await choose('Audience');
  await choose('Lyric animation');
  expect((field().effect, field().duration), (Entrance.ENTRANCE_CAROUSEL, 1200));
  expect(t.widget<CommitField>(opacity).value, '20');
  await tap(find.byWidgetPredicate((w) => w is MpButton && (w.tooltip ?? '').startsWith('Reset opacity.')));
  expect(t.widget<CommitField>(opacity).value, '35');
  await pick('Focus by word');
  expect((field().effect, field().duration), (Entrance.ENTRANCE_FOCUS_WORDS, 1280));
  expect(menu('Highlight words'), findsOneWidget);
  expect(core.sent, isEmpty);
  await done(t);
  return requests;
}
