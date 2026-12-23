// The font picker of every editor: the fonts myPresenter brings and the fonts of the booth computer in
// two tabs, each row with a sample of the text that the booth draws.
import 'dart:convert';

import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/design/theme.dart' show MpColor, MpTheme;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpDisclosureRow, MpTextField;
import 'package:mypresenter_ui/editors/font_picker.dart' show FontPicker;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/l10n/strings.dart' show S;

import 'editors_fixture.dart';
import 'editors_test.dart' show done, editorsLoaded, press, settle, toScreens;
import 'support.dart';

// One grey pixel: what the booth sends is a grey and alpha PNG.
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// A 1.77 booth: its own fonts in groups, the library's fonts marked, and samples for each font.
class _FontsCore extends EditorsCore {
  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetUsage()) {
      requests.add(r);
      final usage = editorUsage();
      for (final f in usage.fonts) {
        f.used = f.name == 'HelveticaNeue' || f.name == 'OpenSans-Bold';
      }
      usage.fonts.addAll([
        for (final (name, group) in [('Montserrat', FontGroup.FONT_GROUP_LYRICS), ('Noto Sans', FontGroup.FONT_GROUP_LYRICS),
            ('Oswald', FontGroup.FONT_GROUP_TITLES), ('Lora', FontGroup.FONT_GROUP_VERSES)])
          FontInfo(name: name, installed: true, group: group),
      ]);
      return Response(usage: usage);
    }
    if (r.hasFontSamples()) {
      requests.add(r);
      return Response(fontSamples: FontSamplePictures(samples: [
        for (final f in r.fontSamples.fonts) FontSamplePicture(font: f, png: _png),
      ]));
    }
    return super.request(r, timeout: timeout);
  }
}

/// The operator's trip through the font picker of a lyric style; returns what reached the booth.
Future<List<Request>> fontPicker(WidgetTester tester) async {
  window(tester, const Size(1366, 768));
  final (show, core) = await editorsLoaded(tester, core: _FontsCore());
  core.protocolMinor = 77;
  await tester.pumpWidget(app(show));
  await settle(tester);
  await toScreens(tester);
  Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
  Finder menu() => find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith('Font: ') == true);
  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f.first);
    await settle(tester);
    await tester.tap(f.first);
    await settle(tester);
  }
  Future<void> search(String text) async {
    final input = find.byWidgetPredicate((w) => w is MpTextField && w.name == 'Search fonts');
    await tester.enterText(find.descendant(of: input, matching: find.byType(EditableText)), text);
    await settle(tester);
  }
  RenderOutput draft() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
      .singleWhere((w) => w.request?.width == 1280).request!;
  // The lyric style's font, or the font of the template's text when the screen has no lyric style.
  String font() {
    final row = draft().preset.look.screens.firstWhere((r) => r.screenId == draft().screenId);
    return [row.design.lyricMain.font, for (final e in row.template.elements) if (e.hasText()) e.text.font].join(' | ');
  }
  List<FontSamples> samples() => [for (final r in core.requests) if (r.hasFontSamples()) r.fontSamples];

  await tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
  for (final style in ['Bold', 'Italic']) {
    if (!tester.widget<MpButton>(button(style).first).selected) await tap(button(style));
  }
  final before = font();
  await tap(menu());
  expect(find.text('myPresenter fonts'), findsOneWidget);
  expect(find.text('On this computer'), findsOneWidget);
  // The library's fonts are on top of myPresenter's, and a font this booth lacks stays in view, marked.
  for (final heading in ['Used in your library', 'Used, not on this computer', 'Lyrics']) {
    expect(find.text(heading), findsOneWidget);
  }
  // The booth draws the visible rows in the chosen style. Missing fonts need no sample.
  final asked = samples().expand((s) => s.fonts).toSet();
  expect(asked, containsAll(['Montserrat', 'OpenSans-Bold']));
  expect(asked, isNot(contains('HelveticaNeue')));
  expect(samples().first, isA<FontSamples>()
      .having((s) => s.bold && s.italic, 'bold italic', isTrue)
      .having((s) => s.height, 'height', 28)
      .having((s) => s.maxWidth, 'width', 320)
      .having((s) => s.text, 'text', isNotEmpty));

  // Arrows preview on the screen; Escape restores the font.
  await press(tester, LogicalKeyboardKey.arrowDown);
  await settle(tester);
  expect(font(), isNot(before));
  await press(tester, LogicalKeyboardKey.escape);
  await settle(tester);
  expect(find.text('On this computer'), findsNothing);
  expect(font(), before);

  // The computer's fonts are one Ctrl+Tab away. A tab alone changes no preview.
  await tap(menu());
  await press(tester, LogicalKeyboardKey.tab, ctrl: true);
  await settle(tester);
  expect(find.text('Segoe UI Variable Display'), findsOneWidget);
  expect(find.text('Lyrics'), findsNothing);
  expect(font(), before);
  // A search finds a font in either tab.
  await search('zzz');
  expect(find.textContaining('No results for'), findsOneWidget);
  await search('oswa');
  expect(find.text('myPresenter fonts (1)'), findsOneWidget, reason: 'the search moves to the tab with a match');
  expect(find.text('On this computer (0)'), findsOneWidget);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await settle(tester);
  expect(find.text('On this computer (0)'), findsNothing);
  expect(font(), contains('Oswald'));
  expect(menu(), findsOneWidget);
  expect(tester.widget<MpButton>(menu()).semanticLabel, 'Font: Oswald');
  await tap(button('Save preset'));
  final requests = List<Request>.of(core.requests);
  await done(tester);
  return requests;
}

