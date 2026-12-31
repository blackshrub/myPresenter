// The look editor, the stage layout editor and the slide canvas (docs/ui/editors.md) against a fake core
// with the prototype's church data (editors_fixture.dart): the keyboard paths and the rules that protect a
// live service (a locked page changes nothing, Apply locks again, Undo puts the screens back, a slide
// on air gets a change only when it is finished). Golden images are Linux renders; regenerate with
//   flutter test --update-goldens test/editors_test.dart
// and look at them.
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/theme.dart' show MpTheme;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpDisclosureRow, MpTextField, Pressable, Segmented;
import 'package:mypresenter_ui/editors/canvas.dart';
import 'package:mypresenter_ui/editors/draw.dart' show DrawText, drawFamily;
import 'package:mypresenter_ui/editors/stage_draw.dart' show StageSamples, stageElementView;
import 'package:mypresenter_ui/editors/fields.dart' show LayerChip;
import 'package:mypresenter_ui/editors/look_editor.dart' show LyricPosition, OutputOverview, oneStyle, previewsCountdown;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/recovery.dart';
import 'package:mypresenter_ui/screens/screens_screen.dart';
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu, CommitField;
import 'package:mypresenter_ui/show/chrome.dart' show clockNow;
import 'package:mypresenter_ui/state/show.dart';

import 'editors_fixture.dart';
import 'support.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey k, {bool ctrl = false, bool shift = false, bool alt = false}) async {
  final mods = [if (ctrl) LogicalKeyboardKey.controlLeft, if (shift) LogicalKeyboardKey.shiftLeft, if (alt) LogicalKeyboardKey.altLeft];
  for (final m in mods) {
    await tester.sendKeyDownEvent(m);
  }
  await tester.sendKeyEvent(k);
  for (final m in mods.reversed) {
    await tester.sendKeyUpEvent(m);
  }
  await tester.pump();
}

/// A controller with the church's looks; [onAir]: Lirik on air with a slide (a service is running).
Future<(ShowController, EditorsCore)> editorsLoaded(WidgetTester tester, {bool onAir = false, bool lilin = false, EditorsCore? core}) async {
  core ??= EditorsCore();
  final snap = snapshot();
  if (lilin) {
    snap.presentations.add(PresentationSummary(id: 'lilin', name: 'Penyalaan Lilin', library: 'Others', revision: Int64(core.revisions['lilin']!), slides: 2));
    snap.playlists.first.items.insert(1, PlaylistItem(presentation: PresentationItem(name: 'Penyalaan Lilin', presentationId: 'lilin')));
  }
  snap.looks
    ..clear()
    ..addAll(['Lirik', 'Ayat', 'Pengumuman', 'Khotbah', 'Tanpa Siaran']);
  snap.stageLayouts
    ..clear()
    ..addAll(['Lirik', 'Ayat', 'Pengumuman', 'Khotbah', 'Multiview']);
  final show = ShowController(core)..onSnapshot(snap);
  if (onAir) {
    final t = telemetry(id: lilin ? 'lilin' : 'a', slide: 0, item: 1, look: lilin ? 'Ayat' : 'Lirik');
    t.stageLayouts.add(StageLayoutState(screenId: 'st', layout: 'Lirik', auto: true));
    show.onTelemetry(t);
  }
  await tester.pump();
  return (show, core);
}

Finder chip(String label) => find.byWidgetPredicate((w) => w is LayerChip && w.semanticLabel == label);
Finder pressable(String label) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label);
Finder field(String name) => find.descendant(of: find.byWidgetPredicate((w) => w is CommitField && w.name == name), matching: find.byType(EditableText));

Future<void> toScreens(WidgetTester tester) async {
  await press(tester, LogicalKeyboardKey.digit4, ctrl: true);
  await settle(tester);
  await settle(tester);
}

Future<void> toLyricPreset(WidgetTester tester, String presetsLabel) async {
  await press(tester, LogicalKeyboardKey.f12);
  await settle(tester);
  await tester.tap(find.text(presetsLabel));
  await settle(tester);
  await tester.tap(find.text('Lirik').first);
  await settle(tester);
  await settle(tester);
}

