import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' hide Action, Element, Image;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart' hide group;
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/backgrounds/browser.dart';
import 'package:mypresenter_ui/backgrounds/catalog.dart';
import 'package:mypresenter_ui/backgrounds/maker.dart' show BackgroundMaker;
import 'package:mypresenter_ui/backgrounds/preview.dart' show BackgroundMotion;
import 'package:mypresenter_ui/backgrounds/recipe.dart';
import 'package:mypresenter_ui/backgrounds/search.dart';
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpTooltip, Pressable;
import 'package:mypresenter_ui/show/air_pane.dart' show Clears;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu;
import 'package:mypresenter_ui/show/chrome.dart' show ModeTabs;
import 'package:mypresenter_ui/show/slides_pane.dart' show LiveNextCue;
import 'package:mypresenter_ui/plan/plan.dart' show PlanController;
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/editors/look_editor.dart' show OutputColourWell, songBackgroundChoice;
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/show/media_preview.dart' show WithLibraryPoster;
import 'package:mypresenter_ui/platform/recovery.dart' show EditRecovery;
import 'package:mypresenter_ui/settings/setup.dart';
import 'package:mypresenter_ui/state/show.dart';
import 'package:mypresenter_ui/l10n/strings.dart' show S, lookupS;
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/design/icons.dart';

import 'support.dart';

