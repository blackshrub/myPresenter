import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/design/logo.dart';
import 'package:mypresenter_ui/design/theme.dart';

import '../tool/gen_brand.dart' as gen;

Widget themed(Widget child, {bool reduced = false}) => Directionality(
  textDirection: TextDirection.ltr,
  child: MpTheme(
    textScale: 1,
    reducedMotion: reduced,
    highContrast: false,
    child: Center(child: child),
  ),
);

void main() {
  // The Dart paths come from docs/brand/final; this fails when one changes without the other:
  // run dart run tool/gen_brand.dart.
  test('brand.g.dart matches docs/brand/final', () {
    String norm(String s) => s.replaceAll(RegExp(r'[\s,]'), '');
    expect(norm(File('lib/design/brand.g.dart').readAsStringSync()), norm(gen.generate('../docs/brand/final')));
  });

  test('title motion starts and ends at rest and steps forward in between', () {
    expect(titleOffsets(0), everyElement(0));
    expect(titleOffsets(1), everyElement(closeTo(0, 1e-9)));
    expect(titleOffsets(0.5).reduce((a, b) => a > b ? a : b), greaterThan(1));
  });

  testWidgets('setup plays once and honors reduced motion even mid-entrance', (tester) async {
    Widget sheet({bool reduced = false}) =>
        themed(const SizedBox(width: 200, child: SetupBrand()), reduced: reduced);
    double phase() => tester.widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((w) => w.painter).whereType<InstallerArt>().single.value;
    await tester.pumpWidget(sheet());
    await tester.pump(const Duration(milliseconds: 300));
    expect(phase(), inExclusiveRange(0, 1));
    await tester.pumpWidget(sheet(reduced: true));
    expect(phase(), 1);
    await tester.pumpAndSettle();
    await tester.pumpWidget(sheet());
    expect(phase(), 1);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('title logo steps once on the first snapshot, never again', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(themed(TitleLogo(ready: ready)));
    expect(tester.hasRunningAnimations, isFalse);
    ready.value = true;
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(titleMotion + const Duration(milliseconds: 17)); // done only past the duration: one frame more
    expect(tester.hasRunningAnimations, isFalse);
    ready.value = false; // a lost core does not turn the flag back in the app, but even so: no replay
    ready.value = true;
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('title logo stays on its final frame with animation effects off', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(themed(TitleLogo(ready: ready), reduced: true));
    ready.value = true;
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('splash waits 300 ms, plays while the core is awaited, and leaves when it answers', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(themed(SizedBox(width: 800, height: 600, child: WaitingSplash(ready: ready))));
    final painted = find.descendant(of: find.byType(WaitingSplash), matching: find.byType(CustomPaint));
    await tester.pump(const Duration(milliseconds: 250));
    expect(painted, findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(painted, findsOneWidget);
    ready.value = true;
    await tester.pump();
    expect(painted, findsNothing); // gone on the snapshot's frame: the grid takes its place at once
    expect(tester.hasRunningAnimations, isFalse); // nothing keeps ticking once it has gone
  });

  testWidgets('splash and title motion paint every frame of their timelines', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(
      themed(
        Column(
          children: [
            TitleLogo(ready: ready),
            SizedBox(width: 800, height: 500, child: WaitingSplash(ready: ready)),
          ],
        ),
      ),
    );
    for (var ms = 0; ms <= 1800; ms += 8) {
      await tester.pump(const Duration(milliseconds: 8));
      expect(tester.takeException(), isNull, reason: 'splash at $ms ms');
    }
    ready.value = true;
    for (var ms = 0; ms <= 700; ms += 8) {
      await tester.pump(const Duration(milliseconds: 8));
      expect(tester.takeException(), isNull, reason: 'title motion at $ms ms');
    }
  });

  testWidgets('a core that answers within 300 ms never shows the splash', (tester) async {
    final ready = ValueNotifier(false);
    await tester.pumpWidget(themed(SizedBox(width: 800, height: 600, child: WaitingSplash(ready: ready))));
    await tester.pump(const Duration(milliseconds: 120));
    ready.value = true;
    await tester.pump(const Duration(seconds: 1));
    expect(find.descendant(of: find.byType(WaitingSplash), matching: find.byType(CustomPaint)), findsNothing);
  });
}
