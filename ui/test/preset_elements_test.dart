// Display preset elements: every shape from Add element, a shape through each of its settings,
// and the text background as its own element. RenderOutput carries each change to the booth.
import 'package:flutter/widgets.dart' hide Element, Gradient;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu;

import 'editors_test.dart' show done, editorsLoaded, field, settle, toScreens;
import 'support.dart';

const _forms = ['Rectangle', 'Circle', 'Triangle', 'Right triangle', 'Diamond', 'Polygon', 'Star', 'Arrow',
  'Double arrow', 'Chevron', 'Plus', 'Heart', 'Speech bubble', 'Line'];
const _added = {'Rectangle', 'Circle', 'Line', 'Arrow'};

/// The operator's trip through the elements of the Lirik preset; returns what reached the booth.
Future<List<Request>> presetElements(WidgetTester tester) async {
  window(tester, const Size(1366, 768));
  final (show, core) = await editorsLoaded(tester);
  core.protocolMinor = 76;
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
  ScreenLookInfo screen() => draft().preset.look.screens.firstWhere((r) => r.screenId == draft().screenId);
  Shape shape(ShapeForm form) => screen().template.elements.lastWhere((e) => e.hasShape() && e.shape.style.form == form).shape;

  // each shape is selected after it is added, so its settings follow at once
  for (final name in _forms) {
    await tap(button('Add element'));
    if (_added.contains(name)) {
      await tap(button(name));
    } else {
      // Add element offers the common shapes; the others are one choice away in the shape's menu
      await tap(button('Rectangle'));
      await tap(find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == 'Shape'));
      tester.testTextInput.enterText(name);
      await settle(tester);
      await tap(find.text(name).last);
    }
    switch (name) {
      case 'Line':
        await tap(find.text('Dots'));
        expect(shape(ShapeForm.SHAPE_FORM_LINE).style.dash, Dash.DASH_DOTTED);
        await tap(find.text('Solid'));
        expect(shape(ShapeForm.SHAPE_FORM_LINE).style.dash, Dash.DASH_SOLID);
      case 'Circle':
        await tap(find.text('Gradient'));
        await number('Direction', '45');
        await tap(find.text('Radial'));
        final g = shape(ShapeForm.SHAPE_FORM_ELLIPSE).style.gradient;
        expect([g.angle, g.radial, g.color.length], [45, true, 4]);
      case 'Chevron':
        await number('Outline', '3');
        await tap(find.text('Dots'));
        expect(shape(ShapeForm.SHAPE_FORM_CHEVRON).style.dash, Dash.DASH_DOTTED);
      case 'Polygon':
        await number('Sides', '8');
        expect(shape(ShapeForm.SHAPE_FORM_POLYGON).style.points, 8);
      case 'Speech bubble':
        await number('Corner radius', '24');
        expect(shape(ShapeForm.SHAPE_FORM_BUBBLE).style.radius, 24);
      case 'Heart':
        await tap(find.byWidgetPredicate((w) => w is ChoiceMenu && w.label == 'Shape'));
        tester.testTextInput.enterText('Rect');
        await settle(tester);
        await tap(find.text('Rectangle').last);
        expect(screen().template.elements.where((e) => e.shape.style.hasForm() && e.shape.style.form == ShapeForm.SHAPE_FORM_RECTANGLE),
            hasLength(1), reason: 'the heart became a rectangle');
      case 'Star':
        await number('Points', '7');
        await number('Point depth', '60');
        var star = shape(ShapeForm.SHAPE_FORM_STAR).style;
        expect([star.points, star.inner], [7, closeTo(.4, 1e-6)]);
        await tap(find.text('None'));
        await number('Outline', '6');
        await tap(find.text('Dashes'));
        await number('Opacity', '80');
        await tap(find.text('Position and size'));
        await number('Rotation', '15');
        await tap(button('Flip horizontally'));
        await tap(button('Flip vertically'));
        await tap(find.text('Effects'));
        await tap(find.text('Shadow'));
        await number('Soft edges', '4');
        star = shape(ShapeForm.SHAPE_FORM_STAR).style;
        expect([star.noFill, star.outline.width, star.dash, star.opacity, star.rotation, star.flipX, star.flipY, star.hasShadow(), star.blur],
            [true, 6, Dash.DASH_DASHED, closeTo(.8, 1e-6), 15, true, true, true, 4]);
    }
  }
  final shapes = screen().template.elements.where((e) => e.hasShape()).toList();
  expect(shapes.where((e) => !e.shape.hasStyle()), isNotEmpty, reason: 'a plain rectangle stays a colour block');
  expect(shapes.where((e) => e.shape.hasStyle()).map((e) => e.shape.style.form).toSet(), hasLength(_forms.length - 1));

  // the text background: its own element, listed under the text it sits behind
  await tap(button('Add element'));
  await tap(button('Text background'));
  expect(find.text('Text background'), findsWidgets);
  expect(screen().band.kind, BandKind.BAND_KIND_SOLID);
  await number('Corner radius', '16');
  await number('Side space', '40');
  expect([screen().band.radius, screen().band.padding], [16, [40, isPositive]]);
  await tap(find.text('Fade'));
  expect(screen().band.kind, BandKind.BAND_KIND_SOFT);
  await tap(find.text('Box'));
  await tap(button('Save preset'));
  final requests = List<Request>.of(core.requests);
  await done(tester);
  return requests;
}

void main() {
  setUpAll(loadFonts);
  testWidgets('Preset elements: shapes, their settings and the text background reach the booth and the save', (tester) async {
    final requests = await presetElements(tester);
    final saved = requests.lastWhere((r) => r.hasEditDisplayPreset()).editDisplayPreset.preset.look;
    final row = saved.screens.firstWhere((r) => r.band.kind == BandKind.BAND_KIND_SOLID);
    expect([row.band.radius, row.band.padding.first], [16, 40]);
    final star = row.template.elements.firstWhere((e) => e.shape.style.form == ShapeForm.SHAPE_FORM_STAR).shape.style;
    expect([star.points, star.rotation, star.hasShadow(), star.noFill], [7, 15, true, true]);
  });
}
