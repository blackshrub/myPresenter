// docs/ui/adaptive.md: layout classes from window size and Windows text size, and the rule that the
// live controls (clears, strip, the program monitor) never need scrolling at the sizes the design lists.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/design/layout.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/show/air_pane.dart';
import 'package:mypresenter_ui/show/chrome.dart' show Mode, ModeTabs, SearchField;
import 'package:mypresenter_ui/show/playlist_pane.dart';
import 'package:mypresenter_ui/show/show_screen.dart';
import 'package:mypresenter_ui/show/slides_pane.dart' show LiveNextCue;
import 'package:mypresenter_ui/show/strip.dart';

import 'support.dart';

void main() {
  test('layout classes at the sizes in adaptive.md', () {
    String c(double w, double h, [double text = 1]) => LayoutClass.of(Size(w, h), text).toString();
    expect(c(1093, 566), 'compact, short'); // 1366x768 laptop at 125 %
    expect(c(1366, 720), 'standard, short'); // 1366x768 at 100 %
    expect(c(1536, 816), 'standard, short'); // 1920x1080 at 125 %
    expect(c(1920, 1032), 'wide'); // the church PC, maximized
    expect(c(1707, 912), 'wide, short'); // 27-inch 1440p at 150 %
    expect(c(2560, 1392), 'extraWide'); // 27-inch 1440p at 100 %, 4K at 150 %
    expect(c(1920, 1032, 1.5), 'standard, short'); // larger text gets the roomier layout
    expect(c(1920, 1032, 2), 'compact, short');
    expect(c(1599, 1032), 'standard');
    expect(c(1600, 950), 'wide');
    expect(c(1600, 949), 'wide, short');
  });

  testWidgets('The integrated title bar keeps both workspaces reachable beside the window buttons', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 61);
    show.onTelemetry(rundownTelemetry(slide: 1));
    core.sent.clear();
    for (final (lang, size, scale) in [
      ('id', const Size(1366, 768), 1.0),
      ('en', const Size(800, 600), 1.0),
      ('id', const Size(1024, 700), 1.5),
      ('en', const Size(1366, 900), 2.0),
    ]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpWidget(app(show, locale: Locale(lang)));
      await tester.pumpAndSettle();
      final tabs = find.byType(ModeTabs);
      expect(tester.getRect(tabs).left, greaterThanOrEqualTo(86));
      expect(tester.getRect(tabs).right, lessThan(tester.getRect(find.byType(SearchField)).left));
      for (final label in ['Live', 'Edit']) {
        final button = find.descendant(of: tabs, matching: find.bySemanticsLabel(label));
        expect(button, findsOneWidget);
        expect(tester.getSize(button).width, greaterThanOrEqualTo(40));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(40));
      }
      expect(tester.takeException(), isNull);
    }
    final tabs = find.byType(ModeTabs);
    for (final (label, mode) in [('Edit', Mode.edit), ('Live', Mode.live)]) {
      await tester.tap(find.descendant(of: tabs, matching: find.text(label)));
      await tester.pumpAndSettle();
      expect(tester.widget<ModeTabs>(tabs).mode, mode);
      expect(core.sent, isEmpty);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Month names follow the language, also after a switch', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1366, 768));
    final (show, _) = await loadedRundown(tester);
    String listed() => show.lib.value.allPlaylists.firstWhere((p) => p.id == 'r1').name;
    for (final (language, date) in const [('en', '13 Dec 2026'), ('id', '13 Des 2026'), ('en', '13 Dec 2026')]) {
      await tester.pumpWidget(app(show, locale: Locale(language)));
      await tester.pumpAndSettle();
      expect(find.textContaining(date), findsWidgets, reason: language);
      expect(listed(), 'Ibadah Minggu · $date');
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Music leaves Next the words of the next line and its key', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(1920, 768));
    final (show, core) = await loadedSunday(tester);
    core.protocolMinor = 78;
    show.viewed.value = sundayIndex('a');
    await tester.pumpWidget(app(show));
    final next = find.byType(LiveNextCue);
    for (final (width, key) in [(1200.0, false), (1280.0, false), (1366.0, true), (1536.0, true), (1680.0, true)]) {
      tester.view.physicalSize = Size(width, 768);
      for (final audio in [null, r'D:\Audio\Bapa Engkau Sungguh Baik (Instrumental Piano).mp3']) {
        show.onTelemetry(telemetry(slide: 2, item: sundayIndex('a'), audio: audio));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(find.descendant(of: next, matching: find.text('Baris tiga chorus')), findsOneWidget, reason: '$width $audio');
        expect(find.descendant(of: next, matching: find.byType(KeyCap)),
            // At 1366 the name of the sound takes the room of the key.
            key && (audio == null || width > 1366) ? findsOneWidget : findsNothing, reason: '$width $audio');
      }
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('A narrow Web workspace keeps the prepared slide, Next and Clear separate across resizes', (tester) async {
    await tester.runAsync(loadFonts);
    window(tester, const Size(800, 600));
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 33);
    show.onTelemetry(rundownTelemetry(slide: 1, audio: 'Piano.mp3'));
    final target = show.slideTarget(show.liveItem, 'a', 5);
    show.cue.value = target;
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(ShowScreen));
    final next = find.widgetWithText(MpButton, 'Lanjut');
    final clear = find.widgetWithText(MpButton, 'Kosongkan semua');
    final strip = find.byType(ServiceStrip);
    expect(find.descendant(of: strip, matching: find.textContaining('slide 6')), findsOneWidget);
    expect(tester.getRect(next).right, lessThan(tester.getRect(clear).left));
    expect(tester.getSize(next).height, greaterThanOrEqualTo(40));
    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(570, 129), const Offset(-200, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(Clears)).right, lessThanOrEqualTo(700));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(SearchField)));
    await tester.pump(const Duration(milliseconds: 560));
    final tip = tester.getRect(find.textContaining('Cari materi, menu, dan perintah'));
    expect(tip.left, greaterThan(0));
    expect(tip.right, lessThan(700));
    await mouse.removePointer();
    tester.view.physicalSize = const Size(800, 600);
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(ShowScreen)), same(state));
    expect(tester.getRect(next).right, lessThan(tester.getRect(clear).left));
    expect(find.descendant(of: strip, matching: find.textContaining('slide 6')), findsOneWidget);
    expect(show.cue.value, target);
    expect(core.sent, isEmpty);
    await tester.tap(next);
    await tester.pump();
    expect(core.sent, target.commands);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  // Every case of the adaptive.md table at 100 % text, and the church PC's window at larger text.
  const cases = [
    (Size(800, 600), 1.0),
    (Size(1093, 566), 1.0),
    (Size(1366, 720), 1.0),
    (Size(1536, 816), 1.0),
    (Size(1920, 1032), 1.0),
    (Size(1707, 912), 1.0),
    (Size(2560, 1392), 1.0),
    (Size(1024, 560), 1.0),
    (Size(1920, 1032), 1.25),
    (Size(1920, 1032), 1.5),
    (Size(1920, 1032), 2.0),
    (Size(2560, 1392), 1.5),
  ];

  for (final (size, text) in cases) {
    testWidgets('${size.width.toInt()} x ${size.height.toInt()} at ${(text * 100).toInt()} % text: live controls in view', (
      tester,
    ) async {
      window(tester, size, text: text);
      final (show, _) = await loaded(tester);
      show.onTelemetry(telemetry(slide: 2, item: 1, audio: r'D:\Audio\Piano 01.mp3'));
      await tester.pumpWidget(app(show));
      await tester.pump();

      expect(find.byType(RundownRail), findsOneWidget);
      expect(find.byType(ServiceStrip), findsOneWidget);

      final view = Offset.zero & size;
      void inView(Finder f, String what) {
        expect(f, findsWidgets, reason: what);
        final r = tester.getRect(f.first);
        expect(view.contains(r.topLeft) && view.contains(r.bottomRight - const Offset(1, 1)), isTrue, reason: '$what at $r');
      }

      inView(find.byType(Monitor), 'Layar jemaat');
      final readiness = find.byWidgetPredicate((w) => w is Pressable && (w.semanticLabel?.startsWith('Readiness.') ?? false));
      inView(readiness, 'Readiness');
      expect(tester.getSize(readiness).width, greaterThanOrEqualTo(24));
      inView(find.widgetWithText(MpButton, 'Clear all'), 'Clear all');
      for (final label in ['Audio: Walk-in: Piano 01', 'Message']) {
        inView(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == label), label);
      }
      inView(find.byKey(const ValueKey('stage-timer')), 'Stage timer');
      for (final label in ['Timer', 'Speaker name or sermon point']) {
        expect(find.descendant(of: find.byType(ServiceStrip), matching: find.text(label)), findsNothing);
      }
      inView(find.textContaining('Space · Next slide'), 'where keys go');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  }
}