void main() {
  test('Only a visible segment countdown on Stage shows its starting time', () {
    final screen = ScreenInfo(id: 'st', stage: true);
    final stage = StageLayoutInfo(elements: [StageElementInfo(link: StageLink(clock: Empty()))]);
    final request = RenderOutput(preset: DisplayPreset(stage: stage),
      segment: SegmentMedia(countdown: SegmentCountdown(seconds: 900)));
    expect(previewsCountdown(request, screen, null), isFalse);
    stage.elements.add(StageElementInfo(link: StageLink(countdown: Empty())));
    expect(previewsCountdown(request, screen, null), isTrue);
    stage.ensureLayers().hidden.add(1);
    expect(previewsCountdown(request, screen, null), isFalse);
    request.segment..clearCountdown()..stageTimerSeconds = 2400;
    expect(previewsCountdown(request, screen, null), isTrue);
    expect(previewsCountdown(request, ScreenInfo(id: 'screen'), null), isFalse);
  });

  final linux = Platform.isLinux;
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 16, 10, 15));

  test('Stage samples use the booth time before a card goes live', () {
    final clock = StageElementInfo(rect: [0, 0, 240, 80], link: StageLink(clock: Empty()));
    String? time(int? second) => (stageElementView(clock, 1, StageSamples(boothSecond: second)) as DrawText).text;
    expect(time(0), '00:00');
    expect(time(7 * 3600 + 5 * 60), '07:05');
    expect(time(null), '16:10');
  });
  setUpAll(() => drawFamily = (_) => 'Segoe UI Variable Display');

  testWidgets('Increasing UI text size leaves authored canvas lines at their output size', (tester) async {
    Future<(Size, Size)> measure(double scale) async {
      await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr,
        child: MediaQuery(data: MediaQueryData(textScaler: TextScaler.linear(scale)), child: const Column(children: [
          Text('Operator controls', style: TextStyle(fontSize: 16)),
          SizedBox(width: 320, height: 180, child: CanvasFrame(size: Size(320, 180),
            child: Center(child: Text('Chorus', style: TextStyle(fontSize: 40))))),
        ]))));
      return (tester.getSize(find.text('Operator controls')), tester.getSize(find.text('Chorus')));
    }
    final normal = await measure(1);
    final larger = await measure(1.5);
    expect(larger.$1.height, greaterThan(normal.$1.height));
    expect(larger.$2, normal.$2);
  });

  testWidgets('Look editor: Apply locks again during a service and Undo requires unlocking', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    expect(find.text('Lirik'), findsWidgets, reason: 'the look on air opens first');
    final props = chip('Audience: Graphics');
    expect(props, findsOneWidget);
    await tester.tap(props);
    await settle(tester);
    expect(find.textContaining('pending change'), findsNothing, reason: 'a locked chip changes nothing');
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/editor_look_locked.png'));

    await tester.tap(find.text('Unlock outputs'));
    await settle(tester);
    await tester.tap(props);
    await settle(tester);
    expect(find.text('1 pending change'), findsOneWidget);
    expect(find.text('• Audience: Graphics ✓'), findsOneWidget, reason: 'the waiting change in words');
    expect(core.asked((r) => r.hasEditLook() ? r : null), isEmpty, reason: 'nothing reaches the screens before Apply');

    await press(tester, LogicalKeyboardKey.enter, ctrl: true);
    await settle(tester);
    final applied = core.asked((r) => r.hasEditLook() ? r.editLook.look : null);
    expect(applied, hasLength(1));
    expect(applied.single.screens.firstWhere((x) => x.screenId == 'scr').props, isTrue);
    expect(find.text('Unlock outputs'), findsOneWidget, reason: 'Apply locks the page again during a service');
    expect(find.text('Lirik applied. The screens show it now.'), findsOneWidget);

    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(core.asked((r) => r.hasEditLook() ? r : null), hasLength(1),
        reason: 'Ctrl+Z must not change the live screens while outputs are locked');
    await tester.tap(find.text('Unlock outputs'));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    final back = core.asked((r) => r.hasEditLook() ? r.editLook.look : null);
    expect(back, hasLength(2));
    expect(back.last.screens.firstWhere((x) => x.screenId == 'scr').props, isFalse, reason: 'Undo puts the screens back');
    expect(find.text('1 pending change'), findsOneWidget, reason: 'the change waits again, as in the prototype');
    await done(tester);
  });

  testWidgets('Look editor: the Broadcast lower third style waits for Apply, with the line fit', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Broadcast').first);
    await settle(tester);
    expect(find.text('Style on Broadcast'), findsOneWidget);
    await tester.ensureVisible(field('Size').first);
    await tester.pump();
    await tester.tap(field('Size').first);
    await tester.pump();
    await tester.enterText(field('Size').first, '52');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    await tester.tap(find.text('Soft'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 400)); // the line fit is asked after a pause
    await settle(tester);
    expect(find.text('2 pending changes'), findsOneWidget);
    expect(find.text('• Broadcast: Size 45 → 52'), findsOneWidget);
    expect(core.asked((r) => r.hasFitText() ? r.fitText.box.size : null).last, 52);
    expect(find.textContaining('of 6,336 Lirik slides.'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/editor_look_broadcast.png'));
    await tester.tap(find.text('Apply'));
    await settle(tester);
    final look = core.asked((r) => r.hasEditLook() ? r.editLook.look : null).single;
    final bc = look.screens.firstWhere((x) => x.screenId == 'bc');
    expect((bc.template.elements.firstWhere((e) => e.hasText()).text.size, bc.band.kind), (52, BandKind.BAND_KIND_SOFT));
    await done(tester);
  });

  testWidgets('Locked stage labels stay readable without an editable keyboard target', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Khotbah').last);
    await settle(tester);
    await tester.tap(pressable('Label: Clock').last);
    await settle(tester);
    expect(field('Label text'), findsNothing);
    expect(find.text('Clock'), findsWidgets);
    await tester.tap(find.text('Unlock outputs'));
    await settle(tester);
    expect(field('Label text'), findsOneWidget);
    final add = find.widgetWithText(MpButton, 'Add');
    await tester.tap(add);
    await settle(tester);
    expect(find.text('Next slide text'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Next slide text'), findsNothing);
    expect(tester.widget<MpButton>(add).focusNode!.hasFocus, isTrue);
    expect(core.asked((r) => r.hasEditStageLayout() ? r : null), isEmpty);
    await done(tester);
  });

  testWidgets('Stage sources exclude retired outputs from Add and Shows', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Khotbah').last);
    await settle(tester);
    final s = S.of(tester.element(find.byType(EditCanvas).first));
    final add = find.byWidgetPredicate((w) => w is MpButton && w.tooltip == s.addToStageTip);
    await tester.tap(add);
    await settle(tester);
    expect(find.widgetWithText(MpButton, s.edAOut('BG Only')), findsNothing);
    final broadcast = find.widgetWithText(MpButton, s.edAOut('Broadcast'));
    await tester.tap(broadcast);
    await settle(tester);
    final shows = find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == s.edShows);
    final source = tester.widget<ChoiceMenu<String>>(shows);
    expect(source.selected, 'out:bc');
    expect(source.values.where((v) => v.$1.startsWith('out:')).map((v) => v.$1), ['out:scr', 'out:bc']);
    expect(core.asked((r) => r.hasEditStageLayout() ? r : null), isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('A preview-only Stage source stays saved but the editor offers only active outputs', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    final screens = show.lib.value.screens;
    screens.insert(0, screens.removeAt(1)); // The stream is listed before the room.
    screens.add(ScreenInfo(id: 'spare', name: 'Spare'));
    screens.add(ScreenInfo(id: 'aux', name: 'Aux', stage: true));
    core.info.screensInUse.add(OutputScreen(id: 'spare', name: 'Spare', output: 'none'));
    final layout = core.looks.stageLayouts.firstWhere((l) => l.name == 'Khotbah');
    layout.elements.insert(0, StageElementInfo(
      rect: [420, 100, 200, 120], link: StageLink(outputScreen: 'aux'),
    ));
    layout.elements.insert(0, StageElementInfo(
      rect: [100, 100, 200, 120], link: StageLink(outputScreen: 'spare'),
    ));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Khotbah').last);
    await settle(tester);
    final s = S.of(tester.element(find.byType(EditCanvas).first));
    final otherStage = pressable(s.edAOut('Aux')).last;
    await tester.ensureVisible(otherStage);
    await tester.tap(otherStage);
    await settle(tester);
    expect(find.text(s.edFallback(s.screenAudience)), findsNothing);
    final spare = pressable(s.edAOut('Spare')).last;
    await tester.ensureVisible(spare);
    await tester.tap(spare);
    await settle(tester);
    expect(find.text(s.edFallback(s.screenAudience)), findsOneWidget);
    final shows = find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == s.edShows);
    final source = tester.widget<ChoiceMenu<String>>(shows);
    expect(source.selectedLabel, s.edAOut('Spare'));
    expect(source.values.where((v) => v.$1.startsWith('out:')).map((v) => v.$1), ['out:bc', 'out:scr']);
    expect(layout.elements.first.link.outputScreen, 'spare');
    expect(core.asked((r) => r.hasEditStageLayout() ? r : null), isEmpty);
    await tester.tap(shows);
    await settle(tester);
    final input = find.byWidgetPredicate((w) => w is EditableText && w.focusNode.hasFocus);
    await tester.enterText(input, s.screenBroadcast);
    await settle(tester);
    await tester.tap(find.text(s.edAOut(s.screenBroadcast)).last);
    await settle(tester);
    expect(find.text(s.edFallback(s.screenAudience)), findsNothing);
    await tester.tap(find.text(s.setApply));
    await settle(tester);
    final saved = core.asked((r) => r.hasEditStageLayout() ? r.editStageLayout.layout : null).single;
    expect(saved.elements.first.link.outputScreen, 'bc');
    expect(saved.elements[1].link.outputScreen, 'aux');
    expect(core.looks.stageLayouts.singleWhere((l) => l.id == layout.id).elements.first.link.outputScreen, 'bc');
    await done(tester);
  });

  testWidgets('The Stage mirror in a display preset follows the booth fallback for a deleted output', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 98;
    core.info.stageFallbackScreen = 'bc';
    final layout = core.looks.stageLayouts.firstWhere((l) => l.name == 'Lirik');
    layout.elements
      ..clear()
      ..add(StageElementInfo(rect: [50, 50, 1700, 900], link: StageLink(outputScreen: 'deleted-screen-id')));
    await tester.pumpWidget(app(show));
    await settle(tester);
    final s = S.of(tester.element(find.byType(MpButton).first));
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    await tester.tap(find.text(s.displayPresets));
    await settle(tester);
    await settle(tester);
    await tester.tap(find.text(s.screenStage).first);
    await settle(tester);
    await tester.tap(pressable(s.healthDisplayFailed).hitTestable().first);
    await settle(tester);
    expect(find.text(s.edFallback(s.screenBroadcast)), findsOneWidget);
    expect(find.textContaining('deleted-screen-id'), findsNothing);
    final menu = find.byWidgetPredicate((w) => w is ChoiceMenu<int> && w.label == s.outputDynamic);
    final source = tester.widget<ChoiceMenu<int>>(menu);
    expect(source.selectedLabel, s.healthDisplayFailed);
    expect(source.values.map((v) => v.$2), containsAll([s.edAOut(s.screenBroadcast), s.edAOut(s.screenAudience)]));
    expect(layout.elements.single.link.outputScreen, 'deleted-screen-id');
    expect(core.asked((r) => r.hasEditDisplayPreset() ? r : null), isEmpty);
    core.answer = (r) {
      if (!r.hasEditDisplayPreset()) return null;
      final edit = r.editDisplayPreset;
      expect(edit.expected.stage, layout);
      core.looks = core.looks.deepCopy();
      core.looks.stageLayouts[core.looks.stageLayouts.indexWhere((l) => l.id == layout.id)] = edit.preset.stage;
      return Response(done: Done());
    };
    await tester.tap(menu);
    await settle(tester);
    final input = find.byWidgetPredicate((w) => w is EditableText && w.focusNode.hasFocus);
    await tester.enterText(input, s.screenAudience);
    await settle(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(find.text(s.edFallback(s.screenBroadcast)), findsNothing);
    await tester.tap(find.text(s.layoutPresetApply));
    await settle(tester);
    expect(core.looks.stageLayouts.singleWhere((l) => l.id == layout.id).elements.single.link.outputScreen, 'scr');
    await tester.tap(find.text(s.layoutBack));
    await settle(tester);
    await tester.tap(find.text(s.displayPresets));
    await settle(tester);
    await tester.tap(find.text(s.screenStage).first);
    await settle(tester);
    expect(pressable(s.edAOut(s.screenAudience)).hitTestable(), findsWidgets);
    await done(tester);
  });

  testWidgets('Stage layout editor: arrows nudge the selected element, Apply sends the layout', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Khotbah').last);
    await settle(tester);
    expect(pressable('Label: Stage Message').hitTestable(), findsOneWidget);
    expect(pressable('Label: Current Slide').hitTestable(), findsOneWidget);
    expect(find.text('Timer: Khotbah'), findsWidgets);
    await tester.tap(pressable('Timer: Khotbah').last);
    await settle(tester);
    final before = core.looks.stageLayouts.firstWhere((l) => l.name == 'Khotbah');
    final i = before.elements.indexWhere((e) => e.link.hasTimer() && e.link.timer == 'Khotbah');
    // the canvas item has the focus once selected from the list
    await press(tester, LogicalKeyboardKey.arrowRight, shift: true);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await settle(tester);
    expect(find.text('1 pending change'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/editor_stage.png'));
    await tester.tap(find.text('Apply'));
    await settle(tester);
    final sent = core.asked((r) => r.hasEditStageLayout() ? r.editStageLayout.layout : null).single;
    // the layout is 1920 x 1080 and the projector 1024 x 768: a projector pixel is 1.875 x 1.40625 here
    expect(sent.elements[i].rect[0], closeTo(before.elements[i].rect[0] + 10 * 1920 / 1024, 0.01));
    expect(sent.elements[i].rect[1], closeTo(before.elements[i].rect[1] + 1080 / 768, 0.01));
    await done(tester);
  });

  testWidgets('Canvas alignment menu keeps focus, commits one axis and respects layer order', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, core) = await editorsLoaded(tester, onAir: true, lilin: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyE, ctrl: true);
    await settle(tester);
    await settle(tester);
    final canvas = tester.getRect(find.byType(EditCanvas));
    expect(canvas.height, greaterThan(190), reason: 'the output thumbnails leave room to edit');
    final previews = find.widgetWithText(MpDisclosureRow, 'Preview of the “Scripture” preset');
    await tester.tap(previews);
    await settle(tester);
    expect(find.text('BG Only'), findsNothing);
    expect(find.text('Broadcast'), findsOneWidget);
    expect(tester.getRect(find.byType(EditCanvas)), canvas);
    await tester.tap(previews);
    await settle(tester);
    expect(find.text('Broadcast'), findsNothing);
    await tester.tapAt(canvas.topLeft + Offset(canvas.width * .5, canvas.height * .33));
    await settle(tester);
    expect(tester.widget<EditCanvas>(find.byType(EditCanvas)).selected, 1);
    expect(tester.getSize(pressable('#ffffff').last).shortestSide, greaterThanOrEqualTo(24));
    expect(pressable('Capitals'), findsOneWidget);
    List<double> position() => core.presentations['lilin']!.groups.first.slides.first.elements[1].text.rect;
    final before = position().toList();
    final trigger = find.widgetWithText(MpButton, 'Align element');
    final forward = S.of(tester.element(trigger)).layerForwardTip;
    final toFront = find.byWidgetPredicate((w) => w is MpButton && w.tooltip == forward);
    expect(tester.widget<MpButton>(toFront).onPressed, isNull);
    await tester.tap(trigger);
    await settle(tester);
    expect(find.text('Align left'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Align left'), findsNothing);
    expect(tester.widget<MpButton>(trigger).focusNode!.hasFocus, isTrue);
    expect(position(), before);
    await press(tester, LogicalKeyboardKey.enter);
    await settle(tester);
    await tester.tap(find.text('Align left'));
    await tester.pump(const Duration(milliseconds: 1100));
    await settle(tester);
    expect(position(), [96.0, ...before.skip(1)]);
    await done(tester);
  });

  testWidgets('Slide canvas: keys, Tab, align, Delete and Undo, apply to matching slides, on air only finished changes go', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester, onAir: true, lilin: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyE, ctrl: true);
    await settle(tester);
    await settle(tester);
    expect(find.byType(EditCanvas), findsOneWidget, reason: 'pictures with text boxes open the slide canvas');
    // the slide's picture (a downscaled copy from the church PC) decoded, as the app has it on screen
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 800)));
    await settle(tester);
    final cv = tester.getRect(find.byType(EditCanvas));
    final k = cv.width / 1920;
    Offset at(double x, double y) => cv.topLeft + Offset(x * k, y * k);
    List<double> rect(int slide, int el) => core.presentations['lilin']!.groups.first.slides[slide].elements[el].text.rect;
    List<PresentationOp> sent() => [for (final r in core.asked((r) => r.hasEditPresentation() ? r : null)) ...r.editPresentation.ops];

    // the picture first, then Tab to the text box: each element is a tab stop
    await tester.tapAt(at(100, 1000));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.tab);
    await settle(tester);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'canvas item 1');

    // a drag on air: nothing goes until the drop (decision E5)
    final g = await tester.startGesture(at(960, 354));
    await g.moveBy(Offset(40 * k, 0));
    await tester.pump(const Duration(milliseconds: 1500));
    expect(sent(), isEmpty, reason: 'never half way through a drag');
    await g.up();
    await settle(tester);
    expect(sent(), hasLength(1));
    final x0 = rect(0, 1)[0];
    expect(x0, closeTo(366.5, 1));
    expect(x0, x0.roundToDouble(), reason: 'a drop lands on whole pixels');

    // arrows: 1 px, Shift 10 px, Ctrl resizes; focus stays on the moved box; nudges go 1 s after the last
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowRight, shift: true);
    await press(tester, LogicalKeyboardKey.arrowRight, ctrl: true);
    await press(tester, LogicalKeyboardKey.arrowDown, ctrl: true, shift: true);
    expect(sent(), hasLength(1), reason: 'nudges wait for a 1 s pause');
    await tester.pump(const Duration(milliseconds: 1100));
    await settle(tester);
    expect(sent(), hasLength(2));
    expect(rect(0, 1), [x0 + 11, 69, 1268, 581]);
    expect(FocusManager.instance.primaryFocus?.debugLabel, 'canvas item 1', reason: 'the moved box keeps the focus');
    expect(find.text('The other slide in Penyalaan Lilin has the same text box.'), findsOneWidget);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/editor_canvas.png'));

    // Alt+H centres across
    await press(tester, LogicalKeyboardKey.keyH, alt: true);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(rect(0, 1)[0], (1920 - 1268) / 2);

    await tester.tap(find.text('Apply to matching slides'));
    await settle(tester);
    expect(rect(1, 1), rect(0, 1), reason: 'the other slide gets the same place and style');

    // Delete, then Ctrl+Z brings the box back, selected
    await tester.tapAt(at(960, 354));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.delete);
    await settle(tester);
    expect(core.presentations['lilin']!.groups.first.slides.first.elements, hasLength(1));
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(core.presentations['lilin']!.groups.first.slides.first.elements, hasLength(2));
    final canvas = tester.widget<EditCanvas>(find.byType(EditCanvas));
    expect(canvas.selected, 1, reason: 'the selection comes back with the box');

    // The colour well opens the free picker: a typed hex code becomes the text colour
    await tester.tap(find.text('#FFFFFF'));
    await settle(tester);
    await tester.enterText(field('Color hex'), '#12ab34');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 1100));
    final colour = core.presentations['lilin']!.groups.first.slides.first.elements[1].text.color;
    expect([for (final v in colour) (v * 255).round()], [0x12, 0xab, 0x34, 255]);
    await done(tester);
  });

  // On the PC the core answered GetLooks after the test had clicked Outputs, and the page jumped back
  // to the look on air (ui-build run 48769202424): a choice the operator made stays.
  testWidgets('Screens keeps Outputs when the looks arrive after the click', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    final gate = Completer<void>();
    core.looksGate = gate.future;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Outputs'));
    await settle(tester);
    gate.complete();
    await settle(tester);
    expect(find.text('29.97'), findsWidgets, reason: 'the frame rate of the outputs page is still shown');
    expect(find.text('Style on Broadcast'), findsNothing);
    await done(tester);
  });

  testWidgets('Screens in a compact short window: the look editor fits', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, _) = await editorsLoaded(tester, onAir: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/editor_look_compact.png'));
    await done(tester);
  });

  testWidgets('A long Stage layout keeps the canvas and inspector visible in a short window', (tester) async {
    window(tester, const Size(1093, 566));
    final (show, _) = await editorsLoaded(tester, onAir: true);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.ensureVisible(pressable('Khotbah').last);
    await tester.tap(pressable('Khotbah').last);
    await settle(tester);
    final s = S.of(tester.element(find.byType(EditCanvas)));
    expect(find.text(s.edStageNotOn), findsOneWidget);
    expect(find.text(s.edOnStageApply), findsNothing);
    expect(find.text(s.scrLayoutLive), findsNothing);
    expect(find.text('Label text').hitTestable(), findsOneWidget);
    expect(tester.getSize(find.byType(EditCanvas)).height, greaterThan(140));
    expect(find.widgetWithText(MpButton, 'Add'), findsNothing);
    await tester.tap(find.text('Unlock outputs'));
    await settle(tester);
    expect(find.text(s.edStageNotOn), findsOneWidget);
    final live = telemetry(slide: 0, item: 1);
    live.stageLayouts.first.layout = 'Khotbah';
    show.onTelemetry(live);
    await settle(tester);
    expect(find.text(s.edStageNotOn), findsNothing);
    expect(find.text(s.edOnStageApply), findsOneWidget);
    expect(find.widgetWithText(MpButton, 'Add').hitTestable(), findsOneWidget);
    expect(field('Label text').hitTestable(), findsOneWidget);
    await tester.tap(find.widgetWithText(MpButton, 'Add'));
    await settle(tester);
    await tester.tap(find.text('Next slide text'));
    await settle(tester);
    final selectedRow = find.byWidgetPredicate((w) => w is Pressable && w.selected == true &&
        w.semanticLabel == 'Next slide text');
    expect(selectedRow.hitTestable(), findsOneWidget);
    await done(tester);
  });

  testWidgets('Edit: a display preset opens one screen and can compare all three', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, _) = await editorsLoaded(tester);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toLyricPreset(tester, 'Display presets');
    expect(find.text('Display preset'), findsOneWidget);
    expect(find.text('Stage'), findsWidgets);
    if (Platform.isLinux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_edit_preset.png'));
    await tester.tap(find.text('Use preset text style'));
    await settle(tester);
    expect(find.byWidgetPredicate((w) => w is Segmented<LyricPosition>), findsOneWidget);
    expect(find.text('2 pending changes'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Unlocking a preset during a service does not unlock the defaults that save immediately', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    core.protocolMinor = 26;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    expect(find.text('Unlock outputs'), findsNothing);
    expect(find.textContaining('This preset is live.'), findsOneWidget);
    await tester.tap(find.text('Unlock preset'));
    await settle(tester);
    await tester.tap(pressable('Preset options'));
    await settle(tester);
    await tester.tap(find.text('Defaults by content type'));
    await settle(tester);
    expect(find.text('Service in progress. Changes save immediately.'), findsOneWidget);
    expect(find.text('Songs'), findsOneWidget);
    await tester.tap(find.text('Unlock defaults'));
    await settle(tester);
    await tester.tap(find.text('Apply presets automatically'));
    await settle(tester);
    expect(core.asked((r) => r.hasSetSettings() ? r.setSettings.settings : null), hasLength(1));
    expect(find.text('Songs'), findsNothing);
    expect(find.widgetWithText(MpButton, 'Stage layout'), findsNothing);
    expect(find.text('Unlock defaults'), findsOneWidget);
    await tester.tap(find.text('Back to preset'));
    await settle(tester);
    expect(find.text('Unlock preset'), findsOneWidget);
    await done(tester);
  });

  testWidgets('Preset names stay distinct in both languages and copying during Live locks the new preset', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    core.protocolMinor = 40;
    core.answer = (r) {
      if (!r.hasDuplicateDisplayPreset()) return null;
      final q = r.duplicateDisplayPreset;
      final copy = core.looks.looks.singleWhere((l) => l.id == q.sourceId).deepCopy()
        ..name = q.name
        ..id = 'copy';
      core.looks = core.looks.deepCopy()..looks.add(copy);
      return Response(done: Done(id: copy.id));
    };
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await settle(tester);
    }
    Finder name(String label) => find.descendant(
      of: find.byWidgetPredicate((w) => w is MpTextField && w.name == label),
      matching: find.byType(EditableText),
    );
    await tap(find.text('Unlock preset'));
    await tap(pressable('Preset options'));
    await tap(find.text('Rename preset'));
    final title = tester.widget<EditableText>(name('Preset name'));
    expect(title.controller.text, 'Songs');
    expect(title.focusNode.hasFocus, isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(core.requests.any((r) => r.hasRenameDisplayPreset()), isFalse);
    await tap(pressable('Preset options'));
    await tap(find.text('Duplicate preset'));
    final input = name('Name for the copy');
    await tester.enterText(input, 'Cancel before saving');
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(input, findsNothing);
    expect(core.requests.any((r) => r.hasDuplicateDisplayPreset()), isFalse);
    await tap(pressable('Preset options'));
    await tap(find.text('Duplicate preset'));
    for (final alias in ['Lirik', 'Songs', 'Lagu', 'Ayat Alkitab']) {
      await tester.enterText(input, alias);
      await tap(find.text('Create a copy'));
      expect(find.text('A preset named “$alias” already exists.'), findsOneWidget);
      expect(core.requests.any((r) => r.hasDuplicateDisplayPreset()), isFalse);
    }
    await tester.enterText(input, 'Evening service');
    await settle(tester);
    expect(find.textContaining('already exists'), findsNothing);
    expect(find.text('Save preset'), findsNothing);
    await tap(find.text('Create a copy'));
    expect(core.requests.singleWhere((r) => r.hasDuplicateDisplayPreset()).duplicateDisplayPreset.name, 'Evening service');
    expect(find.text('Unlock preset'), findsOneWidget);
    expect(find.text('Evening service'), findsWidgets);
    expect(find.textContaining('This preset is not live.'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Preset copies and renames verify a lost reply without replaying a write', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    core.protocolMinor = 48;
    var copies = 0, renames = 0;
    core.answer = (r) {
      if (r.hasDuplicateDisplayPreset()) {
        copies++;
        final q = r.duplicateDisplayPreset;
        final original = core.looks.looks.singleWhere((l) => l.id == q.sourceId);
        final stage = core.looks.stageLayouts.singleWhere((s) => s.name == original.name).deepCopy()
          ..id = 'stage-$copies'
          ..name = q.name;
        if (copies == 1) stage.elements.clear(); // Same name, different content from another operator.
        core.looks = core.looks.deepCopy()
          ..looks.add(original.deepCopy()
            ..id = 'copy-$copies'
            ..name = q.name)
          ..stageLayouts.add(stage);
      } else if (r.hasRenameDisplayPreset()) {
        renames++;
        final q = r.renameDisplayPreset;
        core.looks = core.looks.deepCopy();
        core.looks.looks.singleWhere((l) => l.name == q.from).name = q.to;
        core.looks.stageLayouts.singleWhere((s) => s.name == q.from).name = q.to;
      } else {
        return null;
      }
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'lost reply');
    };
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await settle(tester);
    }
    Future<void> submit(String label, String name) async {
      final field = find.descendant(
        of: find.byWidgetPredicate((w) => w is MpTextField && w.name == label), matching: find.byType(EditableText),
      );
      await tester.enterText(field, name);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }
    await tap(find.text('Unlock preset'));
    await tap(pressable('Preset options'));
    await tap(find.text('Duplicate preset'));
    await submit('Name for the copy', 'Other service');
    expect(find.textContaining('Save unconfirmed.'), findsWidgets);
    expect(find.text('Create a copy'), findsOneWidget);
    expect(find.textContaining('lost reply'), findsNothing);
    await submit('Name for the copy', 'Early service');
    expect(find.text('Unlock preset'), findsOneWidget);
    expect(find.text('Early service'), findsWidgets);
    expect(copies, 2);
    await tap(find.text('Unlock preset'));
    await tap(pressable('Preset options'));
    await tap(find.text('Rename preset'));
    await submit('Preset name', 'Morning service');
    expect(find.text('Unlock preset'), findsOneWidget);
    expect(find.text('Morning service'), findsWidgets);
    expect(find.textContaining('Save unconfirmed.'), findsNothing);
    expect(renames, 1);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Moving a layer offers even gaps, Alt bypasses them, and placement respects screen margins', (tester) async {
    Rect? dropped;
    final canvas = GlobalKey<EditCanvasState>();
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: MediaQuery(
      data: const MediaQueryData(size: Size(800,600)),
      child: Localizations(locale: const Locale('en'), delegates: const [S.delegate, DefaultWidgetsLocalizations.delegate],
        child: MpTheme(textScale: 1, reducedMotion: true, highContrast: false,
          child: Center(child: SizedBox(width: 720, height: 400, child: EditCanvas(key: canvas,
            label: 'Screen', size: const Size(720,400), selected: 1, safe: true,
            margins: const EdgeInsets.fromLTRB(.1,.1,.2,.25),
            items: [
              for (final x in [50.0, 172.0, 450.0])
                CanvasItem(label: 'Layer $x', rect: Rect.fromLTWH(x, 100, 80, 36), child: const SizedBox.expand()),
              const CanvasItem(label: 'Hidden', hidden: true, rect: Rect.fromLTWH(190,100,40,30), child: SizedBox.expand()),
            ], onRect: (i, rect, change) => dropped = rect,
          ))))))));
    final from = tester.getTopLeft(find.byKey(canvas)) + const Offset(210, 117);
    await tester.dragFrom(from, const Offset(74, 0));
    await tester.pump();
    expect(dropped, const Rect.fromLTWH(250,100,80,36));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.dragFrom(from, const Offset(74, 0));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    expect(dropped, const Rect.fromLTWH(246,100,80,36));
    canvas.currentState!.place(Alignment.bottomRight);
    expect(dropped, const Rect.fromLTWH(496,264,80,36));
    canvas.currentState!.align('l');
    expect(dropped!.left, 72);
  });

  testWidgets('A turned shape is picked, moved and resized where it is drawn', (tester) async {
    Rect? dropped;
    var deselected = 0;
    final canvas = GlobalKey<EditCanvasState>();
    const box = Rect.fromLTWH(260, 180, 200, 40);
    Future<void> show(double degrees) => tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: MediaQuery(
      data: const MediaQueryData(size: Size(800,600)),
      child: Localizations(locale: const Locale('en'), delegates: const [S.delegate, DefaultWidgetsLocalizations.delegate],
        child: MpTheme(textScale: 1, reducedMotion: true, highContrast: false,
          child: Center(child: SizedBox(width: 720, height: 400, child: EditCanvas(key: canvas,
            label: 'Screen', size: const Size(720,400), selected: 0, safe: true,
            margins: const EdgeInsets.fromLTRB(.1,.1,.2,.25),
            items: [CanvasItem(label: 'Arrow', rect: box, turn: degrees * math.pi / 180, child: const SizedBox.expand())],
            onDeselect: () => deselected++, onRect: (i, rect, change) => dropped = rect,
          ))))))));
    // a quarter turn stands the bar upright: 340 to 380 across, 100 to 300 down
    await show(90);
    final at = tester.getTopLeft(find.byKey(canvas));
    await tester.tapAt(at + const Offset(280, 200));
    expect(deselected, 1, reason: 'the bar is no longer drawn there');
    await tester.dragFrom(at + const Offset(360, 130), const Offset(-266, 0));
    await tester.pump();
    expect(dropped, const Rect.fromLTWH(-8, 180, 200, 40), reason: 'its drawn left side snaps to the margin at 72');
    canvas.currentState!.align('l');
    expect(dropped, const Rect.fromLTWH(-8, 180, 200, 40));
    await tester.dragFrom(at + const Offset(360, 300), const Offset(0, 40));
    await tester.pump();
    expect(dropped, const Rect.fromLTWH(240, 200, 240, 40), reason: 'longer at the bottom, the top stays at 100');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at + const Offset(360, 300));
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(at + const Offset(361, 300));
    await tester.pump();
    expect(RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1), SystemMouseCursors.resizeUpDown);

    // at 30 degrees the corner across from the one that is pulled holds its place on the screen
    await show(30);
    Offset corner(Rect r, Offset p) {
      final d = p - r.center, c = math.cos(math.pi / 6), s = math.sin(math.pi / 6);
      return r.center + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
    }
    await tester.dragFrom(at + corner(box, box.bottomRight), const Offset(50, 60));
    await tester.pump();
    expect(dropped!.width, greaterThan(box.width));
    expect((corner(dropped!, dropped!.topLeft) - corner(box, box.topLeft)).distance, lessThan(1.5));
    expect((corner(dropped!, dropped!.bottomRight) - corner(box, box.bottomRight) - const Offset(50, 60)).distance, lessThan(1.5));
  });

  for (final language in ['id', 'en']) {
    testWidgets('Preset history and margins stay local until Save ($language)', (tester) async {
      window(tester, const Size(1366, 768));
      final (show, core) = await editorsLoaded(tester);
      final localHistory = language == 'id';
      if (!localHistory) show.lib.value.screens.removeWhere((screen) => screen.id != 'scr');
      core.protocolMinor = localHistory ? 46 : 44;
      core.info.settings.operator.language = language;
      var saves = 0;
      final look = core.looks.looks.singleWhere((x) => x.name == 'Lirik');
      final monitor = core.looks.stageLayouts.singleWhere((x) => x.name == look.name);
      core.answer = (request) {
        if (request.hasGetDisplayPresets()) {
          expect(request.getDisplayPresets.historyFor, look.id);
          final saved = look.deepCopy()..name = 'Former name';
          saved.screens.firstWhere((r) => r.screenId == 'scr').ensureDesign().minimumTextPercent = 92;
          final stage = monitor.deepCopy()..name = saved.name;
          stage.elements.first.rect[0] += 85;
          return Response(displayPresets: DisplayPresetList(versions: [
            PresetVersion(
              replacedMs: Int64(DateTime.utc(2026, 12, 13, 20, 16, 59).millisecondsSinceEpoch),
              boothOffsetMinutes: localHistory ? 420 : null,
              preset: DisplayPreset(look: saved, stage: stage),
            ),
          ]));
        }
        if (request.hasEditDisplayPreset()) {
          saves++;
          expect(request.editDisplayPreset.expected.look, look);
          expect(request.editDisplayPreset.expected.stage, monitor);
          expect(request.editDisplayPreset.preset.look.name, look.name);
          expect(request.editDisplayPreset.preset.stage.name, monitor.name);
          if (localHistory) {
            final preset = request.editDisplayPreset.preset;
            core.looks = core.looks.deepCopy();
            core.looks.looks[core.looks.looks.indexWhere((x) => x.id == look.id)] = preset.look;
            core.looks.stageLayouts[core.looks.stageLayouts.indexWhere((x) => x.id == monitor.id)] = preset.stage;
            throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'lost reply');
          }
          return Response(done: Done());
        }
        return null;
      };
      await tester.pumpWidget(app(show, locale: Locale(language)));
      await settle(tester);
      core.sent.clear();
      await toScreens(tester);
      final s = S.of(tester.element(find.byType(EditCanvas).first));
      expect(s.localeName, language);
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await settle(tester);
        await tester.tap(f.first);
        await settle(tester);
      }
      Future<void> commit(String name, String value) async {
        await tester.ensureVisible(field(name));
        await settle(tester);
        await tester.enterText(field(name), value);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
      }
      Finder tool(String label) => find.byWidgetPredicate((w) => w is MpButton && (tipNamed(w.tooltip, label) || w.label == label));
      List<RenderOutput> renders() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
          .where((w) => w.request?.width == 1280).map((w) => w.request!).toList();
      ScreenDesign design() => renders().single.preset.look.screens.singleWhere((r) => r.screenId == 'scr').design;
      await tap(pressable(s.layoutOptions));
      await tap(find.text(s.layoutPrevious));
      expect(find.byWidgetPredicate((w) => w is ChoiceMenu<int> && w.label == s.layoutPrevious), findsNothing);
      expect(find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == s.outputDestinations),
          localHistory ? findsOneWidget : findsNothing);
      expect(find.text(s.layoutVersionLabel(localHistory ? '14/12/2026 03:16:59' : '13/12/2026 20:16:59 UTC')), findsOneWidget);
      expect(renders(), hasLength(2));
      expect(renders().last.slide, renders().first.slide);
      expect(renders().last.preset.stage.elements.first.rect.first, monitor.elements.first.rect.first + 85);
      expect(saves, 0);
      await press(tester, LogicalKeyboardKey.escape);
      await settle(tester);
      expect(design().minimumTextPercent, 0);
      await tap(pressable(s.layoutOptions));
      await tap(find.text(s.layoutPrevious));
      await tap(tool(s.layoutVersionDraft));
      expect(design().minimumTextPercent, 92);
      expect(saves, 0);
      await tap(tool(s.undo));
      expect(design().minimumTextPercent, 0);
      expect(renders().single.preset.stage, monitor);
      await tap(tool(s.layoutRedo));
      await tap(find.text(s.edSafe));
      await commit('${s.edSafe} · ${s.edLeft}', '11');
      await commit('${s.edSafe} · ${s.edBottom}', '18');
      await commit(s.layoutMinPercent, '84');
      final canvas = tester.widget<EditCanvas>(find.byType(EditCanvas).first);
      expect(canvas.safe, isTrue);
      expect(canvas.margins.left, closeTo(.11, .001));
      expect(canvas.margins.bottom, closeTo(.18, .001));
      expect(design().minimumTextPercent, 84);
      expect(renders().single.preset.look.screens.singleWhere((r) => r.screenId == 'bc').design.safeMargins, isEmpty);
      await tap(tool(s.layoutCompareScreens));
      expect(renders(), hasLength(2));
      expect(renders().first.preset.look, look);
      expect(renders().last.preset.look, isNot(look));
      await tap(tool(s.layoutEndCompare));
      expect(saves, 0);
      await tap(tool(s.layoutPresetApply));
      expect(saves, 1);
      expect(find.textContaining('lost reply'), findsNothing);
      expect(tester.widget<MpButton>(tool(s.layoutPresetApply)).onPressed, isNull);
      expect(core.sent, isEmpty);
      await done(tester);
    });
  }

  testWidgets('Poster transition belongs to the preset and persists without a Live command', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 60;
    show.onSnapshot(sundayRundownSnapshot()..looks.add('Pengumuman'));
    show.onTelemetry(rundownTelemetry(id: '', item: '', done: const []));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> tap(String label, {bool last = false}) async {
      final target = last ? find.text(label).last : find.text(label).first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap('Display presets');
    expect(find.text('Poster transition'), findsNothing);
    await tap('Songs');
    await tap('Posters & videos', last: true);
    expect(find.text('Poster transition'), findsOneWidget);
    await tap('Show slide');
    expect(find.text('Poster transition'), findsNothing);
    await tap('Show slide');
    await tap('Dissolve · 0.3 s');
    final old = core.looks.looks.singleWhere((x) => x.name == 'Pengumuman');
    core.answer = (r) {
      if (!r.hasEditDisplayPreset()) return null;
      final edit = r.editDisplayPreset, saved = edit.preset.look;
      expect(edit.expected.look, old);
      expect(saved.posterDissolve, isTrue);
      core.looks = core.looks.deepCopy();
      core.looks.looks[core.looks.looks.indexWhere((x) => x.id == old.id)] = saved;
      return Response(done: Done());
    };
    await tap('Save preset');
    expect(core.looks.looks.singleWhere((x) => x.name == 'Pengumuman').posterDissolve, isTrue);
    await tap('Back to rundown');
    await tap('Display presets');
    if (find.text('Songs').evaluate().isNotEmpty) {
      await tap('Songs');
      await tap('Posters & videos', last: true);
    }
    expect(tester.widget<Segmented<bool>>(find.ancestor(
        of: find.text('Dissolve · 0.3 s'), matching: find.byType(Segmented<bool>))).selected, isTrue);
    await tap('Stage');
    expect(find.text('Poster transition'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('preset drafts require their original and a restored library can replace the ID', (tester) async {
    window(tester, const Size(1366, 768));
    final core = EditorsCore()..protocolMinor = 66;
    final recovery = EditRecovery((_) {});
    final show = ShowController(core, recovery: recovery)
      ..onSnapshot(sundayRundownSnapshot()..looks.add('Pengumuman'))
      ..onTelemetry(rundownTelemetry(id: '', item: '', done: const []));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> tap(String label) async {
      final target = find.text(label).last;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    final save = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Save preset');
    bool canSave() => tester.widget<MpButton>(save).onPressed != null;
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap('Display presets');
    await tap('Songs');
    await tap('Posters & videos');
    await tap('Dissolve · 0.3 s');
    expect(canSave(), isTrue);
    show.librarySession.value = 'same library';
    show.displayVersion.value++;
    await tester.pumpAndSettle();
    expect(canSave(), isTrue);
    core.looks = core.looks.deepCopy();
    core.looks.looks.singleWhere((l) => l.name == 'Pengumuman').posterDissolve = true;
    show.librarySession.value = 'changed library';
    show.displayVersion.value++;
    await tester.pumpAndSettle();
    expect(canSave(), isFalse);
    expect(find.text('The original changed. Check the saved version.'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(canSave(), isFalse);
    core.looks = core.looks.deepCopy();
    core.looks.looks.singleWhere((l) => l.name == 'Pengumuman').id = 'restored';
    show.displayVersion.value++;
    await tester.pumpAndSettle();
    expect(find.text('Poster transition'), findsOneWidget);
    expect(canSave(), isFalse);
    expect(core.requests.where((r) => r.hasEditDisplayPreset() || r.hasSetSettings()), isEmpty);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('a failed preset reload can retry in place without exposing output settings', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 66;
    show.onSnapshot(sundayRundownSnapshot()..looks.add('Khotbah'));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Display presets').first);
    await tester.pumpAndSettle();
    expect(find.text('Text animation'), findsOneWidget);
    final pending = Completer<void>();
    core.looksGate = pending.future;
    show.librarySession.value = 'another booth';
    show.displayVersion.value++;
    await settle(tester);
    expect(find.text('Loading display presets…'), findsOneWidget);
    expect(find.text('Add output'), findsNothing);
    pending.completeError(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'busy'));
    await tester.pumpAndSettle();
    core.looksGate = null;
    await tester.tap(find.text('Reload display presets'));
    await tester.pumpAndSettle();
    expect(find.text('Text animation'), findsOneWidget);
    expect(find.text('Reload display presets'), findsNothing);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Preset controls follow the content, screen and visible layers without a Live command', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 56;
    show.onSnapshot(sundayRundownSnapshot()..looks.add('Khotbah'));
    show.onTelemetry(rundownTelemetry(id: '', item: '', done: const []));
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    Future<void> tap(String label, {bool last = false}) async {
      final target = last ? find.text(label).last : find.text(label).first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }
    await press(tester, LogicalKeyboardKey.f12);
    await tester.pumpAndSettle();
    await tap('Display presets');
    expect(find.text('Text animation'), findsOneWidget);
    expect(find.text('Limit text shrinking'), findsNothing);
    await tap('Safe area');
    expect(find.bySemanticsLabel('Limit text shrinking'), findsOneWidget);
    final reading = tester.widget<MpDisclosureRow>(find.widgetWithText(MpDisclosureRow, 'Safe area'));
    reading.focusNode!.requestFocus();
    await tester.pump();
    await press(tester, LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Limit text shrinking'), findsNothing);
    expect(reading.focusNode!.hasFocus, isTrue);
    await tap('Show slide');
    expect(find.text('Text animation'), findsNothing);
    expect(find.text('Safe area'), findsNothing);
    expect(find.text('Logos and graphics'), findsOneWidget);
    await tap('Show slide');
    expect(find.text('Text animation'), findsOneWidget);
    await tap('Songs');
    await tap('Presentations', last: true);
    expect(find.text('Text animation'), findsNothing);
    await tap('Safe area');
    expect(find.text('Limit text shrinking'), findsNothing);
    await tap('Logos and graphics');
    expect(find.text('LED mask in preview'), findsNothing);
    await tap('Stage');
    expect(find.text('Logos and graphics'), findsNothing);
    expect(find.text('Speaker monitor'), findsOneWidget);
    await tap('Speaker monitor');
    expect(find.text('More layouts'), findsNothing);
    expect(find.text('Add element'), findsNothing);
    await tap('Speaker monitor');
    expect(find.text('Worship leader'), findsNothing);
    await tap('More layouts');
    expect(find.text('Worship leader'), findsOneWidget);
    await tap('More layouts');
    expect(find.text('Worship leader'), findsNothing);
    final old = core.looks.stageLayouts.singleWhere((x) => x.name == 'Khotbah');
    core.answer = (r) {
      if (!r.hasEditDisplayPreset()) return null;
      final edit = r.editDisplayPreset, saved = edit.preset.stage;
      expect(edit.expected.stage, old);
      expect(saved.speakerMonitor, isTrue);
      expect(saved.elements, old.elements);
      core.looks = core.looks.deepCopy();
      core.looks.stageLayouts[core.looks.stageLayouts.indexWhere((x) => x.id == old.id)] = saved;
      return Response(done: Done());
    };
    await tap('Speaker monitor');
    await tap('Save preset');
    expect(core.looks.stageLayouts.singleWhere((x) => x.name == 'Khotbah').speakerMonitor, isTrue);
    await tap('Back to rundown');
    await tap('Display presets');
    if (find.text('Songs').evaluate().isNotEmpty) {
      await tap('Songs');
      await tap('Presentations', last: true);
    }
    await tap('Stage');
    expect(find.text('Speaker monitor'), findsOneWidget);
    expect(find.text('More layouts'), findsNothing);
    await tap('Speaker monitor');
    expect(find.text('More layouts'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Stage countdown fits between the text and notes and the sample stays out of the service', (tester) async {
    window(tester, const Size(1366,768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 47;
    await tester.pumpWidget(app(show));
    await settle(tester);
    core.sent.clear();
    await toScreens(tester);
    Future<void> tap(String label) async {
      final f = find.text(label).first;
      await tester.ensureVisible(f);
      await settle(tester);
      await tester.tap(f);
      await settle(tester);
    }
    RenderOutput frame() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280).request!;
    await tap('Stage');
    await tap('Text & notes');
    await tap('Add element');
    await tap('Segment countdown');
    final stage = frame().preset.stage;
    final added = stage.elements.last;
    expect(added.link.hasCountdown(), isTrue);
    Rect box(StageElementInfo e) => Rect.fromLTWH(e.rect[0], e.rect[1], e.rect[2], e.rect[3]);
    expect(stage.elements.where((e) => e != added && box(e).overlaps(box(added))), isEmpty);
    expect(frame().segment.hasCountdown(), isFalse);
    await tap('Preview 15:00');
    final demo = frame().segment.countdown;
    expect(demo.seconds, 900);
    expect(demo.hasFrame(), isTrue, reason: 'RenderOutput rejects a countdown without a valid placement.');
    expect(demo.frame.width, inInclusiveRange(100, 10000 - demo.frame.x));
    expect(demo.frame.height, inInclusiveRange(100, 10000 - demo.frame.y));
    final thumbnails = tester.widgetList<DraftPicture>(find.byType(DraftPicture)).where((f) => f.request?.width == 192);
    expect(thumbnails, isNotEmpty);
    expect(thumbnails.any((f) => f.request!.segment.hasCountdown()), isFalse);
    await tap('All screens');
    final frames = tester.widgetList<DraftPicture>(find.descendant(of: find.byType(OutputOverview), matching: find.byType(DraftPicture)));
    expect(frames, isNotEmpty);
    expect(frames.any((f) => f.request!.segment.hasCountdown()), isFalse);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    await tap('Save preset');
    final sent = core.requests.singleWhere((r) => r.hasEditDisplayPreset()).editDisplayPreset;
    expect(sent.preset.stage, stage);
    expect(core.requests.any((r) => r.hasEditRundown()), isFalse);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Song preset separates languages and screen styles without rewriting songs', (tester) async {
    window(tester, const Size(1366,768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 41;
    await tester.pumpWidget(app(show));
    await settle(tester);
    core.sent.clear();
    await toScreens(tester);
    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f.first);
      await tester.tap(f.first);
      await settle(tester);
    }
    Future<void> size(String v) async {
      await tester.enterText(field('Size'), v);
      await press(tester, LogicalKeyboardKey.enter);
      await settle(tester);
    }
    RenderOutput draft() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280).request!;
    ScreenLookInfo screen(String id) => draft().preset.look.screens.firstWhere((r) => r.screenId == id);
    await tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
    Focus.of(tester.element(find.text('One language'))).requestFocus();
    await tester.pump();
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('One language'), findsNothing);
    await tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
    await size('88');
    await tap(find.text('Multilingual'));
    expect(draft().slide.hasLyricLanguages(), isTrue);
    expect(find.text('Multilingual example'), findsOneWidget);
    expect(find.textContaining('The text shrinks to fit'), findsOneWidget);
    await tap(find.text('1 pair'));
    expect(draft().slide.lyricLanguages.translations.single.text.split('\n'), hasLength(1));
    await tap(find.text('2 pairs'));
    expect(draft().slide.lyricLanguages.translations.single.text.split('\n'), hasLength(2));
    await size('81');
    await tap(find.text('Translation'));
    await size('56');
    await tap(pressable('Italic'));
    expect(screen('scr').design.lyricTranslation.italic, isTrue);
    expect(screen('scr').design.lyricMain.size, 81);
    expect(screen('scr').design.lyricTranslation.size, 56);
    expect(screen('bc').design.hasLyricTranslation(), isFalse);
    await tap(find.widgetWithText(MpButton, 'All screens'));
    await tap(find.descendant(of: find.byType(OutputOverview), matching: find.textContaining('Broadcast', findRichText: true)));
    expect(find.text('Translation'), findsOneWidget);
    await size('42');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(screen('bc').design.lyricTranslation.size, 42);
    expect(screen('bc').design.hasLyricMain(), isFalse);
    expect(screen('scr').design.lyricTranslation.size, 56);
    await tap(find.text('One language'));
    expect(draft().slide.hasLyricLanguages(), isFalse);
    expect(find.textContaining('The text shrinks to fit'), findsNothing);
    expect(screen('scr').template.elements.where((e) => e.hasText()).first.text.size, 88);
    await tap(find.text('Save preset'));
    final sent = core.requests.singleWhere((r) => r.hasEditDisplayPreset()).editDisplayPreset;
    expect(sent.preset.look.screens.firstWhere((r) => r.screenId == 'bc').design.lyricTranslation.size, 42);
    expect(sent.expected.look.screens.every((r) => !r.design.hasLyricTranslation()),isTrue);
    expect(core.requests.any((r) => r.hasEditPresentation()), isFalse);
    expect(core.sent,isEmpty);
    await done(tester);
  });

  testWidgets('A black colour accepts HSB channels in order and Escape closes just its picker', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 77;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
    await settle(tester);
    final open = find.text('#FFFFFF');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    final black = pressable('#000000').first;
    await tester.ensureVisible(black);
    await tester.tap(black);
    await settle(tester);
    for (final (name, value) in [('Hue (°)', '120'), ('Saturation (%)', '100'), ('Brightness (%)', '100')]) {
      final input = field(name).first;
      await tester.ensureVisible(input);
      await tester.enterText(input, value);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }
    final green = find.text('#00FF00');
    expect(green, findsOneWidget);
    await tester.tap(field('Brightness (%)').first);
    await tester.pump();
    await press(tester, LogicalKeyboardKey.escape); // leave the number field
    await press(tester, LogicalKeyboardKey.escape); // collapse the colour well
    await tester.pumpAndSettle();
    expect(field('Color hex'), findsNothing);
    expect(green.hitTestable(), findsOneWidget);
    await press(tester, LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(field('Color hex'), findsOneWidget);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Going back to a screen in the editor asks for the same picture, so its last one can show at once', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 26;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    Finder picture(int width, [String? screen]) => find.byWidgetPredicate((w) => w is DraftPicture &&
        w.request?.width == width && (screen == null || w.request!.screenId == screen));
    final state = tester.state(picture(1280, 'scr'));
    final first = tester.widget<DraftPicture>(picture(1280)).request;
    await tester.tap(picture(192, 'bc'));
    await settle(tester);
    expect(tester.state(picture(1280, 'bc')), same(state));
    await tester.tap(picture(192, 'scr'));
    await settle(tester);
    expect(tester.state(picture(1280, 'scr')), same(state));
    expect(tester.widget<DraftPicture>(picture(1280)).request, first);
    await done(tester);
  });

  testWidgets('Display preset opens on the audience screen and compares the same slide without cueing', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 26;
    show.lib.value.screens.first.alpha = true; // BG Only is opaque, Screen is still the program
    await tester.pumpWidget(app(show));
    await settle(tester);
    core.sent.clear();
    await toScreens(tester);
    final toggle = find.widgetWithText(MpButton, 'All screens');
    expect(tester.widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280).request!.screenId, 'scr');
    await tester.tap(toggle);
    await settle(tester);
    final overview = find.byType(OutputOverview);
    final frames = tester.widgetList<DraftPicture>(find.descendant(of: overview, matching: find.byType(DraftPicture)))
        .map((w) => w.request!).toList();
    expect(frames.map((f) => f.screenId), unorderedEquals(['scr', 'bc', 'st']));
    expect(frames.every((f) => f.slide == frames.first.slide), isTrue);
    expect(frames.last.preset.hasStage(), isTrue);
    expect(find.text('Audience'), findsWidgets);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(overview, findsNothing);
    expect(tester.widget<MpButton>(toggle).focusNode!.hasFocus, isTrue);
    expect(find.text('Compare screens'), findsNothing);
    await press(tester, LogicalKeyboardKey.enter);
    await settle(tester);
    await tester.tap(find.descendant(of: overview, matching: find.textContaining('Broadcast', findRichText: true)));
    await settle(tester);
    expect(overview, findsNothing);
    expect(tester.widgetList<DraftPicture>(find.byType(DraftPicture))
        .singleWhere((w) => w.request?.width == 1280).request!.screenId, 'bc');
    Future<void> tool(String tooltip) async {
      await tester.tap(find.byWidgetPredicate((w) => w is MpButton && (tipNamed(w.tooltip, tooltip) || w.label == tooltip)));
      await settle(tester);
    }
    await tool('Show safe margins');
    final before = tester.getRect(toggle);
    final canvas = find.byType(EditCanvas);
    final small = tester.getSize(canvas);
    await tool('Enlarge preview');
    expect(find.text('Back to editor'), findsOneWidget);
    expect(tester.getSize(canvas).width, greaterThan(small.width * 1.2));
    expect(tester.widget<EditCanvas>(canvas).editable, isFalse);
    expect(tester.widget<EditCanvas>(find.byType(EditCanvas)).safe, isFalse);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(find.text('Back to editor'), findsNothing);
    expect(tester.getRect(toggle), before);
    expect(tester.getSize(canvas), small);
    expect(tester.widget<MpButton>(find.byWidgetPredicate(
      (w) => w is MpButton && (tipNamed(w.tooltip, 'Enlarge preview') || w.label == 'Enlarge preview'),
    )).focusNode!.hasFocus, isTrue);
    expect(tester.widget<EditCanvas>(find.byType(EditCanvas)).safe, isTrue);
    expect(core.sent, isEmpty);
    expect(core.requests.any((r) => r.hasEditDisplayPreset()), isFalse);
    await done(tester);
  });

  testWidgets('A short browser window keeps the preset legible and all three outputs in view', (tester) async {
    window(tester, const Size(800, 600));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    core.protocolMinor = 26;
    show.lib.value.screens.removeWhere((screen) => screen.id == 'bg');
    await tester.pumpWidget(app(show));
    await settle(tester);
    core.sent.clear();
    await toScreens(tester);
    expect(tester.getSize(find.byType(EditCanvas)).width, greaterThan(300));
    final toggle = find.widgetWithText(MpButton, 'All screens');
    await tester.tap(toggle);
    await settle(tester);
    final overview = find.byType(OutputOverview);
    final frames = find.descendant(of: overview, matching: find.byType(DraftPicture));
    expect(frames, findsNWidgets(3));
    for (var i = 0; i < 3; i++) {
      final frame = tester.getRect(frames.at(i));
      expect(frame.bottom, lessThanOrEqualTo(tester.getRect(overview).bottom));
      expect(frame.height, greaterThan(80));
    }
    await tester.tap(frames.last);
    await settle(tester);
    expect(overview, findsNothing);
    expect(core.sent, isEmpty);
    expect(core.requests.any((r) => r.hasEditDisplayPreset()), isFalse);
    await done(tester);
  });

  testWidgets('A hidden preset layer offers Show and reveals its preserved properties', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 26;
    final row = core.looks.looks.firstWhere((look) => look.name == 'Lirik').screens.firstWhere((screen) => screen.screenId == 'scr');
    row.foreground = true;
    row.template = Slide(id: 'hidden-layer-qa', size: [1920, 1080], elements: [
      Element(text: TextBox(name: 'Song heading', text: 'Example', rect: [120, 240, 900, 160], size: 60, color: [1, 1, 1, 1])),
    ]);
    row.ensureDesign().ensureLayers().hidden.add(0);
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(pressable('Song heading'));
    await settle(tester);
    expect(find.text('Element hidden on Audience'), findsOneWidget);
    expect(find.text('Text source'), findsNothing);
    expect(find.byTooltip('Arrange Song heading'), findsNothing);
    await tester.tap(find.text('Show Song heading'));
    await settle(tester);
    expect(find.text('Element hidden on Audience'), findsNothing);
    expect(find.text('Text source'), findsOneWidget);
    expect(tester.widget<EditCanvas>(find.byType(EditCanvas)).items.single.rect.height, 160);
    expect(core.sent, isEmpty);
    await done(tester);
  });

  testWidgets('Outputs retains drafts across navigation and Undo requires Apply to restore routing', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 26;
    final original = core.info.screensInUse.map((o) => o.deepCopy()).toList();
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).first);
      await settle(tester);
    }
    await tap('Outputs');
    expect(find.text('BG Only'), findsNothing);
    await tap('Add output');
    await tap('Preview only');
    await tap('NDI');
    await tap('Library');
    await tap('Outputs');
    expect(find.text('NDI'), findsOneWidget);
    expect(core.requests.any((r) => r.hasSetSettings()), isFalse);
    await tap('Apply');
    expect(core.info.settings.screens, hasLength(original.length + 1));
    expect(core.info.settings.screens.where((o) => o.id == 'bg').single, original.singleWhere((o) => o.id == 'bg'));
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(core.info.settings.screens, hasLength(original.length + 1));
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(1));
    await tap('Apply');
    expect(core.info.settings.screens, orderedEquals(original));
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(2));
    await done(tester);
  });

  testWidgets('Outputs waits for the new booth and drops the previous route, focused field and Undo', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 66;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    await tester.tap(find.text('Outputs').first);
    await settle(tester);
    final setup = tester.widget<ScreensScreen>(find.byType(ScreensScreen)).setup;
    await tester.enterText(field('Name'), 'Morning');
    await settle(tester);
    await tester.tap(find.text('Apply'));
    await settle(tester);
    expect(core.info.settings.screens.first.name, 'Morning');
    await tester.enterText(field('Name'), 'Pending');
    await settle(tester);
    show.librarySession.value = 'another booth';
    await settle(tester);
    expect(find.text('Add output'), findsNothing);
    expect(field('Name'), findsNothing);
    core.info = core.info.deepCopy()
      ..settings.screens.first.name = 'Evening'
      ..settings.screens.first.output = 'ndi:Evening';
    await setup.load();
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(tester.widget<EditableText>(field('Name')).controller.text, 'Evening');
    expect(tester.widget<MpButton>(find.widgetWithText(MpButton, 'Apply')).onPressed, isNull);
    await press(tester, LogicalKeyboardKey.enter, ctrl: true);
    await settle(tester);
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(1));
    expect(core.info.settings.screens.first.output, 'ndi:Evening');
    expect(core.requests.where((r) => r.hasGetUsage()), isEmpty);
    await done(tester);
  });

  testWidgets('Outputs shares one frame rate across devices and locks it again after Apply', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await editorsLoaded(tester, onAir: true);
    core.protocolMinor = 26;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    Future<void> tap(String text) async {
      await tester.tap(find.text(text).first);
      await settle(tester);
    }
    await tap('Outputs');
    final rate = find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == 'Frame rate for all outputs');
    ChoiceMenu<String> menu() => tester.widget<ChoiceMenu<String>>(rate);
    expect(menu().onSelect, isNull);
    await tap('Unlock outputs');
    await tap('29.97');
    await tap('59.94');
    await tap('Broadcast');
    await tap('Advanced settings');
    expect(menu().selected, '59.94');
    expect(core.requests.any((r) => r.hasSetSettings()), isFalse);
    await tap('Apply');
    expect(core.info.settings.frameRate, '59.94');
    expect(menu().onSelect, isNull);
    await tap('Library');
    await tap('Outputs');
    expect(menu().selected, '59.94');
    await done(tester);
  });

  testWidgets('Outputs validates the current field before Apply, including a name still in focus', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 26;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    await tester.tap(find.text('Outputs').first);
    await settle(tester);
    final apply = find.byWidgetPredicate((w) => w is MpButton && w.label == 'Apply');
    final applyAtRest = tester.getRect(apply);
    expect(find.text('Discard changes'), findsNothing);
    final advanced = find.widgetWithText(MpDisclosureRow, 'Advanced settings');
    expect(tester.getSemantics(advanced).label, isNot(contains('29.97')));
    expect(find.bySemanticsLabel('Frame rate for all outputs: 29.97'), findsOneWidget);
    expect(tester.getSemantics(find.byKey(const ValueKey('scr'))).label, 'Audience, NDI, 1920 × 1080');
    await tester.tap(advanced);
    await settle(tester);
    expect(field('Width (px)'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    await settle(tester);
    expect(field('Width (px)'), findsNothing);
    expect(tester.widget<MpDisclosureRow>(advanced).focusNode!.hasFocus, isTrue);
    await tester.enterText(field('Name'), core.info.screensInUse[1].name.toUpperCase());
    await settle(tester);
    expect(tester.getRect(apply), applyAtRest);
    expect(find.textContaining('Another screen'), findsOneWidget);
    expect(tester.widget<MpButton>(apply).onPressed, isNull);
    await tester.enterText(field('Name'), 'Lobby');
    await settle(tester);
    expect(tester.widget<MpButton>(apply).onPressed, isNotNull);
    await tester.tap(apply);
    await settle(tester);
    expect(core.info.settings.screens.first.name, 'Lobby');
    await tester.tap(find.text('Advanced settings'));
    await settle(tester);
    await tester.enterText(field('Name'), 'Gallery');
    await tester.ensureVisible(field('Width (px)'));
    await tester.enterText(field('Width (px)'), '801');
    await settle(tester);
    expect(tester.widget<MpButton>(apply).onPressed, isNull);
    await press(tester, LogicalKeyboardKey.enter, ctrl: true);
    await settle(tester);
    expect(core.requests.where((r) => r.hasSetSettings()), hasLength(1));
    await tester.tap(find.text('Discard changes'));
    await settle(tester);
    expect(tester.widget<EditableText>(field('Name')).controller.text, 'Lobby');
    expect(tester.widget<MpButton>(apply).onPressed, isNull);
    await done(tester);
  });

  testWidgets('Outputs: one presentation screen can grow to ten with independent roles and sizes', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 14;
    core.info.screensInUse.removeWhere((o) => o.id != 'scr');
    await tester.pumpWidget(app(show));
    await settle(tester);
    core.sent.clear();
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    await tester.tap(find.text('Outputs').first);
    await settle(tester);
    expect(find.text('Layout at start'), findsNothing);
    Future<void> useStage() async {
      await tester.tap(find.text('Audience').last);
      await settle(tester);
      await tester.tap(find.text('Stage'));
      await settle(tester);
    }
    for (var n = 0; n < 9; n++) {
      await tester.tap(find.text('Add output'));
      await settle(tester);
      if (n == 0) await useStage();
    }
    await useStage();
    await tester.enterText(field('Name'), 'Stage gallery');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.tap(find.text('Preview only').last);
    await settle(tester);
    await tester.tap(find.text('NDI').last);
    await settle(tester);
    await tester.ensureVisible(find.text('Advanced settings'));
    await tester.tap(find.text('Advanced settings'));
    await settle(tester);
    await tester.ensureVisible(field('Width (px)'));
    await tester.enterText(field('Width (px)'), '1440');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.ensureVisible(field('Height (px)'));
    await tester.enterText(field('Height (px)'), '900');
    await press(tester, LogicalKeyboardKey.enter);
    await tester.tap(find.text('Apply').first);
    await settle(tester);
    final configured = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings.screens : null).single;
    expect(configured, hasLength(10));
    expect(configured.map((o) => o.id).toSet(), hasLength(10));
    expect(configured.where((o) => o.stage), hasLength(2));
    expect(configured.last.name, 'Stage gallery');
    expect(configured.last.output, 'ndi:Stage gallery');
    expect((configured.last.width, configured.last.height), (1440, 900));
    expect(configured.first.id, 'scr');
    expect(core.sent, isEmpty);
    if (linux) {
      await tester.ensureVisible(find.text('Stage gallery').last);
      await settle(tester);
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_outputs_ten_150_text.png'));
    }
    window(tester, const Size(1093, 566), text: 2);
    await settle(tester);
    final selector = find.byWidgetPredicate((w) => w is ChoiceMenu<String> && w.label == 'Screen');
    await tester.tap(selector);
    await settle(tester);
    expect(find.text('Screen 1'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Screen 1'), findsNothing);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('Display defaults: one picker links Scripture to a named preset and its stage layout', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final (show, core) = await editorsLoaded(tester);
    core.protocolMinor = 14;
    final variant = core.looks.looks.firstWhere((l) => l.name == 'Ayat').deepCopy()
      ..id = 'ayat-two'
      ..name = 'Ayat Alkitab 2';
    core.looks.looks.add(variant);
    core.looks.stageLayouts.add(StageLayoutInfo(id: 'stage-two', name: variant.name, size: [1920, 1080]));
    await tester.pumpWidget(app(show));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.f12);
    await settle(tester);
    await tester.tap(find.text('Display presets'));
    await settle(tester);
    await tester.tap(find.text('Defaults by content type'));
    await settle(tester);
    await tester.tap(find.text('Automatic · Scripture'));
    await settle(tester);
    await tester.tap(find.text(variant.name));
    await settle(tester);
    final choices = core.asked((r) => r.hasSetSettings() ? r.setSettings.settings.auto.choices : null).single;
    expect(choices.map((c) => (c.kind, c.screenId, c.name)), unorderedEquals([
      (ContentKind.CONTENT_KIND_SCRIPTURE, '', variant.name),
      (ContentKind.CONTENT_KIND_SCRIPTURE, 'st', variant.name),
    ]));
    expect(find.text(variant.name), findsOneWidget);
    await done(tester);
  });

  testWidgets('Lirik position changes the selected screen text draft at large Indonesian text size', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final (show, core) = await editorsLoaded(tester);
    core.info.settings.operator.language = 'id';
    final look = core.looks.looks.firstWhere((l) => l.name == 'Lirik');
    final main = look.screens.firstWhere((r) => r.screenId == 'scr');
    final stream = look.screens.firstWhere((r) => r.screenId == 'bc').deepCopy();
    main.template = oneStyle(look);
    main.themed = true;
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await settle(tester);
    await toLyricPreset(tester, 'Preset tampilan');

    final controls = find.byWidgetPredicate((w) => w is Segmented<LyricPosition>);
    Finder position(String label) => find.descendant(of: controls, matching: pressable(label));
    final textBox = find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Geser kotak lirik di pratinjau');
    expect(find.text('Posisi lirik · Layar jemaat'), findsOneWidget);
    await tester.tap(position('Tengah'));
    await settle(tester);
    final centred = tester.getRect(textBox);
    final upward = await tester.startGesture(centred.center);
    await upward.moveBy(const Offset(0, -35));
    await upward.moveBy(const Offset(0, -15));
    await settle(tester);
    expect(tester.getRect(textBox).top, closeTo(centred.top - 50, 0.5), reason: 'a tall box must not limit moving the lyrics toward the top');
    await upward.cancel();
    await settle(tester);
    expect(tester.getRect(textBox).topLeft, centred.topLeft);

    await tester.tap(position('Atas'));
    await settle(tester);
    expect(tester.widget<Segmented<LyricPosition>>(controls).selected, LyricPosition.top);
    expect(core.asked((r) => r.hasEditLook() ? r : null), isEmpty);

    final before = tester.getRect(textBox);
    final scale = before.width / 1544;
    const delta = Offset(22, 18);
    final drag = await tester.startGesture(before.center);
    await drag.moveBy(delta);
    await settle(tester);
    expect(tester.getRect(textBox).topLeft.dx, closeTo(before.left + delta.dx, 0.5));
    expect(tester.getRect(textBox).topLeft.dy, closeTo(before.top + delta.dy, 0.5));
    expect(tester.widget<Segmented<LyricPosition>>(controls).selected, LyricPosition.top, reason: 'dragging changes only the preview');
    await drag.up();
    await settle(tester);
    expect(find.text('Posisi khusus'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowRight, shift: true);
    await settle(tester);

    final custom = tester.getRect(textBox);
    final cancelled = await tester.startGesture(custom.center);
    await cancelled.moveBy(const Offset(-20, 12));
    await cancelled.moveBy(const Offset(-10, 8));
    await settle(tester);
    expect(tester.getRect(textBox).topLeft, isNot(custom.topLeft));
    await cancelled.cancel();
    await settle(tester);
    expect(tester.getRect(textBox).topLeft, custom.topLeft);
    expect(core.asked((r) => r.hasEditLook() ? r : null), isEmpty);
    if (linux) await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_edit_lyric_position.png'));

    await tester.tap(pressable('Broadcast').first);
    await settle(tester);
    expect(find.text('Posisi lirik · Broadcast'), findsOneWidget);
    expect(tester.widget<Segmented<LyricPosition>>(controls).selected, isNull, reason: 'the original lower third keeps its custom position');
    await tester.tap(position('Tengah'));
    await settle(tester);
    await press(tester, LogicalKeyboardKey.keyZ, ctrl: true);
    await settle(tester);
    expect(tester.widget<Segmented<LyricPosition>>(controls).selected, isNull);
    await tester.tap(find.text('Terapkan'));
    await settle(tester);
    final applied = core.asked((r) => r.hasEditLook() ? r.editLook.look : null).single;
    final text = applied.screens.firstWhere((r) => r.screenId == 'scr').template.elements.first.text;
    expect(text.rect, [188 + (delta.dx / scale).round() + 10, 54 + (delta.dy / scale).round(), 1544, 810]);
    expect(text.valign, VAlign.V_ALIGN_TOP);
    expect(applied.screens.firstWhere((r) => r.screenId == 'bc'), stream);

    show.onTelemetry(telemetry(id: 'a', slide: 0, item: 1, look: 'Lirik'));
    await settle(tester);
    expect(textBox, findsNothing, reason: 'moving the lyrics is disabled when the outputs are locked');
    expect(tester.widget<Segmented<LyricPosition>>(controls).onSelect, isNull);
    await done(tester);
  });

  testWidgets('Fixed-size text respects the vertical alignment of its preview frame', (tester) async {
    for (final (alignment, fraction) in [
      (VAlign.V_ALIGN_TOP, 0.0), (VAlign.V_ALIGN_MIDDLE, 0.5), (VAlign.V_ALIGN_BOTTOM, 1.0),
    ]) {
      final box = TextBox(rect: [0, 0, 300, 160], text: '35:00', size: 36,
        scale: TextScale.TEXT_SCALE_FIXED, valign: alignment);
      await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Center(child: DrawText(box))));
      final frame = tester.getRect(find.byType(DrawText));
      final line = tester.getRect(find.text('35:00'));
      expect(line.height, lessThan(frame.height));
      expect(line.top - frame.top, closeTo((frame.height - line.height) * fraction, .01));
    }
  });
}
