// Ready-made elements: place one from the gallery, switch its parts, fill a text from the rundown,
// let a plate follow the text, move the whole element and delete it. RenderOutput carries each change.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart' hide Element, Gradient;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpSwitch;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu;

import 'editors_test.dart' show done, editorsLoaded, field, settle, toScreens;
import 'support.dart';

const _fields = ['Typed text', 'Speaker', 'Title or topic', 'Segment name', 'Speaker initials', 'Card name', 'Service name',
  'Current time', 'Segment countdown', 'Typed lines, one at a time'];
const _sides = ['Left of the text', 'Right of the text', 'Above the text', 'Below the text', 'Top-left corner',
  'Top-right corner', 'Same height as the text', 'Behind the text'];

/// The operator's trip through a ready-made element in the Lirik preset; returns what reached the booth.
Future<List<Request>> designedElements(WidgetTester tester) async {
  window(tester, const Size(1366, 768));
  final (show, core) = await editorsLoaded(tester);
  core.protocolMinor = 77;
  await tester.pumpWidget(app(show));
  await settle(tester);
  await toScreens(tester);
  Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f.first);
    await settle(tester);
    await tester.tap(f.first);
    await settle(tester);
  }
  Future<void> choose(String menu, String value) async {
    await tap(find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == menu));
    if (find.text(value).hitTestable().evaluate().isEmpty) {
      tester.testTextInput.enterText(value); // a long menu filters as you type
      await settle(tester);
    }
    await tap(find.text(value).last);
  }
  Future<void> number(String name, String value) async {
    await tester.ensureVisible(field(name).first);
    await settle(tester);
    await tester.tap(field(name).first);
    await tester.pump();
    await tester.enterText(field(name).first, value);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
  }
  RenderOutput draft() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
      .singleWhere((w) => w.request?.width == 1280).request!;
  List<Element> elements() => draft().preset.look.screens.firstWhere((r) => r.screenId == draft().screenId).template.elements;
  String group(Element e) => e.hasText() ? e.text.group : e.hasImage() ? e.image.group : e.shape.style.group;

  await tap(button('Add element'));
  await tap(button('Ready-made elements'));
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await settle(tester);
  expect(find.textContaining('Select one to add it'), findsNothing);
  expect(tester.widget<MpButton>(button('Add element')).focusNode!.hasFocus, isTrue);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await settle(tester);
  await tap(button('Ready-made elements'));
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await settle(tester);
  await tap(find.text('Glass'));
  final parts = elements().where((e) => group(e).isNotEmpty).toList();
  expect(parts, hasLength(5));
  expect(parts.map(group).toSet(), hasLength(1), reason: 'one new group for the whole element');
  final name = parts.singleWhere((e) => e.hasText() && e.text.field_16 == TextField.TEXT_FIELD_SPEAKER).text;
  expect(name.text, 'Ps. Daniel Santoso', reason: 'English sample words');
  expect(elements().indexWhere((e) => group(e).isNotEmpty), lessThan(elements().indexWhere((e) => e.hasText() && group(e).isEmpty)),
      reason: 'the element goes under the look text');

  // the name is selected: its source can be any rundown value or the typed words
  for (final f in _fields) {
    await choose('Fill from the rundown', f);
  }
  await choose('Fill from the rundown', 'Speaker');
  expect(elements().where((e) => e.hasText() && e.text.field_16 == TextField.TEXT_FIELD_SPEAKER), hasLength(1));

  // the plate is a part: it follows the text on a side, with its own space
  await tap(button('Behind the text'));
  Shape plate() => elements().firstWhere((e) => e.hasShape() && e.shape.style.group.isNotEmpty).shape;
  expect(plate().style.hasHug(), isTrue);
  for (final f in _fields) {
    await choose('Text to follow', f);
  }
  await choose('Text to follow', 'All text of this element');
  expect(plate().style.hug.hasTarget(), isFalse);
  for (final side in _sides) {
    await choose('Position to the text', side);
  }
  await number('Left', '30');
  expect(plate().style.hug.padding, [30, 30, 54, 32]);
  await tap(find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Follow the text'));
  expect(plate().style.hasHug(), isFalse);
  await tap(find.byWidgetPredicate((w) => w is MpSwitch && w.label == 'Follow the text'));
  expect(plate().style.hug.padding, [24, 16, 24, 16]);

  // moving one part moves the others with it
  final before = {for (final e in elements().where((e) => group(e).isNotEmpty)) e.hasText() ? e.text.rect.first : e.shape.rect.first};
  await tap(button('Ps. Daniel Santoso'));
  if (field('From left').evaluate().isEmpty) await tap(find.text('Position and size'));
  await number('From left', '200');
  final after = {for (final e in elements().where((e) => group(e).isNotEmpty)) e.hasText() ? e.text.rect.first : e.shape.rect.first};
  expect(after.difference(before), hasLength(before.length), reason: 'every part moved');

  await tap(find.byWidgetPredicate((w) => w is MpButton && (w.tooltip ?? w.semanticLabel ?? '').startsWith('Arrange')));
  await tap(button('Delete the full element'));
  expect(elements().where((e) => group(e).isNotEmpty), isEmpty);
  expect(elements().where((e) => e.hasText()), isNotEmpty, reason: 'the look text stays');

  // the offering QR code is a part too, and the editor asks for the church's own picture at once
  await tap(button('Add element'));
  await tap(button('Ready-made elements'));
  final gallery = find.ancestor(of: find.textContaining('Select one to add it'), matching: find.byType(Scrollable)).evaluate().first;
  await tester.scrollUntilVisible(find.text('Offering QR code'), 200, scrollable: find.byElementPredicate((e) => e == gallery));
  await tap(find.text('Offering QR code'));
  final qr = elements().singleWhere((e) => e.hasImage() && e.image.group.isNotEmpty).image;
  expect(qr.path, isEmpty);
  expect(elements().where((e) => group(e) == qr.group), hasLength(7));
  expect(find.text('Select replacement picture'), findsWidgets);
  expect(core.requests.where((r) => r.hasListMedia()), isNotEmpty);
  await tap(button('Save preset'));
  final requests = List<Request>.of(core.requests);
  await done(tester);
  return requests;
}

void main() {
  setUpAll(loadFonts);
  testWidgets('Ready-made elements reach the booth with their parts, rundown values and plates', (tester) async {
    final requests = await designedElements(tester);
    expect(requests.where((r) => r.hasEditDisplayPreset()), isNotEmpty);
  });
}