Finder tile(int index) => gridSlides(index);

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  test('No text animation leaves the background, and the mood of a slide still wins', () {
    final off = TextMotion(entrance: Entrance.ENTRANCE_OFF);
    final defaults = LookInfo(lyricDefault: true, screens: [ScreenLookInfo(screenId: 'scr', design: ScreenDesign(motion: off))],
      directions: [SongDirection(scene: 'latar:sutra-senja')]);
    final look = LookInfo(directions: [SongDirection(screenId: 'scr', slideId: 'a1', profile: 6)],
      slideMotions: [SlideMotion(screenId: 'scr', slideId: 'a2', motion: off)]);
    for (final (slide, profile) in [('a1', 6), ('a2', 0)]) {
      final choice = songBackgroundChoice(look, defaults, 'scr', slide, 1);
      expect((choice.profile, choice.scene!.scene), (profile, 'latar:sutra-senja'));
    }
    look.directions.first.profile = 11;
    expect(songBackgroundChoice(look, null, 'scr', 'a1', 1), (profile: 0, scene: null));
  });

  test('A search finds a background by its season, its object and its colour', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final c = await BackgroundCatalog.load();
    final groups = backgroundGroups(lookupS(const Locale('id')), c, const []);
    List<String> found(String words) => [for (final g in searchBackgrounds(c, groups, words)) g.key];
    // The words of either language find it, whichever language the operator uses.
    for (final (words, group) in [('natal biru', 'natal'), ('lahir', 'natal'), ('domba', 'jumat-agung'), ('sukacita', 'paskah'), ('risen', 'paskah'),
        ('christmas', 'natal'), ('stained glass', 'natal'), ('kaca patri', 'natal'), ('lily', 'paskah'), ('dove', 'pentakosta'),
        ('pentecost', 'pentakosta'), ('gravir mahkota', 'kristus-raja'), ('thorns', 'rabu-abu')]) {
      expect(found(words), contains(group), reason: words);
    }
    expect(found('kapal selam'), isEmpty);
    // What the picture shows comes before what only belongs to the season.
    Iterable<String> keys(String find) => searchBackgrounds(c, groups, find).map((g) => g.key);
    expect(keys('mountain'), contains('alam'));
    expect(keys('unta'), isNot(contains('alam')), reason: 'not in "mountain"');
    // A search for line art finds every work that is drawn with lines, also those of a season.
    for (final find in ['line art', 'sketsa garis']) { expect(keys(find), containsAll(['sketsa-garis', 'paskah', 'natal', 'pentakosta']), reason: find); }
    final birth = searchBackgrounds(c, groups, 'kelahiran Yesus').firstWhere((g) => g.key == 'natal').items;
    String symbol(({String path, String name}) b) => ((c.ready[backgroundId(b.path)]!['recipe'] as Json)['art'] as Json?)?['symbol'] as String? ?? '';
    expect(symbol(birth.first), isIn(['palungan', 'bintang']));
    expect(symbol(birth.last), isNot(isIn(['palungan', 'bintang'])));
  });

  test('Every picture of the church year is a choice of its own, and its season opens the library', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final c = await BackgroundCatalog.load(), s = lookupS(const Locale('id'));
    for (final g in backgroundGroups(s, c, const [])) {
      final works = g.items.where((i) => (c.ready[backgroundId(i.path)]!['recipe'] as Json)['art'] != null);
      final sets = backgroundSets(s, c, g.items);
      expect([for (final i in works) if (!sets.any((set) => set.items.length == 1 && set.items.single == i)) i.name], isEmpty);
    }
    final first = firstReady(c, today: DateTime(2026, 12, 25));
    expect(first['group'], 'natal');
    // A booth from before 1.85 cannot draw them, so they are not offered there.
    bool art(String path) => (c.ready[backgroundId(path)]!['recipe'] as Json).art != null;
    final before = [for (final g in backgroundGroups(s, c, const [], art: false)) for (final i in g.items) i.path];
    expect(before, isNotEmpty);
    expect(before.where(art), isEmpty);
    expect((firstReady(c, art: false)['recipe'] as Json).art, isNull);
    expect((first['recipe'] as Json).art, isNotNull);
  });

  test('A picture of the church year keeps its symbol and colours in another style, and its variations stay valid', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final c = await BackgroundCatalog.load(), tools = Recipes(c, math.Random(7));
    final works = [for (final b in c.ready.values) if ((b['recipe'] as Json).art != null) complete(b['recipe'] as Json)];
    void valid(Json r) {
      final art = r.art!, style = c.artStyles[art['style']]!;
      expect(r.layers, isEmpty);
      expect(c.artSymbols.containsKey(art['symbol']), style['symbol'] == true, reason: '$art');
      expect((art['others'] as List).every(c.artSymbols.containsKey), isTrue);
      expect(tools.artColors(art), hasLength(3));
      expect(art['seed'], isA<int>());
      for (final (key, from, to) in [('size', 0, 1), ('light', 0, 1), ('from', -1, 1), ('calm', 0, 1), ('place', -1, 2), ('grain', 0, 1), ('kind', 0, 2), ('rise', -1, 1)]) {
        expect(art.number(key), inInclusiveRange(from, to), reason: '$key of $art');
      }
      if (tools.artKinds(art).isNotEmpty) expect(tools.artKind(art), isNotNull, reason: '$art');
    }
    for (final work in works) {
      valid(work);
      for (final d in [.05, .4, 1.0]) { valid(tools.vary(work, d)); }
      for (final style in c.artStyles.keys) {
        final next = copyOf(work), art = next.art!..remove('palette')..['colors'] = ['#101010', '#808080', '#f0f0f0']..['light'] = .8;
        final symbol = art['symbol'];
        tools.restyle(art, style, season: 'paskah');
        valid(next);
        expect(art['colors'], ['#101010', '#808080', '#f0f0f0']);
        expect(art['light'], .8);
        expect(art['symbol'] == '' || c.shows(style, art['symbol']), isTrue);
        expect((art['others'] as List).every((o) => c.shows(style, o)), isTrue, reason: '$art');
        if (symbol != '' && art['symbol'] != '' && c.shows(style, symbol)) expect(art['symbol'], symbol);
      }
    }
    // Through a style without a symbol, the one from before comes back.
    final art = copyOf(works.firstWhere((r) => r.art!['symbol'] == 'mahkota')).art!;
    tools..restyle(art, 'lilin')..restyle(art, 'kaca', symbol: 'mahkota');
    expect(art['symbol'], 'mahkota');
    // Around the lyrics only plants grow. The next style shows the symbol from before again.
    tools.restyle(art, 'tanaman', symbol: 'mahkota');
    expect(c.shows('tanaman', art['symbol']), isTrue);
    tools.restyle(art, 'relief', symbol: 'mahkota');
    expect(art['symbol'], 'mahkota');
    // A booth from before 1.90 gets nothing that it cannot draw.
    final old = c.knownTo(89);
    expect((old.artStyles.length, old.artSymbols.length, old.artPalettes.length, old.ready.length), (17, 30, 26, 204));
    expect(old.ready.values.every((b) => (b['recipe'] as Json).art == null || old.artStyles.containsKey((b['recipe'] as Json).art!['style'])), isTrue);
    expect(identical(c.knownTo(90), c), isTrue);
    // Each symbol has its own size and height, so that a wide flame is not cut off where a tall cross stood. What was set stays.
    final lines = copyOf(c.ready['jumat-agung-gravir-salib']!['recipe'] as Json).art!;
    expect((lines['symbol'], lines['size'], lines['rise']), ('salib', 1, .42));
    tools.resymbol(lines, 'api');
    expect(lines['size'], lessThan(.75));
    expect(lines['rise'], 0);
    tools.restyle(lines, 'batu');
    expect(lines['size'], lessThan(.75));
    expect(lines['rise'], 0);
    lines['size'] = .33;
    tools.resymbol(lines, 'salib');
    expect((lines['size'], lines['rise']), (.33, .42));
    // Every kind of a style has a picture.
    for (final style in c.artStyles.keys) { for (final kind in tools.artKinds({'style': style})) { expect(tools.kindWork(style, kind, ''), isNotNull, reason: '$style $kind'); } }
    // Most of them have other colours, and a few another style.
    final versions = [for (var i = 0; i < 200; i++) tools.vary(works.first, .4).art!];
    expect(versions.where((v) => v['palette'] != works.first.art!['palette']).length, greaterThan(100));
    expect(versions.where((v) => v['style'] != works.first.art!['style']).length, inInclusiveRange(5, 60));
    // A background with layers never turns into one of these.
    final layered = c.ready['sutra-senja']!['recipe'] as Json;
    for (var i = 0; i < 40; i++) { expect(tools.vary(complete(layered), 1).art, isNull); }
  });

  testWidgets('One tile holds the versions of an object, and one click on any of them chooses it', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 85;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: LookList(backgrounds: [BackgroundChoice(path: 'latar:12', name: 'Fajar', recipe: '{}')])) : null;
    final setup = SetupController(show);
    await setup.loadLooks();
    String? got;
    await tester.pumpWidget(WidgetsApp(color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: Overlay(initialEntries: [OverlayEntry(builder: (_) =>
        BackgroundBrowser(setup: setup, title: 'Background', onSelect: (v) => got = v, onClose: () {}))]))));
    for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    Finder set(String name) => find.byWidgetPredicate((w) => w is BackgroundSetTile && w.set.name == name);
    BackgroundTile large(Finder of) => tester.widget(find.descendant(of: of, matching: find.byType(BackgroundTile)));
    Finder small(Finder of) => find.descendant(of: of, matching: find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel != large(of).name
        && tester.widget<BackgroundSetTile>(of).set.items.any((v) => v.name == w.semanticLabel)));

    await tester.enterText(find.byType(EditableText), 'wedding');
    for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 100)); }
    final one = find.byWidgetPredicate((w) => w is BackgroundSetTile && w.set.items.length > 1).first;
    final first = large(one).name, second = tester.widget<Pressable>(small(one).first).semanticLabel!;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(small(one).first));
    await tester.pump();
    expect(large(one).name, second, reason: 'the large picture shows the version under the pointer');
    expect(got, isNull);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(large(one).name, first);
    await mouse.removePointer();
    await tester.tap(small(one).first);
    await tester.pump();
    final wanted = tester.widget<BackgroundSetTile>(one).set.items.firstWhere((v) => v.name == second).path;
    expect(got, wanted);

    // A group shows only its own, also straight after a search.
    Iterable<String> groups() => tester.widgetList<BackgroundSetTile>(find.byType(BackgroundSetTile)).map((w) =>
        BackgroundCatalog.now!.ready[backgroundId(w.set.items.first.path)]?['group'] as String? ?? '');
    Future<void> settle() async { for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
    await tester.tap(find.text('Easter').first);
    await settle();
    expect(groups().toSet(), {'paskah'});
    await tester.enterText(find.byType(EditableText), 'zzz');
    await settle();
    await tester.tap(find.text('Clear the search'));
    await settle();
    expect(groups().toSet(), {'paskah'});
    await tester.enterText(find.byType(EditableText), 'mountain');
    await settle();
    await tester.tap(find.text('All backgrounds'));
    await settle();
    expect(groups().toSet().length, greaterThan(1));

    // One that has no versions, such as a background of the church, shows no row of them.
    expect(small(set('Fajar').first), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await close(tester);
  });

  testWidgets('The maker leaves the running service in reach and asks once before it closes', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 85;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: LookList())
        : r.hasRenderBackground() ? Response(backgroundPicture: BackgroundPicture(pending: true)) : null;
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    Future<void> settle() async { for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
    Future<void> tap(Finder what) async { await tester.tap(what); await settle(); }
    Future<void> key(LogicalKeyboardKey k) async { await tester.sendKeyEvent(k); await settle(); }
    await settle();
    await key(LogicalKeyboardKey.f12);
    await tap(find.text('Library').first);
    await tap(find.text('Backgrounds').first);
    Finder tiles() => find.byType(BackgroundTile);
    String title() => tester.widget<Text>(find.descendant(of: find.byType(BackgroundBrowser), matching: find.byWidgetPredicate(
        (w) => w is Text && w.style == const MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: SizedBox()).subtitle)).last).data!;

    // The pointer only looks. The background that was clicked stays, with its buttons.
    final chosen = tester.widget<BackgroundTile>(tiles().at(1)).name, other = tester.widget<BackgroundTile>(tiles().at(2)).name;
    await tap(tiles().at(1));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(tiles().at(2)));
    await mouse.moveTo(tester.getCenter(tiles().at(2)) + const Offset(2, 0));
    await settle();
    expect(find.text('Preview: $other'), findsOneWidget);
    expect(title(), chosen);
    await mouse.removePointer();

    await tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Make a background'));
    expect(find.byType(BackgroundMaker), findsOneWidget);
    expect(find.byType(LiveNextCue).hitTestable(), findsOneWidget);
    final before = core.sent.length;
    await key(LogicalKeyboardKey.f8);
    expect(core.sent.length, before + 1, reason: 'the next slide');
    await key(LogicalKeyboardKey.f1);
    expect(core.sent.last.hasClear_8(), isTrue);

    // One with layers. A new one starts from a picture of the church year.
    await tester.enterText(find.descendant(of: find.byType(BackgroundMaker), matching: find.byType(EditableText)).last, 'wedding');
    await settle();
    await tap(find.descendant(of: find.byType(BackgroundMaker), matching: tiles()).first);
    // Undo brings back the layer and the choice of it.
    String layer() => tester.widget<Text>(find.textContaining(RegExp(r'^Layer \d of \d$'))).data!;
    final chosenLayer = layer();
    await tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Remove'));
    expect(layer(), isNot(chosenLayer));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(layer(), chosenLayer);
    await key(LogicalKeyboardKey.escape);
    expect(find.text('Keep editing'), findsOneWidget);
    final asked = core.sent.length;
    await key(LogicalKeyboardKey.f8);
    expect(core.sent.length, asked + 1, reason: 'the next slide, also while a question is open');
    await key(LogicalKeyboardKey.f1);
    expect(core.sent.last.hasClear_8(), isTrue);
    expect(find.text('Keep editing'), findsOneWidget, reason: 'the question waits for its own answer');
    await key(LogicalKeyboardKey.escape);
    expect(find.text('Keep editing'), findsNothing);
    expect(find.byType(BackgroundMaker), findsOneWidget);

    // The strip stays in reach under a question.
    await key(LogicalKeyboardKey.escape);
    await tap(find.text('Clear all'));
    expect(core.sent.length, asked + 3);
    expect(find.text('Keep editing'), findsOneWidget);
    // Its menu opens above the question, and Escape closes the menu first.
    await tap(find.descendant(of: find.byType(Clears), matching: find.byType(MpActionMenu)));
    expect(find.text('Black screen').hitTestable(), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(find.text('Black screen'), findsNothing);
    expect(find.text('Keep editing'), findsOneWidget);

    // F12 answers the safe way and goes to Live. The work waits there and is back with the next F12.
    final made = tester.widget<EditableText>(find.descendant(of: find.byType(BackgroundMaker), matching: find.byType(EditableText)).first).controller.text;
    await key(LogicalKeyboardKey.f12);
    expect(find.text('Keep editing'), findsNothing);
    expect(find.byType(BackgroundMaker), findsNothing, reason: 'Live is in view');
    expect(find.byType(BackgroundMaker, skipOffstage: false), findsOneWidget);
    final live = core.sent.length;
    await key(LogicalKeyboardKey.space);
    expect(core.sent.length, live + 1, reason: 'Live has its keys');
    await key(LogicalKeyboardKey.f12);
    expect(find.byType(BackgroundMaker), findsOneWidget);
    expect(find.text(made), findsWidgets);
    await tap(find.descendant(of: find.byType(BackgroundMaker), matching: find.descendant(of: find.byType(ModeTabs), matching: find.text('Edit'))).first);
    expect(find.byType(BackgroundMaker), findsOneWidget);
    await key(LogicalKeyboardKey.escape);
    expect(find.text('Keep editing'), findsOneWidget, reason: 'the maker has the keys again');
    await tap(find.text('Discard changes'));
    expect(find.byType(BackgroundMaker), findsNothing);
    await close(tester);
  });

  testWidgets('A picture of the church year has the same parts as every background: layers, filters, colors and the whole', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 90;
    core.answer = (r) => r.hasGetLooks() ? Response(looks: LookList())
        : r.hasRenderBackground() ? Response(backgroundPicture: BackgroundPicture(pending: true))
        : r.hasEditBackground() ? Response(looks: LookList(backgrounds: [BackgroundChoice(path: 'latar:own', name: r.editBackground.name, recipe: r.editBackground.recipe)])) : null;
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    Future<void> settle() async { for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
    Finder inMaker(Finder what) => find.descendant(of: find.byType(BackgroundMaker), matching: what);
    Future<void> tap(Finder what) async { await tester.ensureVisible(what); await tester.pump(); await tester.tap(what); await settle(); }
    Finder button(String label) => inMaker(find.byWidgetPredicate((w) => w is MpButton && w.label == label || w is Pressable && w.semanticLabel == label));
    Json recipe() => jsonDecode(tester.widget<BackgroundMotion>(inMaker(find.byType(BackgroundMotion))).recipe) as Json;
    await settle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f12);
    await settle();
    await tap(find.text('Library').first);
    await tap(find.text('Backgrounds').first);
    await tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Make a background'));
    final work = recipe().art!;
    // The style, the symbol and the light are of the picture itself.
    for (final part in ['Layers', 'Filters', 'Colors', 'Whole background']) { expect(inMaker(find.text(part)), findsWidgets, reason: part); }
    expect(inMaker(find.text('Style')), findsOneWidget);
    expect([recipe()['glow'], recipe()['edge'], recipe()['grain']], [0, 0, 0], reason: 'nothing over it changes how it looks');

    await tap(button('Add a layer'));
    await tester.enterText(inMaker(find.byType(EditableText)).last, 'silk');
    await settle();
    await tap(inMaker(find.byType(BackgroundTile)).first);
    expect(recipe().layers, hasLength(1));
    expect(recipe().layers.first['blend'], isNot(0), reason: 'the picture stays in sight');
    expect(recipe().art, work);
    expect(find.text('Layer 2 of 2'), findsOneWidget, reason: 'the picture counts as a layer');

    await tap(button('Add a filter'));
    await tap(inMaker(find.byType(BackgroundTile)).first);
    expect(recipe().filters, hasLength(1));
    expect(recipe().art, work);

    // The colors of the picture are where every background has them.
    await tap(inMaker(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Colors. Opens'))));
    expect(find.text('Background colors'), findsOneWidget);
    expect(find.text('Palettes'), findsOneWidget);
    await tap(inMaker(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Light, motion. Opens'))));
    for (final name in ['Glow', 'Brightness', 'Fine grain', 'Shade behind the lyrics', 'Colors in chorus']) { expect(inMaker(find.textContaining(name)), findsWidgets, reason: name); }

    // The picture itself can go too. What lies over it keeps its colors.
    final colours = Recipes(await tester.runAsync(BackgroundCatalog.load) as BackgroundCatalog).colors(recipe());
    await tap(inMaker(find.byWidgetPredicate((w) => w is MpTooltip && w.message.contains('Opens the settings of this picture'))));
    await tap(button('Remove'));
    expect(recipe().art, isNull);
    expect(recipe()['colors'], colours);
    expect(recipe().layers, hasLength(1));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle();
    expect(recipe().art, work);
    await tester.pumpWidget(const SizedBox());
    await close(tester);
  });

  testWidgets('Work in the maker comes back after the app closed, and Ctrl+Z takes back a saved change', (tester) async {
    window(tester, const Size(1920, 1032));
    final recipe = jsonEncode((await BackgroundCatalog.load()).ready['cincinnyata-gelap-elegan']!['recipe']);
    final sent = <EditBackground>[];
    var disk = '';
    Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && w.label == label);
    Future<void> settle() async { for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
    Future<void> tap(Finder what) async { await tester.tap(what); await settle(); }
    Future<void> key(LogicalKeyboardKey k) async { await tester.sendKeyEvent(k); await settle(); }
    String layer() => tester.widget<Text>(find.textContaining(RegExp(r'^Layer \d of \d$'))).data!;
    Future<void> open() async {
      final core = FakeCore()..protocolMinor = 85;
      core.answer = (r) {
        if (r.hasEditBackground()) sent.add(r.editBackground);
        return r.hasGetLooks() ? Response(looks: LookList(backgrounds: [BackgroundChoice(path: 'latar:12', name: 'Fajar', recipe: recipe)]))
            : r.hasEditBackground() ? Response(done: Done(id: '12'))
            : r.hasRenderBackground() ? Response(backgroundPicture: BackgroundPicture(pending: true)) : null;
      };
      await tester.pumpWidget(app(ShowController(core, recovery: EditRecovery((v) => disk = v, initial: disk))
        ..onSnapshot(sundayRundownSnapshot())..onTelemetry(rundownTelemetry(slide: 0))));
      await settle();
      await key(LogicalKeyboardKey.f12);
    }
    await open();
    await tap(find.text('Library').first);
    await tap(find.text('Backgrounds').first);
    await tap(find.descendant(of: find.byType(BackgroundTile), matching: find.text('Fajar')).first);
    await tap(button('Edit').first);
    final whole = layer();
    await tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Remove'));
    final less = layer();
    expect(less, isNot(whole));
    await close(tester);

    await open();
    expect(find.byType(BackgroundMaker), findsOneWidget);
    expect(layer().split(' of ').last, less.split(' of ').last);
    expect(sent, isEmpty, reason: 'nothing is saved by itself');
    await tap(button('Save'));
    expect((sent.last.id, sent.last.name), ('12', 'Fajar'));
    expect(sent.last.recipe, isNot(recipe));
    await key(LogicalKeyboardKey.escape);
    expect(find.byType(BackgroundMaker), findsNothing);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await key(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(sent, hasLength(2));
    expect((jsonDecode(sent.last.recipe)['layers'] as List).length, (jsonDecode(recipe)['layers'] as List).length);
    await close(tester);

    // Nothing is left to bring back.
    await open();
    expect(find.byType(BackgroundMaker), findsNothing);
    await close(tester);
  });

  testWidgets('A picture of the church year changes by style, symbol and colour, is saved as it looks, and opens again the same', (tester) async {
    window(tester, const Size(1920, 1032));
    final c = await BackgroundCatalog.load();
    final (show, core) = await loaded(tester);
    core.protocolMinor = 90;
    var hard = false, ready = false;
    final sent = <EditBackground>[], drawn = <Json>[];
    core.answer = (r) {
      if (r.hasRenderBackground() && r.renderBackground.session.isNotEmpty) drawn.add(jsonDecode(r.renderBackground.recipe) as Json);
      if (r.hasEditBackground()) sent.add(r.editBackground);
      return r.hasGetLooks() ? Response(looks: LookList(backgrounds: [for (final e in sent.take(1)) BackgroundChoice(path: 'latar:12', name: e.name, recipe: sent.last.recipe)]))
          : r.hasEditBackground() ? Response(done: Done(id: '12'))
          : r.hasRenderBackground() ? Response(backgroundPicture: BackgroundPicture(pending: !ready, hardToRead: hard)) : null;
    };
    final setup = SetupController(show);
    await setup.loadLooks();
    var open = 0;
    Future<void> settle() async { for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
    Future<void> start(String path) async {
      await tester.pumpWidget(WidgetsApp(key: ValueKey(open++), color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
        localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
        builder: (_, _) => MpTheme(textScale: 1, reducedMotion: false, highContrast: false, child: Overlay(initialEntries: [OverlayEntry(builder: (_) =>
          BackgroundMaker(setup: setup, catalog: c, path: path, onSaved: (_, _) {}, onClose: () {}))]))));
      await settle();
    }
    Finder choice(String name) => find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == name);
    // The row under the preview can name the same thing. The panel comes after it.
    bool on(String name) => tester.widget<Pressable>(choice(name).last).selected == true;
    Future<void> press(Finder what) async { await tester.ensureVisible(what); await tester.pump(); await tester.tap(what); await settle(); }
    Future<void> tap(String name) => press(choice(name).last);
    // The parts under the preview, by what their tooltip says.
    Future<void> part(String tip) => press(find.byWidgetPredicate((w) => w is MpTooltip && w.message.contains(tip)));
    const work = 'Opens the settings of this picture', colours = 'Opens the colors', whole = 'Opens the settings for the whole';
    Finder slider(String name) => find.byWidgetPredicate((w) => w is Semantics && w.properties.slider == true && w.properties.label == name);
    Future<void> undo() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle();
    }
    String name() => tester.widget<EditableText>(find.byType(EditableText).first).controller.text;
    Json art() => drawn.last.art!;

    await start('latar:kristus-raja-mahkota');
    for (final v in [...c.artStyles.values, ...c.artSymbols.values]) { expect(choice((v['name'] as List)[1] as String), findsWidgets); }
    await part(colours);
    for (final v in c.artPalettes.values) { expect(choice((v['name'] as List)[1] as String), findsWidgets); }
    await part(work);
    final first = copyOf(art()), called = name();
    expect(on('Crown'), isTrue);
    // Each of these is heard by itself, not as one long name.
    final heard = tester.ensureSemantics();
    await settle();
    for (final part in ['Not saved yet', 'Style', 'Symbol']) { expect(find.semantics.byLabel(part), findsOne, reason: part); }
    heard.dispose();

    // Resting on a style only shows it.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(choice('Ribbed glass')));
    await settle();
    expect(find.text('Preview: Ribbed glass'), findsOneWidget);
    expect(art()['style'], 'kaca');
    await mouse.moveTo(Offset.zero);
    await settle();
    expect(art(), first);
    await mouse.removePointer();

    await tap('Ribbed glass');
    expect((art()['style'], art()['symbol'], art()['palette']), ('kaca', 'mahkota', first['palette']));
    expect(name(), 'Crown, ribbed glass');
    await tap('Slanted');
    expect(art()['kind'], 1);
    await tap('Dove');
    expect(name(), 'Dove, ribbed glass');
    await part(colours);
    await tap('Teal');
    expect((art()['symbol'], art()['palette']), ('merpati', 'toska'));
    await part(work);
    // A style without a symbol has no symbols to choose, and the dove is back after it.
    await tap('Sea of candles');
    expect(choice('Dove'), findsNothing);
    expect((art()['symbol'], art()['palette']), ('', 'toska'));
    await tap('Stained glass');
    expect((art()['symbol'], art()['palette']), ('merpati', 'toska'));

    // Own colours start from the palette and leave it when one changes. Undo brings the palette back.
    await part(colours);
    expect(find.text('Base'), findsOneWidget);
    final wells = find.byType(OutputColourWell);
    expect(wells, findsNWidgets(3));
    tester.widget<OutputColourWell>(wells.at(1)).onChanged!(const [1, 0, 0, 1]);
    await settle();
    expect(art()['colors'], [(c.artPalettes['toska']!['colors'] as List)[0], '#ff0000', (c.artPalettes['toska']!['colors'] as List)[2]]);
    expect(on('Teal'), isFalse);
    await undo();
    expect(art()['colors'], isNull);
    expect(on('Teal'), isTrue);
    await part(work);

    // The booth measures the words on the picture. One press makes them clear, and undo works on it too.
    expect(find.text('Lyrics are hard to read'), findsNothing);
    final shade = art().number('calm');
    hard = ready = true;
    await settle();
    expect(find.text('Lyrics are hard to read'), findsOneWidget);
    await tester.tap(find.text('Make lyrics clear'));
    await settle();
    expect(art().number('calm'), greaterThan(shade));
    hard = false;
    await settle();
    expect(find.text('Lyrics are hard to read'), findsNothing);
    await undo();
    expect(art().number('calm'), shade);

    // The settings that this style has. The ones of the whole are where every background has them.
    for (final (label, key) in [('Brightness', 'light'), ('Symbol size', 'size'), ('Variety of colors', 'place')]) {
      final before = art().number(key);
      await tester.ensureVisible(slider(label));
      await tester.tapAt(tester.getTopLeft(slider(label)) + const Offset(20, 10));
      await settle();
      expect(art().number(key), lessThan(before), reason: label);
    }
    for (final (label, key) in [('Where the light comes from', 'from'), ('Shade behind the lyrics', 'calm'), ('Fine grain', 'grain')]) {
      if (key == 'calm') await part(whole);
      await tester.ensureVisible(slider(label));
      await tester.pump();
      await tester.tapAt(tester.getTopRight(slider(label)) + const Offset(-8, 10));
      await settle();
      expect(art().number(key), 1, reason: label);
    }
    for (final (label, key) in [('Speed', 'speed'), ('More in chorus', 'chorus'), ('More in bridge', 'bridge')]) {
      await tester.ensureVisible(slider(label));
      await tester.pump();
      await tester.tapAt(tester.getTopLeft(slider(label)) + const Offset(8, 10));
      await settle();
      expect(drawn.last.number(key), 0, reason: label);
    }

    // What is saved is what the preview shows, and it opens the same.
    final made = drawn.last;
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Save'));
    await settle();
    expect(sent.single.id, isEmpty);
    expect(jsonDecode(sent.single.recipe), made);
    expect(made.layers, isEmpty);
    await setup.loadLooks();
    drawn.clear();
    await start('latar:12');
    expect(drawn.last, made);
    expect((on('Stained glass'), on('Dove'), on('Round window')), (true, true, true));
    await part(colours);
    expect(on('Teal'), isTrue);
    await part(work);
    await tap('Three windows');
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Save'));
    await settle();
    expect((sent.last.id, sent.last.name), ('12', sent.first.name), reason: 'the name that was saved stays');
    expect((jsonDecode(sent.last.recipe) as Json).art!['kind'], 0);

    // From here to one with layers and back again.
    await start('latar:kristus-raja-mahkota');
    expect(name(), called);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Start from another background'));
    await settle();
    await tester.enterText(find.byType(EditableText).last, 'dusk silk');
    await settle();
    await tester.tap(find.byType(BackgroundTile).first);
    await settle();
    expect(find.text('Layers'), findsOneWidget);
    expect(choice('Crown'), findsNothing);
    await undo();
    expect(on('Crown'), isTrue);
    await tester.pumpWidget(const SizedBox());
    await close(tester);
  });

  testWidgets('A deleted background comes back with Ctrl+Z after the message is gone, one on a screen stays', (tester) async {
    final (show, core) = await loaded(tester);
    final asked = <EditBackground>[];
    var live = true;
    core.answer = (r) {
      if (!r.hasEditBackground()) return null;
      asked.add(r.editBackground);
      if (live) throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'DELETE_ON_AIR');
      return Response(done: Done());
    };
    final s = lookupS(const Locale('en')), setup = SetupController(show), plan = PlanController(show);
    final own = BackgroundChoice(path: 'latar:12', name: 'Fajar', recipe: '{}');
    expect(await deleteBackground(s, setup, own), isFalse);
    expect(show.note.value, isNull);
    expect(show.libraryUndo, isEmpty);
    live = false;
    expect(await deleteBackground(s, setup, own), isTrue);
    expect(show.note.value?.arg, s.bgDeleted('Fajar'));
    show.note.value = null;
    // The rundown does not take back what only the library shows.
    await plan.undoEdit();
    expect(asked.last.delete, isTrue);
    show.note.value = null;
    await plan.undoEdit(restoreCard: false, library: true);
    expect((asked.last.id, asked.last.name, asked.last.delete), ('12', 'Fajar', false));
    expect(show.libraryUndo, isEmpty);

    // Songs of the open rundown use it: it asks first and names them.
    final overlay = GlobalKey<OverlayState>();
    await tester.pumpWidget(WidgetsApp(color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
      localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
      builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false,
        child: Overlay(key: overlay, initialEntries: [OverlayEntry(builder: (_) => const SizedBox())]))));
    await tester.pump();
    final count = asked.length;
    for (final (answer, sent) in [('Cancel', 0), ('Delete', 1)]) {
      final done = deleteBackground(s, setup, own, overlay: overlay.currentState, songs: ['Kau Rajaku', 'Kau Rajaku', 'Hosana']);
      await tester.pump();
      expect(find.textContaining('Kau Rajaku, Hosana'), findsOneWidget);
      await tester.tap(find.text(answer));
      await tester.pump();
      expect(await done, isTrue);
      expect(asked.length, count + sent);
    }
    plan.dispose();
    await close(tester);
  });

  testWidgets('An older booth offers only the backgrounds it knows', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    core.answer = (r) => !r.hasGetLooks() ? null
        : Response(looks: LookList(backgrounds: [BackgroundChoice(path: 'backgrounds/Biru.png', name: 'Biru')]));
    for (final minor in [83, 84, 85]) {
      core.protocolMinor = minor;
      final setup = SetupController(show);
      await tester.pumpWidget(WidgetsApp(key: ValueKey(minor),
        color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
        localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
        builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: Overlay(initialEntries: [
          OverlayEntry(builder: (_) => BackgroundBrowser(setup: setup, title: 'Background', onSelect: (_) {}, onClose: () {})),
        ])),
      ));
      for (var i = 0; i < 8; i++) { await tester.pump(const Duration(milliseconds: 100)); }
      expect(find.text('Biru'), findsWidgets);
      for (final (name, since) in [('Make a background', 84), ('Light', 84), ('Easter', 85)]) {
        expect(find.text(name), minor >= since ? findsWidgets : findsNothing, reason: '$name in 1.$minor');
      }
    }
    await close(tester);
  });

  testWidgets('Live shares one song plan and shows the Screen scene for each occurrence without playing it', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, core) = await loaded(tester);
    core.protocolMinor = 81;
    final plans = <SongPlanRequest>[];
    final posters = <String>[];
    core.answer = (r) {
      if (r.hasGetLooks()) {
        return Response(looks: LookList(looks: [
          LookInfo(name: 'Lirik', directions: [
            SongDirection(screenId: 'scr', slideId: 'a2', scene: 'latar:kenaikan-lautan-awan'),
            SongDirection(screenId: 'scr', slideId: 'a3', occurrence: 2, scene: 'latar:kristus-raja-mahkota'),
            SongDirection(screenId: 'bc', scene: 'latar:sutra-senja'),
            SongDirection(screenId: 'bg', scene: 'latar:api-roh'),
          ]),
        ]));
      }
      if (r.hasMediaPoster()) posters.add(r.mediaPoster.path);
      if (!r.hasRenderOutput() || !r.renderOutput.hasPlan()) return null;
      final plan = r.renderOutput.plan;
      plans.add(plan);
      return Response(outputPicture: OutputPicture(cues: [
        for (final (i, page) in plan.pages.indexed)
          SongCue(scene: i < 2 ? 'latar:jumat-agung-salib-di-tirai' : 'latar:air-hidup', energy: page.text.isEmpty ? 0 : .7),
      ]));
    };
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    expect(plans.single.hasPage(), isFalse);
    expect(plans.single.pages, hasLength(9));
    expect(plans.single.pages[5].text, isEmpty);
    void scene(int i, String name) => expect(find.descendant(of: tile(i),
        matching: find.image(AssetImage('assets/backgrounds/ready/$name.webp'))), findsOneWidget);
    scene(0, 'jumat-agung-salib-di-tirai');
    scene(1, 'kenaikan-lautan-awan');
    scene(2, 'air-hidup');
    scene(6, 'kristus-raja-mahkota');
    expect(tester.widget<SlideTile>(tile(0)).tally, Tally.live);
    expect(tester.widget<SlideTile>(tile(1)).tally, Tally.next);
    expect(core.sent, isEmpty);
    await tester.tap(tile(1));
    await tester.pump();
    expect(core.sent, hasLength(1));
    // The booth names the background of the slide. The tile keeps the picture that it already shows.
    show.onTelemetry(telemetry(slide: 1, item: 1, background: 'latar:kenaikan-lautan-awan'));
    await tester.pumpAndSettle();
    // A built-in background holds no lettering, so the slide on air needs no dark box behind its words.
    expect(find.byWidgetPredicate((w) => w is DecoratedBox && w.decoration is BoxDecoration &&
        ((w.decoration as BoxDecoration).boxShadow?.any((x) => x.color == const Color(0xe6000000)) ?? false)), findsNothing);
    scene(1, 'kenaikan-lautan-awan');
    // Another file replaces it only when its picture is ready.
    show.onTelemetry(telemetry(slide: 1, item: 1, background: '/imports/operator.mp4'));
    await tester.pump();
    scene(1, 'kenaikan-lautan-awan');
    expect(posters, ['/imports/operator.mp4']);
    await tester.pumpAndSettle();
    expect(tester.widget<SlideTile>(tile(1)).tally, Tally.live);
    expect(plans, hasLength(1));
    await close(tester);
  });

  testWidgets('Bible reading uses the Screen file over shared media and keeps every verse readable', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    final files = <String>[];
    core.protocolMinor = 81;
    core.answer = (r) {
      if (r.hasGetLooks()) {
        return Response(looks: LookList(looks: [LookInfo(id: 'mypresenter-preset-Ayat', name: 'Ayat', screens: [
          for (final id in ['bg', 'scr', 'bc'])
            ScreenLookInfo(screenId: id, background: true, design: ScreenDesign(backgroundPath: '$id.mp4')),
        ])]));
      }
      if (!r.hasMediaPoster()) return null;
      expect(r.mediaPoster.motion, isFalse);
      files.add(r.mediaPoster.path);
      return Response(mediaPoster: MediaPoster(jpeg: bytes));
    };
    show.onTelemetry(telemetry(id: 'r', slide: 0, item: 4, look: 'Ayat', background: 'shared.jpg'));
    await tester.pumpWidget(app(show));
    await tester.runAsync(() => precacheImage(MemoryImage(bytes), tester.element(find.byType(Overlay).first)));
    await tester.pumpAndSettle();
    expect(files, ['scr.mp4']);
    for (final (i, verse) in ['Ayat satu', 'Ayat dua', 'Ayat tiga'].indexed) {
      expect(find.descendant(of: tile(i), matching: find.text(verse)), findsOneWidget);
      expect(find.descendant(of: tile(i), matching: find.byType(RawImage)), findsOneWidget);
    }
    expect(core.sent, isEmpty);
    await close(tester);
  });

  testWidgets('Non-song slides carry the file until Clear, preserve colors and recover after reconnect', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await loaded(tester);
    final bytes = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    core.protocolMinor = 81;
    final slides = [
      slide('i', '', actions: [Action(media: MediaAction(path: 'opening.jpg'))]),
      slide('ii', 'Welcome'),
      slide('iii', 'Message', actions: [Action(clear_5: 'background')]),
      slide('iv', 'Closing')..background.addAll([.5, .25, .75, 1]),
    ];
    final doc = Presentation(id: 'extra', name: 'Announcements', library: 'Liturgi',
        groups: [group('group', 'Opening', slides)]);
    var files = 0;
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: LookList());
      if (r.hasGetPresentation() && r.getPresentation.id == doc.id) {
        return Response(presentation: PresentationDoc(presentation: doc));
      }
      if (!r.hasMediaPoster()) return null;
      expect(r.mediaPoster.path, 'opening.jpg');
      return ++files == 1 ? Response(done: Done()) : Response(mediaPoster: MediaPoster(jpeg: bytes));
    };
    show.onTelemetry(telemetry(slide: 0, item: 1));
    await tester.pumpWidget(app(show));
    await tester.runAsync(() => precacheImage(MemoryImage(bytes), tester.element(find.byType(Overlay).first)));
    await show.openPresentation(doc.id);
    await tester.pumpAndSettle();
    expect(files, 1);
    final icon = find.descendant(of: tile(0), matching: find.byWidgetPredicate((w) => w is MpIcon && w.icon == MpIcons.doc));
    expect(icon, findsOneWidget);
    final shade = find.byWidgetPredicate((w) => w is ColoredBox && w.color == const Color(0x99000000));
    expect(find.descendant(of: tile(1), matching: shade), findsNothing);
    core.link.value = Link.lost;
    await tester.pump();
    core.link.value = Link.ok;
    await tester.pumpAndSettle();
    expect(files, 2);
    expect(icon, findsNothing);
    for (final i in [0, 1]) {
      expect(find.descendant(of: tile(i), matching: find.byType(RawImage)), findsOneWidget);
    }
    expect(find.descendant(of: tile(1), matching: shade), findsOneWidget);
    expect(find.descendant(of: tile(2), matching: shade), findsNothing);
    expect(find.descendant(of: tile(3), matching: find.byWidgetPredicate((w) =>
        w is ColoredBox && w.color == Color.from(alpha: 1, red: .5, green: .25, blue: .75))), findsOneWidget);
    await close(tester);
  });

  testWidgets('The active card follows the visible segment layer, even before plan changes go live', (tester) async {
    window(tester, const Size(1366, 768));
    final snapshot = sundayRundownSnapshot();
    snapshot.rundowns.first.segments[2].media = SegmentMedia(backgroundPath: 'planned.jpg');
    final core = FakeCore()..protocolMinor = 81;
    final show = ShowController(core)..onSnapshot(snapshot);
    final files = <String>[];
    core.answer = (r) {
      if (r.hasGetLooks()) return Response(looks: LookList());
      if (r.hasMediaPoster()) files.add(r.mediaPoster.path);
      return null;
    };
    void toggle(bool visible) => show.onTelemetry(rundownTelemetry(id: 'r', slide: 0, item: 'i4')
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'i4', backgroundVisible: visible,
          media: SegmentMedia(backgroundPath: 'live.jpg')));
    toggle(false);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    expect(tile(0), findsOneWidget);
    expect(files, isEmpty);
    toggle(true);
    await tester.pumpAndSettle();
    expect(files, ['live.jpg']);
    expect(find.descendant(of: find.byType(SlideTile), matching: find.byType(WithLibraryPoster)), findsNWidgets(3));
    toggle(false);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(SlideTile), matching: find.byType(WithLibraryPoster)), findsNothing);
    await close(tester);
  });
}
