// Lyric styles of a display preset: the text background as glass or as a box per line, and a
// translated song's translations above the main line. RenderOutput carries each change to the
// booth, and Save preset keeps them.
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpDisclosureRow;
import 'package:mypresenter_ui/editors/output_picture.dart' show DraftPicture;

import 'editors_test.dart' show done, editorsLoaded, settle, toScreens;
import 'support.dart';

/// The operator's trip through the lyric styles of the Lirik preset; returns what reached the booth.
Future<List<Request>> lyricStyles(WidgetTester tester) async {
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
  RenderOutput draft() => tester.widgetList<DraftPicture>(find.byType(DraftPicture))
      .singleWhere((w) => w.request?.width == 1280).request!;
  ScreenLookInfo screen() => draft().preset.look.screens.firstWhere((r) => r.screenId == draft().screenId);

  await tap(find.widgetWithText(MpDisclosureRow, 'Slide text'));
  await tap(find.text('Multilingual'));
  expect(find.text('Below main'), findsOneWidget);
  await tap(find.text('Above main'));
  expect(screen().design.translationAbove, isTrue);

  await tap(button('Add element'));
  await tap(button('Text background'));
  await tap(find.text('Per line'));
  expect(screen().band.kind, BandKind.BAND_KIND_RIBBON);
  await tap(find.text('Glass'));
  expect(screen().band.kind, BandKind.BAND_KIND_GLASS);
  // the glass starts with its own tint and round corners
  expect([screen().band.color[3], screen().band.radius], [closeTo(.5, 1e-6), isPositive]);
  await tap(button('Save preset'));
  final requests = List<Request>.of(core.requests);
  await done(tester);
  return requests;
}

void main() {
  setUpAll(loadFonts);
  testWidgets('Lyric styles: glass, a box per line and translations above reach the booth and the save', (tester) async {
    final requests = await lyricStyles(tester);
    final saved = requests.lastWhere((r) => r.hasEditDisplayPreset()).editDisplayPreset.preset.look;
    final row = saved.screens.firstWhere((r) => r.band.kind == BandKind.BAND_KIND_GLASS);
    expect(row.design.translationAbove, isTrue);
  });
}