void main() {
  setUpAll(loadFonts);
  testWidgets('Font picker: two tabs, booth samples, preview, search across tabs and the save', (tester) async {
    final requests = await fontPicker(tester);
    final saved = requests.lastWhere((r) => r.hasEditDisplayPreset()).editDisplayPreset.preset.look;
    expect(saved.screens.expand((r) => [r.design.lyricMain.font, for (final e in r.template.elements) e.text.font]), contains('Oswald'));
  });

  testWidgets('Each family is one row, and a name written another way is the listed font', (tester) async {
    final core = _FontsCore()..protocolMinor = 77;
    final chosen = <String>[];
    await tester.pumpWidget(WidgetsApp(
      color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: Overlay(initialEntries: [
        OverlayEntry(builder: (_) => Center(child: SizedBox(width: 300, child: FontPicker(
          core: core, selected: 'Gill Sans MT', onSelect: chosen.add,
          fonts: [FontInfo(name: 'GillSansMT', used: true), FontInfo(name: 'Arial-BoldMT', used: true, installed: true),
            FontInfo(name: 'Arial Bold', used: true, installed: true), FontInfo(name: 'ArialMT', used: true, installed: true),
            FontInfo(name: 'Lora', installed: true, group: FontGroup.FONT_GROUP_VERSES)],
        )))),
      ])),
    ));
    final menu = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith('Font: ') == true);
    expect(tester.widget<MpButton>(menu), isA<MpButton>()
        .having((b) => b.label, 'label', 'Gill Sans MT')
        .having((b) => b.semanticLabel, 'name', 'Font: Gill Sans MT (missing)')
        .having((b) => b.icon, 'icon', isNotNull));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Gill Sans MT'), findsNWidgets(2), reason: 'the button and one row');
    expect(find.text('Used, not on this computer'), findsOneWidget);
    expect(find.text('Arial'), findsOneWidget, reason: 'one row per family: B and I give the style');
    expect(find.text('Arial MT'), findsNothing, reason: 'a PostScript name is the same family');
    await tester.tap(find.text('Gill Sans MT').last);
    await tester.pumpAndSettle();
    expect(chosen, ['Gill Sans MT']);
  });

  testWidgets('An older booth keeps one list of font names', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await editorsLoaded(tester, core: _FontsCore());
    core.protocolMinor = 76;
    await tester.pumpWidget(app(show));
    await settle(tester);
    await toScreens(tester);
    await tester.tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
    await settle(tester);
    final menu = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel?.startsWith('Font: ') == true);
    await tester.ensureVisible(menu);
    await settle(tester);
    await tester.tap(menu);
    await settle(tester);
    expect(find.text('On this computer'), findsNothing);
    expect(core.requests.where((r) => r.hasFontSamples()), isEmpty);
    await done(tester);
  });
}
