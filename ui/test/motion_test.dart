import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' show LaptopState;
import 'package:mypresenter_ui/design/icons.dart';
import 'package:mypresenter_ui/design/theme.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/show/laptop.dart';

Widget _scene(Widget child, {bool reduced = false}) => WidgetsApp(
  color: const Color(0xff232323),
  builder: (context, _) => MpTheme(
    reducedMotion: reduced, textScale: 1, highContrast: false,
    child: Center(child: SizedBox(width: 320, child: child)),
  ),
);

void main() {
  testWidgets('Field focus preserves the editor, first input and text position', (tester) async {
    final focus = FocusNode();
    final text = TextEditingController();
    addTearDown(focus.dispose);
    addTearDown(text.dispose);
    await tester.pumpWidget(_scene(MpTextField(controller: text, focusNode: focus, name: 'Song')));
    final input = find.byType(EditableText);
    final initial = tester.state(input);
    final position = tester.getTopLeft(input);
    await tester.enterText(input, 'A');
    await tester.pump();
    expect(tester.state(input), same(initial));
    expect(text.text, 'A');
    expect(focus.hasFocus, isTrue);
    expect(tester.getTopLeft(input), position);
    focus.unfocus();
    await tester.pump();
    expect(tester.state(input), same(initial));
    expect(tester.getTopLeft(input), position);
  });

  testWidgets('Inspector pages move with depth and never keep the old controls alive', (tester) async {
    var taps = 0;
    Widget page(int depth, {bool reduced = false}) => _scene(
      MpPaneChange(depth: depth, child: MpButton(label: 'Page $depth', onPressed: () => taps++)),
      reduced: reduced,
    );
    await tester.pumpWidget(page(0));
    final start = tester.getCenter(find.text('Page 0'));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(page(1));
    expect(find.text('Page 0'), findsNothing);
    expect(tester.getCenter(find.text('Page 1')).dx, greaterThan(start.dx));
    await tester.tapAt(start);
    expect(taps, 1);
    await tester.pump(const Duration(milliseconds: 70));
    await tester.pumpWidget(page(0));
    expect(find.text('Page 1'), findsNothing);
    expect(tester.getCenter(find.text('Page 0')).dx, lessThan(start.dx));
    await tester.pumpWidget(page(0, reduced: true));
    expect(tester.getCenter(find.text('Page 0')), start);
    await tester.pumpWidget(page(1, reduced: true));
    expect(tester.getCenter(find.text('Page 1')), start);
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('A busy button blocks duplicate input even with a callback', (tester) async {
    var taps = 0;
    await tester.pumpWidget(_scene(MpButton(label: 'Import', busy: true, onPressed: () => taps++)));
    await tester.tapAt(tester.getCenter(find.byType(MpButton)));
    expect(taps, 0);
    await tester.pumpWidget(const SizedBox());
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('The disclosure arrow follows interrupted motion and reduced motion', (tester) async {
    for (final reduced in [false, true]) {
      var open = false;
      await tester.pumpWidget(_scene(StatefulBuilder(builder: (_, update) =>
        MpDisclosureRow(label: 'Appearance', open: open, onPressed: () => update(() => open = !open))
      ), reduced: reduced));
      final arrow = find.byType(MpDisclosureIcon);
      final where = tester.getCenter(arrow);
      await tester.tap(find.text('Appearance'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      expect(tester.getCenter(arrow), where);
      expect(tester.binding.transientCallbackCount, reduced ? 0 : greaterThan(0));
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(tester.getCenter(arrow), where);
      expect(tester.binding.transientCallbackCount, 0);
    }
  });

  testWidgets('Disclosure reverses from its current height. Hidden controls lose input at once.', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var open = false, taps = 0;
    await tester.pumpWidget(_scene(StatefulBuilder(builder: (context, update) {
      return Column(mainAxisSize: MainAxisSize.min, children: [
        MpSwitch(label: 'Play automatically', value: open, onChanged: (v) => update(() => open = v)),
        MpReveal(visible: open, child: SizedBox(height: 104, child: Center(
          child: MpButton(focusNode: focus, label: 'Loop', onPressed: () => taps++),
        ))),
      ]);
    })));
    double height() => tester.getSize(find.byType(MpReveal)).height;
    expect(find.text('Loop'), findsNothing);
    await tester.tap(find.text('Play automatically'));
    await tester.pump();
    expect(open, isTrue);
    await tester.pump(const Duration(milliseconds: 75));
    final progress = height();
    expect(progress, inExclusiveRange(0, 104));
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    await tester.tap(find.text('Play automatically'));
    await tester.pump();
    expect(height(), closeTo(progress, .1));
    expect(focus.canRequestFocus, isFalse);
    await tester.tap(find.text('Loop'), warnIfMissed: false);
    expect(taps, 0);
    await tester.pump(const Duration(milliseconds: 64));
    expect(height(), inExclusiveRange(0, progress));
    await tester.tap(find.text('Play automatically'));
    await tester.pumpAndSettle();
    expect(height(), 104);
    expect(focus.canRequestFocus, isTrue);
    await tester.tap(find.text('Loop'));
    expect(taps, 1);
    await tester.tap(find.text('Play automatically'));
    await tester.pumpAndSettle();
    expect(find.text('Loop'), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('One selection surface moves without moving labels or delaying the action', (tester) async {
    var selected = 1;
    await tester.pumpWidget(_scene(StatefulBuilder(builder: (context, update) =>
      Segmented<int>(values: const [(1, 'One'), (2, 'Two'), (3, 'Three')],
        selected: selected, onSelect: (v) => update(() => selected = v)))));
    final plate = find.byKey(const ValueKey('selection-plate'));
    final width = tester.getSize(plate).width;
    final here = tester.getCenter(find.text('One')).dx;
    final there = tester.getCenter(find.text('Three')).dx;
    await tester.tap(find.text('Three'));
    expect(selected, 3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.getCenter(plate).dx, inExclusiveRange(here, there));
    expect(tester.getSize(plate).width, greaterThan(width));
    expect(tester.getCenter(find.text('One')).dx, here);
    final progress = tester.getRect(plate);
    await tester.tap(find.text('One'));
    await tester.pump();
    expect(tester.getRect(plate), progress);
    await tester.pumpAndSettle();
    expect(tester.getCenter(plate).dx, closeTo(here, .1));
    expect(tester.getSize(plate).width, width);
    await tester.tap(find.text('Three'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(plate).dx, closeTo(there, .1));
  });

  testWidgets('Reduced motion has the same outcome. Save keeps its size and releases its ticker.', (tester) async {
    for (final reduced in [true, false]) {
      var saving = false;
      await tester.pumpWidget(_scene(StatefulBuilder(builder: (context, update) =>
        Column(mainAxisSize: MainAxisSize.min, children: [
          MpButton(label: 'Save segment', busy: saving,
            onPressed: saving ? null : () => update(() => saving = true)),
          MpTick(checked: saving, color: const Color(0xffffffff)),
          MpReveal(visible: saving, child: const SizedBox(height: 75, child: Text('Saving'))),
          MpButton(label: 'Done', onPressed: () => update(() => saving = false)),
        ])), reduced: reduced));
      final button = find.byType(MpButton).first;
      final size = tester.getSize(button);
      await tester.tap(button);
      await tester.pump();
      expect(tester.getSize(button), size);
      expect(find.byType(MpActivity), findsOneWidget);
      if (reduced) {
        expect(tester.getSize(find.byType(MpReveal)).height, 75);
        expect(tester.binding.transientCallbackCount, 0);
      } else {
        await tester.pump(const Duration(milliseconds: 270));
        expect(tester.binding.transientCallbackCount, greaterThan(0));
      }
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(MpActivity), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    }
  });

  testWidgets('The laptop mark says Connecting… until the laptop is back, confirms it and leaves', (tester) async {
    for (final reduced in [false, true]) {
      Widget card(LaptopState state) => WidgetsApp(
        color: const Color(0xff232323),
        localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
        builder: (context, _) => MpTheme(reducedMotion: reduced, textScale: 1, highContrast: false,
          child: Center(child: LaptopLinkMark(state: state))),
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(card(LaptopState.LAPTOP_STATE_CONNECTED));
      expect(find.text('Laptop connected'), findsNothing, reason: 'a state already there when the card appears');
      await tester.pumpWidget(card(LaptopState.LAPTOP_STATE_CONNECTING));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Connecting…'), findsOneWidget);
      expect(find.byType(MpActivity), findsOneWidget);
      await tester.pumpWidget(card(LaptopState.LAPTOP_STATE_CONNECTED));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Laptop connected'), findsOneWidget);
      expect(find.text('Connecting…'), findsNothing);
      await tester.pump(LaptopLinkMark.hold);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Laptop connected'), findsNothing);
      expect(tester.binding.transientCallbackCount, 0);
    }
  });
}
