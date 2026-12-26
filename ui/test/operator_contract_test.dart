// The old inventory is evidence of source paths only. Every new operator action
// needs a widget scenario and a matching command captured at the Core boundary.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter/widgets.dart' show EditableText, Locale, Overlay, OverlayEntry, Size, SizedBox, ValueKey, WidgetsApp;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:mypresenter_ui/show/laptop.dart' show LaptopConnect;
import 'package:mypresenter_ui/backgrounds/browser.dart' show BackgroundSetTile, BackgroundTile;
import 'package:mypresenter_ui/backgrounds/maker.dart' show BackgroundMaker;
import 'package:mypresenter_ui/design/theme.dart' show MpColor, MpTheme;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpTooltip, Pressable;
import 'package:mypresenter_ui/health/gauge.dart' show HealthGauge;
import 'package:mypresenter_ui/edit/edit_screen.dart' show LyricsEditor;
import 'package:mypresenter_ui/show/playlist_pane.dart' show MpActionMenu;
import 'package:mypresenter_ui/show/search.dart' show SearchPalette;
import 'package:mypresenter_ui/edit/storyboard.dart' show EditRail, EditView, LibraryPage, Storyboard;
import 'package:mypresenter_ui/platform/web_attachment.dart' show DeckFile;
import 'package:mypresenter_ui/l10n/strings.dart' show S;
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/protobuf.dart' show GeneratedMessage, ProtobufEnum;

import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/show/slide_tile.dart' show SlideTile, Tally;
import 'package:mypresenter_ui/settings/setup.dart' show SetupController;
import 'package:mypresenter_ui/state/show.dart' show ShowController;
import 'package:mypresenter_ui/settings/fields.dart' show FieldRow;

import 'segment_music_test.dart' show segmentMusic;
import 'cameras_test.dart' show cameraBehindLyrics;
import 'controllers_test.dart' show controllerKeys;
import 'designed_elements_test.dart' show designedElements;
import 'preset_elements_test.dart' show presetElements;
import 'lyric_entrance_test.dart' show lyricMotion, songDynamics, scrollingLyrics;
import 'lyric_styles_test.dart' show lyricStyles;
import 'font_picker_test.dart' show fontPicker;
import 'import_test.dart' show importBible, importSongs;
import 'support.dart';
import 'settings_test.dart' show switcherColour;

class _Recorder extends FakeCore {
  final requests = <Request>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    requests.add(r.deepCopy());
    return super.request(r, timeout: timeout);
  }

  @override
  Future<Response> live(LiveCommand c) {
    requests.add(Request(live: c.deepCopy()));
    return super.live(c);
  }
}

// Owner decision, 16 Dec 2026. engine/src/import/propresenter.rs reads
// these cues and metadata. Retain playback and existing controls. The
// missing editors in the historical audit are expressly out of scope.
const _importOnly = {
  'Action.media',
  'Action.audienceLook',
  'Action.stageLayout',
  'Action.timer',
  'Action.clear',
  'Action.prop',
  'Action.clearGroup',
  'Action.stageOnly',
  'Item.cue',
  'PlaylistOp.rename',
  'Presentation.ccliSongNumber',
  'Presentation.transition',
  'PresentationOp.setSlideNotes',
  'PresentationOp.setSlideLabel',
  'PresentationOp.setSlideEnabled',
  'Prop.name',
  'Slide.transition',
  'Slide.completion',
};

// Keep historical data readable. Neither workflow is offered for new edits.
const _retired = {
  'PresentationOp.setVerified',
  'Rundown.archived',
  // Replaced for operators by the Readiness fix "firewall", which runs the same rule; the request stays for API clients.
  'Request.allowNdi',
};

// Unresolved entries from the frozen audit. Removing one requires an
// operator scenario or an explicit decision to retire it.
const _pending = {
  'ImportPlanAttachment.imageSlides',
  'ImportPlanAttachment.imageTitle',
  'Item.stageNote',
  'Item.clarification',
  'Item.placement',
  'MakeScripture.maxChars',
  'PresentationOp.setReference',
  'TimerCommand.op.TIMER_OP_RESTART',
  'UpdateSettings.source',
};

// One trip through the editor can prove several fields on the same request.
final _alsoSent = {
  'LookInfo.directions': {
    'DisplayPreset.own', 'CardOwn.backgrounds', 'RenderBackground.card', 'RenderOutput.plan', 'SongPlanRequest.pages', 'SongPlanRequest.profile', 'SongPlanRequest.page', 'SongPlanRequest.occurrence', 'SongPlanRequest.defaults', 'SongPage.section', 'SongPage.text',
    for (final field in ['screenId', 'slideId', 'profile', 'scene', 'phrase', 'accent', 'continuity'])
      'SongDirection.$field',
  },
  'LookInfo.slideMotions': {
    'SlideMotion.slideId', 'SlideMotion.screenId', 'SlideMotion.motion',
    for (final type in ['LookInfo', 'TextMotion'])
      for (final name in ['FOCUS_CHARACTERS', 'FOCUS_WORDS', 'POP_WORDS', 'WAVE_CHARACTERS', 'SLIDE_LINES', 'ZOOM_LINES',
        'LIGHT_SWEEP', 'UNVEIL_LINES', 'CURTAIN_LINES', 'GATHER_LINES', 'CASCADE_LETTERS', 'SWING_WORDS', 'BOUNCE_WORDS', 'FOLD_WORDS', 'SCATTER_LETTERS', 'ELASTIC_LINES'])
        '$type.entrance.ENTRANCE_$name',
  },
  'TextMotion.entrance.ENTRANCE_CAROUSEL': {'RenderOutput.previous', 'TextMotion.aroundOpacity'},
  'Request.editBackground': {
    for (final f in ['id', 'name', 'recipe', 'delete']) 'EditBackground.$f',
    'Request.renderBackground', for (final f in ['session', 'recipe', 'path', 'width', 'words', 'part', 'paused']) 'RenderBackground.$f',
  },
  'MakeScripture.verseNumbers': {'MakeScripture.translationInReference'},
  'Item.speaker': {'Item.topic'},
  'Shape.style': {
    'ShapeStyle.form',
    for (final f in ['RECTANGLE', 'ELLIPSE', 'TRIANGLE', 'RIGHT_TRIANGLE', 'DIAMOND', 'POLYGON', 'STAR', 'ARROW',
        'DOUBLE_ARROW', 'CHEVRON', 'CROSS', 'HEART', 'BUBBLE', 'LINE']) 'ShapeStyle.form.SHAPE_FORM_$f',
    for (final f in ['points', 'inner', 'radius', 'outline', 'dash', 'gradient', 'noFill', 'rotation', 'flipX', 'flipY',
        'opacity', 'shadow', 'blur']) 'ShapeStyle.$f',
    for (final d in ['SOLID', 'DASHED', 'DOTTED']) 'ShapeStyle.dash.DASH_$d',
    'Gradient.color', 'Gradient.angle', 'Gradient.radial',
    'Band.radius', 'Band.padding',
  },
  'ScreenDesign.translationAbove': {'Band.kind.BAND_KIND_GLASS', 'Band.kind.BAND_KIND_RIBBON'},
  'TextBox.group': {
    'TextBox.field', 'ShapeStyle.group', 'ShapeStyle.hug', 'Hug.target', 'Hug.padding', 'Hug.side',
    for (final f in ['TYPED', 'SPEAKER', 'TOPIC', 'SEGMENT', 'INITIALS', 'TITLE', 'SERVICE', 'CLOCK', 'COUNTDOWN', 'LINES'])
      ...['TextBox.field.TEXT_FIELD_$f', 'Hug.target.TEXT_FIELD_$f'],
    'Image.group',
    for (final f in ['FILL', 'LEFT', 'RIGHT', 'TOP', 'BOTTOM', 'TOP_LEFT', 'TOP_RIGHT', 'HEIGHT']) 'Hug.side.HUG_SIDE_$f',
  },
  'Request.fontSamples': {
    for (final f in ['fonts', 'text', 'bold', 'italic', 'height', 'maxWidth']) 'FontSamples.$f',
  },
  'OutputScreen.key': {for (final c in ['OFF', 'BLACK', 'GREEN']) 'OutputScreen.key.KEY_COLOR_$c'},
  'Settings.controllers': {
    'Request.findControllers', 'FindControllers.learn', 'ControllerKey.input', 'ControllerKey.action',
    for (final f in ['midiDevice', 'keys', 'osc', 'oscPort']) 'ControllerSettings.$f',
  },
  'Settings.cameras': {'Request.findCameras', 'CameraSettings.list', for (final f in ['id', 'name', 'source']) 'Camera.$f'},
  'Request.importSongs': {'ImportSongs.paths'},
  'Request.importBible': {
    for (final f in ['path', 'info', 'remove']) 'ImportBible.$f',
    for (final f in ['abbreviation', 'name', 'language', 'copyright']) 'BibleInfo.$f',
  },
  'Request.inspectMusicLink': {
    'InspectMusicLink.url', 'SegmentMedia.musicShuffle', 'SegmentMedia.musicCrossfadeMs', 'SegmentMedia.musicTitles',
  },
};

// List only capabilities which cannot be performed by an operator. Explain the
// consumer or the protocol migration. A new command without UI is not internal.
const _internal = <String, String>{
  // Per-repeat controls retired by the owner on 21 Dec 2026. SlideMotion covers every repeat.
  'SongDirection.occurrence': 'Show::direct_song still reads occurrence-specific overrides in existing cards.',
  'LookInfo.entrance.ENTRANCE_CAROUSEL': 'The editor has set each screen by itself since 1.81 (TextMotion). '
      'Show::carousel still reads the shared animation of an older look.',
  'LookInfo.aroundOpacity': 'Belongs to that shared animation. The editor sends TextMotion.aroundOpacity.',
  'SongDirection.motion': 'Show::direct_song reads the corresponding saved entrance when that repeat plays.',
  'BibleInfo.books': 'Bibles::import counts the books of the file. The app only shows the number.',
  'BibleInfo.added': 'Bibles::set_files says which translations can be removed. The app only shows it.',
  // MIDI keys and OSC messages carry no ids. The operator window knows the slide and sends goSlide.
  'LiveCommand.goSection': 'core::controllers::command sends it for a MIDI key or an OSC message.',
  'LiveCommand.goNumber': 'core::controllers::command sends it for a MIDI key or an OSC message.',
  'core/src/cue.rs.GoSection': 'LiveCommand.goSection, from core::controllers.',
  'core/src/cue.rs.GoNumber': 'LiveCommand.goNumber, from core::controllers.',
  // Standby keeps the same slide for the operator's Next (22 Dec 2026), but not for a slide timer.
  'core/src/cue.rs.Advance': 'Cue::tick_ready and predict_step send it when a slide timer ends. No client can send it.',
};

// Readiness in the title bar shows the missing firewall rule. Apply fix approves it; the core asks
// Windows for an administrator and reports the finding fixed.
Future<void> _firewall(WidgetTester tester, _Recorder core) async {
  window(tester, const Size(1366, 768));
  final finding = HealthFinding(id: 'firewall', app: StudioApp.STUDIO_APP_MYPRESENTER, weight: 10,
      fix: FixKind.FIX_KIND_AUTOMATIC);
  var report = HealthReport(score: 90, level: HealthLevel.HEALTH_LEVEL_WARNING, checkedMs: Int64(1), findings: [finding]);
  core.answer = (r) {
    if (r.hasApplyFixes()) {
      report = HealthReport(score: 100, level: HealthLevel.HEALTH_LEVEL_OK, checkedMs: Int64(2), findings: [
        finding.deepCopy()..state = FixState.FIX_STATE_FIXED..appliedMs = Int64(2),
      ]);
    }
    return r.hasGetHealth() || r.hasApplyFixes() ? Response(health: report) : null;
  };
  final show = ShowController(core)..onSnapshot(snapshot());
  await tester.pump();
  await tester.pumpWidget(app(show));
  await tester.pump();
  await tester.tap(find.byType(HealthGauge));
  await tester.pumpAndSettle();
  expect(find.text('Windows Firewall can block connections to myPresenter'), findsOneWidget);
  expect(find.text('Add a Windows Firewall rule for private networks. Windows asks for administrator approval.'), findsOneWidget);
  core.requests.clear();
  await tester.tap(find.text('Apply fix'));
  await tester.pumpAndSettle();
  expect(core.requests.where((r) => r.hasApplyFixes()).single.applyFixes, ApplyFixes(ids: ['firewall']));
  expect(find.text('Fixed'), findsWidgets);
  expect(find.textContaining('Windows Firewall can block connections'), findsOneWidget, reason: 'the finding before the fix');
  expect(find.text('Apply fix'), findsNothing);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

// On the Web, Import background sends the picture through the gateway, and the booth fetches it into
// the library. The new background is then the selected one on the shelf.
Future<void> _webBackground(WidgetTester tester, _Recorder core) async {
  window(tester, const Size(1366, 768));
  core.protocolMinor = 75;
  final show = ShowController(core)..onSnapshot(snapshot());
  await tester.pump();
  const upload = '0123456789abcdef0123456789abcdef';
  final progress = <int>[];
  final DeckFile picture = (name: 'Latar Natal.png', size: 2048,
    send: (_, _, _) async => throw StateError('A library upload has no card'),
    stage: (report) async {
      report(40);
      report(100);
      progress.addAll([40, 100]);
      return (status: 201, upload: upload);
    });
  var shelf = <MediaAsset>[MediaAsset(path: 'backgrounds/Biru.png', name: 'Biru', background: true)];
  core.answer = (r) {
    if (r.hasListMedia()) return Response(mediaShelf: MediaShelf(assets: shelf));
    if (!r.hasImportMedia()) return null;
    shelf = [...shelf, MediaAsset(path: 'backgrounds/Latar Natal.png', name: 'Latar Natal', background: true)];
    return Response(done: Done(id: shelf.last.path));
  };
  final view = EditView(show, pickMediaFile: null, pickWebFile: ({media = false}) async => picture);
  await tester.pumpWidget(WidgetsApp(
    color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
    localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
    builder: (_, _) => MpTheme(textScale: 1, reducedMotion: true, highContrast: false, child: Overlay(initialEntries: [
      OverlayEntry(builder: (_) => LibraryPage(view: view, setup: SetupController(show), onEdit: (_) {})),
    ])),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Backgrounds').first);
  await tester.pumpAndSettle();
  core.requests.clear();
  await tester.tap(find.text('Import background'));
  await tester.pumpAndSettle();
  expect(progress, [40, 100]);
  expect(core.requests.where((r) => r.hasImportMedia()).single.importMedia, ImportMedia(upload: upload, background: true));
  expect(find.text('Latar Natal'), findsWidgets, reason: 'the new background is on the shelf');
  await tester.pumpWidget(const SizedBox());
  view.dispose();
  await tester.pump(const Duration(seconds: 10));
}

// Library > Backgrounds: make one from a ready background, save it, delete it and take that back.
Future<void> _background(WidgetTester tester, _Recorder core) async {
  window(tester, const Size(1920, 1032));
  core.protocolMinor = 86;
  final show = ShowController(core)..onSnapshot(snapshot());
  await tester.pump();
  var saved = <BackgroundChoice>[];
  core.answer = (r) {
    if (r.hasGetLooks()) return Response(looks: LookList(backgrounds: saved));
    // A booth that is still making the pattern ready.
    if (r.hasRenderBackground()) return Response(backgroundPicture: BackgroundPicture(pending: true));
    if (!r.hasEditBackground()) return null;
    final edit = r.editBackground, id = edit.id.isEmpty ? 'gereja-1' : edit.id;
    saved = [for (final b in saved) if (b.path != 'latar:$id') b,
      if (!edit.delete) BackgroundChoice(path: 'latar:$id', name: edit.name, recipe: edit.recipe)];
    show.displayVersion.value++;
    return Response(done: Done(id: id));
  };
  final view = EditView(show, pickMediaFile: null), setup = SetupController(show);
  Future<void> settle() async { for (var i = 0; i < 12; i++) { await tester.pump(const Duration(milliseconds: 100)); } }
  Future<void> tap(Finder what) async { await tester.tap(what); await settle(); }
  Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && w.label == label);
  Iterable<EditBackground> edits() => core.requests.where((r) => r.hasEditBackground()).map((r) => r.editBackground);
  await tester.pumpWidget(WidgetsApp(
    color: MpColor.bgBase, locale: const Locale('en'), supportedLocales: S.supportedLocales,
    localizationsDelegates: const [S.delegate, GlobalWidgetsLocalizations.delegate],
    builder: (_, _) => MpTheme(textScale: 1, reducedMotion: false, highContrast: false, child: Overlay(initialEntries: [
      OverlayEntry(builder: (_) => LibraryPage(view: view, setup: setup, onEdit: (_) {})),
    ])),
  ));
  await settle();
  await tap(find.text('Backgrounds').first);
  await tap(button('Make a background'));
  expect(find.byType(BackgroundMaker), findsOneWidget);
  // It starts from a picture of the church year: another symbol and other colours.
  Finder choice(String name) => find.descendant(of: find.byType(BackgroundMaker), matching: find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == name));
  await tap(choice('Backlit silhouette'));
  await tap(choice('Crown'));
  await tap(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Colors. Opens')));
  await tap(choice('Dawn').last);
  await tap(choice('Add a filter'));
  await tap(find.descendant(of: find.byType(BackgroundMaker), matching: find.byType(BackgroundTile)).first);
  await tap(find.byWidgetPredicate((w) => w is MpTooltip && w.message.startsWith('Close (Esc). Shows the ready')));
  await tester.enterText(find.descendant(of: find.byType(BackgroundMaker), matching: find.byType(EditableText)).first, 'Ibadah Pemuda');
  await tap(button('Save'));
  final made = edits().single;
  expect((made.id, made.name, made.delete), ('', 'Ibadah Pemuda', false));
  final art = (jsonDecode(made.recipe) as Map)['art'] as Map;
  expect((art['style'], art['symbol'], art['palette']), ('balik', 'mahkota', 'fajar'));
  expect((jsonDecode(made.recipe) as Map)['filters'], hasLength(1));
  expect(core.requests.where((r) => r.hasRenderBackground() && r.renderBackground.recipe.isNotEmpty)
      .any((r) => r.renderBackground.recipe == made.recipe), isTrue, reason: 'the preview shows what is saved');

  // The chorus, then a held picture.
  await tap(find.descendant(of: find.byType(BackgroundMaker), matching: find.text('Chorus')).first);
  await tap(find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Pause').last);
  final held = core.requests.lastWhere((r) => r.renderBackground.session.isNotEmpty).renderBackground;
  expect((held.part, held.paused), (1, true));

  // Saved again after a change, it stays the same background.
  await tester.enterText(find.descendant(of: find.byType(BackgroundMaker), matching: find.byType(EditableText)).first, 'Ibadah Remaja');
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft); // also while the name has the focus
  await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await settle();
  expect((edits().last.id, edits().last.name), ('gereja-1', 'Ibadah Remaja'));

  // Another background to start from gives a new one: the saved one stays as it is. Undo goes back to it.
  final count = edits().length;
  Finder named(String text) => find.byWidgetPredicate((w) => w is EditableText && w.controller.text == text);
  final other = find.descendant(of: find.byType(BackgroundMaker), matching: find.descendant(
    of: find.byType(BackgroundSetTile), matching: find.byType(BackgroundTile))).at(1);
  final name = tester.widget<BackgroundTile>(other).name;
  await tap(other);
  expect(find.descendant(of: find.byType(BackgroundMaker), matching: named('$name 2')), findsOneWidget);
  expect(find.text('Not saved yet'), findsOneWidget);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await settle();
  expect(find.descendant(of: find.byType(BackgroundMaker), matching: named('Ibadah Remaja')), findsOneWidget);
  expect(find.text('Saved'), findsOneWidget);
  expect(edits().length, count);
  await tap(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Back to backgrounds').last);
  expect(find.byType(BackgroundMaker), findsNothing);

  await tap(find.byWidgetPredicate((w) => w is BackgroundTile && w.name == 'Ibadah Remaja'));
  await tap(button('Delete'));
  expect(edits().last, EditBackground(id: 'gereja-1', delete: true));
  expect(find.byWidgetPredicate((w) => w is BackgroundTile && w.name == 'Ibadah Remaja'), findsNothing);
  await show.note.value!.onUndo!();
  await settle();
  expect(edits().last, EditBackground(id: 'gereja-1', name: 'Ibadah Remaja', recipe: made.recipe));
  expect(find.byWidgetPredicate((w) => w is BackgroundTile && w.name == 'Ibadah Remaja'), findsOneWidget);
  expect(core.sent, isEmpty, reason: 'nothing on air changes');
  await tester.pumpWidget(const SizedBox());
  view.dispose();
  await tester.pump(const Duration(seconds: 10));
}

// Associate new Rust variants with the wire scenarios that exercise them.
const _commands = <String, String>{
  'api/src/lib.rs.AddSongs': 'Request.importSongs',
  'core/src/cue.rs.Standby': 'LiveCommand.standby',
  'api/src/lib.rs.EditBackground': 'Request.editBackground',
  'api/src/lib.rs.RenderBackground': 'Request.editBackground',
  'core/src/cue.rs.ShowBackground': 'LiveCommand.showBackground',
  'api/src/lib.rs.DisconnectLaptop': 'Request.disconnectLaptop',
  'api/src/lib.rs.InspectMusicLink': 'Request.inspectMusicLink',
  'api/src/lib.rs.FontSamples': 'Request.fontSamples',
  'api/src/lib.rs.FindCameras': 'Settings.cameras',
  'api/src/lib.rs.FindControllers': 'Settings.controllers',
};

Future<void> _deleteDocument(WidgetTester t, _Recorder core, String type, {bool indonesian = false}) async {
  final source = type == 'source';
  final rundown = type == 'rundown';
  final id = source
      ? 'unused'
      : rundown
      ? 'r1'
      : 't1';
  final name = source
      ? 'New song'
      : rundown
      ? 'Morning service'
      : 'Sunday template';
  final locale = Locale(indonesian ? 'id' : 'en');
  window(t, const Size(1366, 768), text: indonesian ? 1.5 : 1);
  final snap = sundayRundownSnapshot();
  snap.rundowns.first.name = 'Morning service';
  snap.templates.first.name = 'Sunday template';
  snap.presentations.add(
    PresentationSummary(id: 'unused', name: 'New song', revision: Int64(2), library: 'Song', slides: 1),
  );
  core.protocolMinor = 71;
  final show = ShowController(core)..onSnapshot(snap);
  core.answer = (r) {
    if (r.hasSearchLibrary()) {
      final present = show.lib.value.presentations.containsKey('unused');
      return Response(
        libraryHits: LibraryHits(
          hits: [
            if (present) LibraryHit(id: 'unused', name: 'New song', library: 'Song', slides: 1),
            LibraryHit(id: 'a', name: 'Existing song', library: 'Song', slides: 8),
          ],
        ),
      );
    }
    if (r.hasGetPresentation() && r.getPresentation.id == 'unused') {
      return Response(
        presentation: PresentationDoc(
          presentation: songA()
            ..id = 'unused'
            ..name = name,
          revision: show.lib.value.presentations['unused']?.revision,
        ),
      );
    }
    if (r.hasEditRundown()) {
      expect(r.editRundown.id, 'r1');
      expect(r.editRundown.baseRevision, Int64(2));
      expect(r.editRundown.hasDelete(), isTrue);
      show.onEvent(
        Event(
          rundownChanged: RundownChanged(id: id, revision: Int64(3)),
        ),
      );
    } else if (r.hasEditTemplate()) {
      expect(r.editTemplate.id, 't1');
      expect(r.editTemplate.baseRevision, Int64(2));
      expect(r.editTemplate.hasDelete(), isTrue);
      show.onEvent(
        Event(
          templateChanged: TemplateChanged(id: id, revision: Int64(3)),
        ),
      );
    } else if (r.hasEditPresentation()) {
      expect(r.editPresentation.id, 'unused');
      expect(r.editPresentation.baseRevision, Int64(3));
      expect(r.editPresentation.ops.single.hasDelete(), isTrue);
      show.onEvent(
        Event(
          presentationRemoved: PresentationRemoved(id: id, revision: Int64(4)),
        ),
      );
    } else {
      return null;
    }
    return Response(
      done: Done(id: id, revision: Int64(source ? 4 : 3)),
    );
  };
  show.onTelemetry(rundownTelemetry());
  await t.pumpWidget(app(show, locale: locale));
  await t.pumpAndSettle();
  await t.sendKeyEvent(LogicalKeyboardKey.f12);
  await t.pumpAndSettle();
  final s = S.of(t.element(find.byType(EditRail)));
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  if (source) await tap(find.text(s.inspectorLibrary).first);
  final action = source
      ? s.deleteLibrarySource
      : rundown
      ? s.deleteRundown
      : s.deleteTemplate;
  Finder menu(String title) =>
      find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, s.deleteDocumentActions(title)));
  core.requests.clear();
  core.sent.clear();
  Iterable<Request> edits() =>
      core.requests.where((r) => r.hasEditRundown() || r.hasEditTemplate() || r.hasEditPresentation());
  await tap(menu(name));
  await tap(find.text(action));
  expect(find.text(s.edDel), findsOneWidget);
  await t.sendKeyEvent(LogicalKeyboardKey.escape);
  await t.pumpAndSettle();
  expect(edits(), isEmpty);
  expect(find.text(s.edDel), findsNothing);
  show.onTelemetry(rundownTelemetry(id: source ? id : 'a', slide: 0));
  await t.pumpAndSettle();
  await tap(menu(name));
  await tap(find.text(action));
  expect(show.note.value?.arg, s.deleteDocumentLive);
  expect(edits(), isEmpty);
  show.onTelemetry(rundownTelemetry());
  await t.pumpAndSettle();

  await tap(menu(name));
  await tap(find.text(action));
  if (rundown) {
    final updated = snap.rundowns.first.deepCopy()..revision = Int64(2);
    show.onEvent(
      Event(
        rundownChanged: RundownChanged(id: id, revision: updated.revision, rundown: updated),
      ),
    );
  } else if (source) {
    final updated = show.lib.value.presentations[id]!.deepCopy()..revision = Int64(3);
    show.onEvent(
      Event(
        presentationChanged: PresentationChanged(id: id, revision: updated.revision, summary: updated),
      ),
    );
  } else {
    final updated = snap.templates.first.deepCopy()..revision = Int64(2);
    show.onEvent(
      Event(
        templateChanged: TemplateChanged(id: id, revision: updated.revision, template: updated),
      ),
    );
  }
  await t.pumpAndSettle();
  await tap(find.text(s.edDel));
  expect(show.note.value?.arg, s.deleteDocumentChanged);
  expect(edits(), isEmpty);

  await tap(menu(name));
  await tap(find.text(action));
  await tap(find.text(s.edDel));
  expect(edits(), hasLength(1));
  expect(menu(name), findsNothing);
  if (rundown) expect(show.playlistId.value, isNot(id));
  if (source) {
    await tap(menu('Existing song'));
    await tap(find.text(action));
    expect(show.note.value?.arg, s.deleteSourceInUse('Morning service'));
    expect(find.text(s.edDel), findsNothing);
    expect(edits(), hasLength(1));
  }
  expect(show.lib.value.rundown('r1') == null, rundown);
  expect(show.lib.value.template('t1') == null, type == 'template');
  expect(show.lib.value.presentations.containsKey('unused'), !source);
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

/// A song added without internet keeps the booth's mark. [checked]: the check answers later and the
/// editor removes it. Otherwise the operator pastes and saves the song.
Future<void> _offlineSong(WidgetTester t, _Recorder core, {required bool checked}) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 72;
  final snap = sundayRundownSnapshot();
  if (checked) snap.presentations.firstWhere((p) => p.id == 'b').lyricsUnchecked = true;
  final show = ShowController(core)
    ..onSnapshot(snap)
    ..onTelemetry(rundownTelemetry(slide: 0));
  core.answer = (r) {
    if (r.hasProposeSong()) {
      return Response(songProposal: SongProposal(
        presentation: songB()..id = 'pasted'..name = 'Lagu Baru'..lyricsUnchecked = true,
        review: LyricReview(status: LyricReferenceStatus.LYRIC_REFERENCE_STATUS_UNAVAILABLE),
      ));
    }
    if (r.hasCheckLyrics()) {
      return Response(lyricReview: LyricReview(
        status: LyricReferenceStatus.LYRIC_REFERENCE_STATUS_NO_MATCH, baseRevision: Int64(1),
      ));
    }
    if (r.hasFitSavedLyrics()) {
      return Response(songProposal: SongProposal(baseRevision: Int64(1), presentation: songB()));
    }
    if (r.hasEditPresentation()) return Response(done: Done(id: r.editPresentation.id, revision: Int64(2)));
    return null;
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Iterable<EditPresentation> edits() => core.requests.where((r) => r.hasEditPresentation()).map((r) => r.editPresentation);
  await t.sendKeyEvent(LogicalKeyboardKey.f12);
  await t.pumpAndSettle();
  if (checked) {
    await tap(find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')));
    await tap(find.text('Edit lyrics'));
    expect(edits(), isEmpty);
    await tap(find.text('Refine lyrics'));
    expect(edits().single.id, 'b');
    expect(edits().single.baseRevision, Int64(1));
    expect(edits().single.ops.single.hasLyricsChecked(), isTrue);
  } else {
    await tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Praise & Worship'));
    await tap(find.text('Create song'));
    await t.enterText(find.byType(EditableText).last, 'Kasih setia');
    await t.pump(const Duration(milliseconds: 300));
    final refine = find.widgetWithText(MpButton, 'Refine lyrics');
    if (refine.evaluate().isNotEmpty && core.requests.every((r) => !r.hasProposeSong())) await tap(refine);
    expect(find.textContaining('No internet. Save the song now.'), findsOneWidget);
    await tap(find.widgetWithText(MpButton, 'Add to Praise & Worship'));
    expect(edits().single.ops.single.replace.lyricsUnchecked, isTrue);
  }
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

Future<void> _deleteRequest(WidgetTester t, _Recorder core) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 73;
  final snap = sundayRundownSnapshot();
  final plan = snap.rundowns.first..deleteRequestedBy = 'Dewi';
  final show = ShowController(core)
    ..onSnapshot(snap)
    ..onTelemetry(rundownTelemetry());
  core.answer = (r) {
    if (!r.hasEditRundown()) return null;
    final edit = r.editRundown;
    final revision = edit.baseRevision + 1;
    final next = edit.hasDelete() ? null : (edit.replace.deepCopy()..revision = revision);
    show.onEvent(Event(rundownChanged: RundownChanged(id: edit.id, revision: revision, rundown: next)));
    return Response(done: Done(id: edit.id, revision: revision));
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  await t.sendKeyEvent(LogicalKeyboardKey.f12);
  await t.pumpAndSettle();
  final s = S.of(t.element(find.byType(EditRail)));
  core.requests.clear();
  core.sent.clear();
  Iterable<EditRundown> edits() => core.requests.where((r) => r.hasEditRundown()).map((r) => r.editRundown);
  Future<void> tap(String label) async {
    await t.tap(find.widgetWithText(MpButton, label));
    await t.pumpAndSettle();
  }

  final notice = find.text(s.deleteRequestedBy('Dewi'));
  expect(notice, findsOneWidget);
  expect(find.textContaining(s.deleteRequested), findsOneWidget);
  await tap(s.deleteRequestKeep);
  expect(notice, findsNothing);
  expect(find.textContaining(s.deleteRequested), findsNothing);
  expect(edits().single.replace, plan.deepCopy()..clearDeleteRequestedBy()..clearProgress());
  show.note.value!.onUndo!();
  await t.pumpAndSettle();
  expect(notice, findsOneWidget);
  expect(edits().last.replace.deleteRequestedBy, 'Dewi');

  await tap(s.deleteRundown);
  await tap(s.editCancel);
  expect(edits(), hasLength(2));
  show.onTelemetry(rundownTelemetry(slide: 0));
  await t.pumpAndSettle();
  await tap(s.deleteRundown);
  expect(show.note.value?.arg, s.deleteDocumentLive);
  expect(edits(), hasLength(2));
  show.onTelemetry(rundownTelemetry());
  await t.pumpAndSettle();
  await tap(s.deleteRundown);
  await tap(s.edDel);
  expect(edits().last.hasDelete(), isTrue);
  expect(show.lib.value.rundown(plan.id), isNull);
  expect(notice, findsNothing);
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

Future<void> _instruction(WidgetTester t, _Recorder core, {required bool reading}) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 91;
  final snap = sundayRundownSnapshot();
  final plan = snap.rundowns.first;
  final card = reading
      ? Item(id: 'reading', placeholder: 'Creed', libraryCategory: 'Liturgi', liturgyText: 'First draft')
      : plan.segments[2].items.last;
  if (reading) {
    plan.segments[3].items.add(card);
  } else {
    card.libraryCategory = 'Song';
    card.sungLanguage = 'en';
  }
  card.operatorNote = 'After the prayer';
  final show = ShowController(core)
    ..onSnapshot(snap)
    ..onTelemetry(rundownTelemetry(slide: 0));
  core.answer = (r) {
    if (!r.hasEditRundown()) return null;
    final next = r.editRundown.replace.deepCopy()..revision = Int64(2);
    show.onEvent(
      Event(
        rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next),
      ),
    );
    return Response(
      done: Done(id: next.id, revision: next.revision),
    );
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  core.sent.clear();
  core.requests.clear();
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  await tap(find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'myPlan · 1 card to review'));
  final expected = card.deepCopy();
  if (reading) {
    await tap(find.text('Reading text'));
    await tap(find.text('PIC manuscript'));
    final field = find.descendant(of: find.byType(LyricsEditor), matching: find.byType(EditableText));
    expected.liturgyText = 'Leader: Peace.\nPeople: Amen.';
    await t.enterText(field, expected.liturgyText);
    await t.pumpAndSettle();
    await tap(find.text('Apply'));
    await tap(find.text('Reading text'));
    expect(find.text(expected.liturgyText), findsWidgets);
  } else {
    await tap(find.text('Sung in · English'));
    await t.enterText(find.byType(EditableText).last, 'span');
    await t.pumpAndSettle();
    await tap(find.text('Spanish'));
    expected.sungLanguage = 'es';
    expect(find.text('Sung in · Spanish'), findsOneWidget);
  }
  final sent = core.requests.where((r) => r.hasEditRundown()).single.editRundown;
  expect(sent.baseRevision, Int64.ONE);
  expect(sent.replace.segments.expand((g) => g.items).singleWhere((i) => i.id == card.id), expected);
  expect(sent.replace.segments[4].items.single.sungLanguage, isEmpty);
  expect(core.requests.where((r) => r.hasEditPresentation()), isEmpty);
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

/// A presentation card says who speaks and about what. The operator types both in Edit and the
/// saved rundown reopens with them. Nothing reaches the screens.
Future<void> _speaker(WidgetTester t, _Recorder core) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 75;
  final snap = sundayRundownSnapshot();
  snap.rundowns.first.segments[3].items.add(
    Item(id: 'talk', level: ItemLevel.ITEM_LEVEL_RUNDOWN, placeholder: 'Khotbah', libraryCategory: 'PPT'),
  );
  final show = ShowController(core)
    ..onSnapshot(snap)
    ..onTelemetry(rundownTelemetry(slide: 0));
  core.answer = (r) {
    if (!r.hasEditRundown()) return null;
    final next = r.editRundown.replace.deepCopy()..revision = r.editRundown.baseRevision + 1;
    show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    return Response(done: Done(id: next.id, revision: next.revision));
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  await t.sendKeyEvent(LogicalKeyboardKey.f12);
  await t.pumpAndSettle();
  core.sent.clear();
  core.requests.clear();
  await editBoard(t, pictures: false);
  await t.tap(find.text('Khotbah').first);
  await t.pumpAndSettle();
  for (final (label, value) in [('Speaker name', ' Pdt. Yohanes '), ('Title or topic', 'Hidup dalam kasih')]) {
    final field = find.descendant(of: find.byKey(ValueKey((label, 'talk'))), matching: find.byType(EditableText));
    await t.ensureVisible(field);
    await t.enterText(field, value);
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
  }
  final sent = [for (final r in core.requests) if (r.hasEditRundown()) r.editRundown];
  expect(sent.map((e) => e.baseRevision), [Int64.ONE, Int64(2)]);
  final card = sent.last.replace.segments[3].items.singleWhere((i) => i.id == 'talk');
  expect((card.speaker, card.topic), ('Pdt. Yohanes', 'Hidup dalam kasih'));
  final saved = show.lib.value.rundown('r1')!.segments[3].items.singleWhere((i) => i.id == 'talk');
  expect((saved.speaker, saved.topic), ('Pdt. Yohanes', 'Hidup dalam kasih'));
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

// Add content → Presentations → Speaker's laptop. Readiness marks the card until the gateway
// gives a code; the inspector then shows the code, and the card stays in the saved document.
Future<void> _laptopCard(WidgetTester t, _Recorder core, {required bool rundown}) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 75;
  final show = ShowController(core)..onSnapshot(rundown ? sundayRundownSnapshot() : snapshot());
  core.answer = (r) {
    if (r.hasEditRundown()) {
      final next = r.editRundown.replace.deepCopy()..revision = r.editRundown.baseRevision + 1;
      show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
      return Response(done: Done(id: next.id, revision: next.revision));
    }
    if (!r.hasEditPlaylist()) return null;
    final e = r.editPlaylist;
    show.onEvent(Event(playlistChanged: PlaylistChanged(id: e.id, revision: Int64(2), ops: e.ops)));
    return Response(done: Done(revision: Int64(2)));
  };
  Telemetry air() => rundown ? rundownTelemetry(slide: 0) : telemetry(id: 'b', slide: 0, item: 2);
  show.onTelemetry(air());
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  core.sent.clear();
  core.requests.clear();
  if (rundown) {
    await t.sendKeyEvent(LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    final add = find.byWidgetPredicate((w) => w is Pressable && w.semanticLabel == 'Add to Firman');
    await t.ensureVisible(add);
    await t.tap(add);
  } else {
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit2);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    await t.tap(find.text('Add content'));
    await t.pumpAndSettle();
    await t.tap(find.text('Songs')); // the category menu
    await t.pumpAndSettle();
    await t.tap(find.text('Presentations').last);
  }
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('addLaptop')));
  await t.pumpAndSettle();
  const name = "Speaker's laptop";
  if (rundown) {
    final sent = core.requests.where((r) => r.hasEditRundown()).single.editRundown;
    expect(sent.replace.segments.singleWhere((g) => g.id == 'g4').items.single.laptop, name);
    expect(show.lib.value.rundown('r1')!.segments.singleWhere((g) => g.id == 'g4').items.single.laptop, name);
    expect(find.text('No code yet'), findsOneWidget, reason: 'Readiness marks the card without a code');
  } else {
    final insert = core.requests.where((r) => r.hasEditPlaylist()).single.editPlaylist.ops.single.insert;
    expect(insert.item, PlaylistItem(laptop: name));
    expect(show.lib.value.playlist('pl')!.items[insert.index].laptop, name);
  }
  show.onTelemetry(air()..laptop = LaptopStatus(code: '4821', url: 'https://presenter.gkbj.org/laptop'));
  await t.pumpAndSettle();
  expect(find.textContaining('No code yet'), findsNothing);
  expect(find.text('4821'), findsOneWidget, reason: 'the inspector of the new card shows the code to type');
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

// Live shows the laptop beside its card. Disconnecting it on air asks first: the screens keep
// its last picture until the operator takes another card.
Future<void> _disconnectLaptop(WidgetTester t, _Recorder core) async {
  window(t, const Size(1920, 1032));
  core.protocolMinor = 75;
  final snap = snapshot();
  snap.playlists.single.items.add(PlaylistItem(laptop: "Speaker's laptop"));
  final card = snap.playlists.single.items.length - 1;
  final show = ShowController(core)..onSnapshot(snap);
  await t.pump();
  const url = 'https://presenter.gkbj.org/laptop';
  // The code on Stage has done its job once the laptop connects.
  const stage = 'Laptop: presenter.gkbj.org/laptop · code 4821';
  show.onTelemetry(telemetry(id: 'laptop', slide: 0, item: card)..stageMessage = stage
      ..laptop = LaptopStatus(code: '4821', url: url, state: LaptopState.LAPTOP_STATE_CONNECTING));
  core.sent.clear();
  show.onTelemetry(telemetry(id: 'laptop', slide: 0, item: card)..stageMessage = stage..laptop = LaptopStatus(code: '4821', url: url,
      state: LaptopState.LAPTOP_STATE_CONNECTED, width: 1920, height: 1080, fps: 60, sound: true));
  expect(core.sent, [LiveCommand(stageMessage: StageMessage())]);
  show.onTelemetry(telemetry(id: 'laptop', slide: 0, item: card)..laptop = LaptopStatus(code: '4821', url: url,
      state: LaptopState.LAPTOP_STATE_CONNECTED, width: 1920, height: 1080, fps: 60, sound: true));
  await t.pumpWidget(app(show));
  await t.pump();
  Finder panel(String text) => find.descendant(of: find.byType(LaptopConnect), matching: find.text(text));
  expect(panel('Laptop connected'), findsOneWidget);
  expect(find.text('Laptop connected'), findsWidgets, reason: 'its rundown row says it too');
  expect(find.text('1920×1080 · 60 fps · with sound'), findsOneWidget);
  expect(panel(stage), findsOneWidget, reason: 'connected, the page and the code shrink to one line');
  expect(panel('presenter.gkbj.org/laptop'), findsNothing);
  core.requests.clear();
  core.sent.clear();
  Iterable<Request> disconnects() => core.requests.where((r) => r.hasDisconnectLaptop());
  await t.tap(find.text('Disconnect laptop'));
  await t.pump(const Duration(milliseconds: 400));
  expect(find.text('Disconnect the laptop?'), findsOneWidget);
  await t.sendKeyEvent(LogicalKeyboardKey.escape);
  await t.pump(const Duration(milliseconds: 400));
  expect(find.text('Disconnect the laptop?'), findsNothing);
  expect(disconnects(), isEmpty);
  await t.tap(find.text('Disconnect laptop'));
  await t.pump(const Duration(milliseconds: 400));
  await t.tap(find.text('Disconnect laptop').last);
  await t.pump(const Duration(milliseconds: 400));
  expect(disconnects(), hasLength(1));
  show.onTelemetry(telemetry(id: 'laptop', slide: 0, item: card)..laptop = LaptopStatus(code: '4821', url: url));
  await t.pump();
  expect(panel('Waiting for the laptop'), findsOneWidget);
  expect(panel('presenter.gkbj.org/laptop'), findsOneWidget);
  expect(find.text('Disconnect laptop'), findsNothing);
  expect(core.sent, isEmpty, reason: 'the card stays on air');
  show.onTelemetry(telemetry(item: card)..laptop = LaptopStatus(code: '4821', url: url,
      state: LaptopState.LAPTOP_STATE_CONNECTED));
  await t.pumpAndSettle();
  expect(show.onAirItem, isNull);
  await t.tap(find.text('Disconnect laptop'));
  await t.pumpAndSettle();
  expect(disconnects(), hasLength(2));
  expect(find.text('Disconnect the laptop?'), findsNothing);
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

Future<void> _scripture(WidgetTester t, _Recorder core) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 71;
  final show = ShowController(core)
    ..onSnapshot(snapshot())
    ..onTelemetry(telemetry(slide: 2, item: 1));
  core.answer = (r) {
    if (r.hasListBibles()) {
      return Response(
        bibles: BibleList(
          bibles: [BibleInfo(abbreviation: 'TB', name: 'Terjemahan Baru')],
        ),
      );
    }
    if (r.hasLookupScripture()) {
      return Response(
        scripture: Scripture(
          bible: 'TB',
          label: 'Yohanes 3:16',
          verses: [Verse(book: 'Yohanes', chapter: 3, verse: 16, text: 'Example')],
        ),
      );
    }
    if (r.hasMakeScripture()) {
      return Response(
        presentation: PresentationDoc(presentation: reading(), revision: Int64.ONE),
      );
    }
    if (r.hasEditPlaylist()) {
      final e = r.editPlaylist;
      show.onEvent(
        Event(
          playlistChanged: PlaylistChanged(id: e.id, revision: Int64(2), ops: e.ops),
        ),
      );
      return Response(done: Done(revision: Int64(2)));
    }
    return null;
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  core.sent.clear();
  core.requests.clear();
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(LogicalKeyboardKey.keyK);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
  await t.tap(find.text('Find Scripture'));
  await t.pumpAndSettle();
  await t.enterText(find.descendant(of: find.byType(SearchPalette), matching: find.byType(EditableText)), 'yoh 3:16');
  await t.pump(const Duration(milliseconds: 100));
  await t.pumpAndSettle();
  for (final label in ['Verse numbers', 'Translation in reference']) {
    await t.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Verse format')));
    await t.pumpAndSettle();
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }
  Iterable<MakeScripture> calls() => core.requests.where((r) => r.hasMakeScripture()).map((r) => r.makeScripture);
  final preview = calls().last;
  expect(preview.preview && preview.verseNumbers && preview.translationInReference, isTrue);
  await t.tap(find.widgetWithText(MpButton, 'Add and cue'));
  await t.pumpAndSettle();
  final save = calls().singleWhere((m) => !m.preview);
  expect(save, preview.deepCopy()..clearPreview());
  expect(core.sent, isEmpty);
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
}

// Start from the app, perform the action and assert its specific effect. The
// harness also requires the advertised field to occur on a real outgoing message.
final _scenarios = <String, Future<void> Function(WidgetTester, _Recorder)>{
  'Item.speaker': _speaker,
  'Item.laptop': (t, c) => _laptopCard(t, c, rundown: true),
  'PlaylistItem.laptop': (t, c) => _laptopCard(t, c, rundown: false),
  'Request.disconnectLaptop': _disconnectLaptop,
  'OutputScreen.key': (t, c) async => c.requests.addAll(await switcherColour(t)),
  'Item.sungLanguage': (t, c) => _instruction(t, c, reading: false),
  'Item.liturgyText': (t, c) => _instruction(t, c, reading: true),
  'MakeScripture.verseNumbers': _scripture,
  'LookInfo.directions': (t, c) async => c.requests.addAll(await songDynamics(t)),
  'LookInfo.slideMotions': (t, c) async => c.requests.addAll(await lyricMotion(t)),
  'TextMotion.entrance.ENTRANCE_CAROUSEL': (t, c) async => c.requests.addAll(await scrollingLyrics(t)),
  'Shape.style': (t, c) async => c.requests.addAll(await presetElements(t)),
  'ScreenDesign.translationAbove': (t, c) async => c.requests.addAll(await lyricStyles(t)),
  'TextBox.group': (t, c) async => c.requests.addAll(await designedElements(t)),
  'Settings.controllers': (t, c) async => c.requests.addAll(await controllerKeys(t)),
  'Settings.cameras': (t, c) async => c.requests.addAll(await cameraBehindLyrics(t)),
  'Request.inspectMusicLink': (t, c) => segmentMusic(t, c, c.requests),
  'Request.fontSamples': (t, c) async => c.requests.addAll(await fontPicker(t)),
  'EditRundown.delete': (t, c) => _deleteDocument(t, c, 'rundown'),
  'Rundown.deleteRequestedBy': _deleteRequest,
  'EditTemplate.delete': (t, c) => _deleteDocument(t, c, 'template', indonesian: true),
  'PresentationOp.delete': (t, c) => _deleteDocument(t, c, 'source'),
  'Presentation.lyricsUnchecked': (t, c) => _offlineSong(t, c, checked: false),
  'PresentationOp.lyricsChecked': (t, c) => _offlineSong(t, c, checked: true),
  'ImportMedia.upload': _webBackground,
  'Request.editBackground': _background,
  'ApplyFixes.ids': _firewall,
  'LiveCommand.showBackground': (tester, core) async {
    window(tester, const Size(1920, 1032));
    core.protocolMinor = 82;
    final show = ShowController(core)..onSnapshot(snapshot());
    await tester.pump();
    show.onTelemetry(telemetry(slide: 2, item: 1)..backgroundHidden = true);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    core.sent.clear();
    await tester.tap(find.widgetWithText(MpButton, 'Background off'));
    await tester.pumpAndSettle();
    expect(core.sent.single.hasShowBackground(), isTrue);
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(MpButton, 'Background off'), findsNothing, reason: 'the booth reports the background back');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  },
  'Request.importSongs': importSongs,
  'Request.importBible': importBible,
  'LiveCommand.standby': (tester, core) async {
    window(tester, const Size(1920, 1032));
    core.protocolMinor = 74;
    final show = ShowController(core)..onSnapshot(snapshot());
    await tester.pump();
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.sent.clear();
    Future<void> menu() async {
      await tester.tap(find.byWidgetPredicate((w) => w is MpActionMenu && w.label == 'More screen controls'));
      await tester.pumpAndSettle();
    }
    // No logo is chosen: the menu names what the screens will show.
    await menu();
    await tester.tap(find.text('Black screen'));
    await tester.pumpAndSettle();
    expect(core.sent.single.standby, isTrue);
    show.onTelemetry(telemetry(slide: 2, item: 1)..standby = true);
    await tester.pumpAndSettle();
    expect(find.text('Live'), findsOneWidget, reason: 'only the workspace name; the cue says what the screens show');
    expect(find.text('Black screen'), findsWidgets);
    show.onTelemetry(telemetry(slide: 2, item: 1)..standby = true..standbyLogo = true);
    await tester.pumpAndSettle();
    expect(find.text('Logo'), findsWidgets, reason: 'the booth reports the logo, also to the Web');
    expect(find.text('Black screen'), findsNothing);
    // Next ends it and stays on the same slide.
    await tester.tap(find.text('Show again'));
    await tester.pump();
    expect(core.sent.last.standby, isFalse);
    show.onTelemetry(telemetry(slide: 2, item: 1)..standby = true);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f7);
    await tester.pump();
    expect(core.sent.last.standby, isFalse);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  },
  'Settings.standbyPicture': (tester, core) async {
    window(tester, const Size(1920, 1032));
    core.protocolMinor = 74;
    var info = SetupInfo(settings: Settings(standbyPicture: 'media/Church logo.png', operator: OperatorSettings(language: 'en')));
    core.answer = (r) => r.hasGetSetup() ? Response(setup: info)
        : r.hasSetSettings() ? Response(setup: info = info.deepCopy()..settings = r.setSettings.settings) : null;
    final show = ShowController(core)..onSnapshot(snapshot());
    await tester.pump();
    await tester.pumpWidget(app(show));
    await tester.pump();
    Future<void> openSettings() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.comma);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await openSettings();
    expect(find.text('Church logo.png'), findsOneWidget);
    await tester.tap(find.text('Use black'));
    await tester.pump();
    expect(info.settings.standbyPicture, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(seconds: 1));
    await openSettings();
    final row = find.ancestor(of: find.text('Logo on the screens'), matching: find.byType(FieldRow));
    expect(find.descendant(of: row, matching: find.text('Black screen')), findsOneWidget, reason: 'the saved choice after reopening');
    expect(find.text('Use black'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  },
  'LiveCommand.goSlide': (tester, core) async {
    window(tester, const Size(1920, 1032));
    final show = ShowController(core)..onSnapshot(snapshot());
    await tester.pump();
    show.onTelemetry(telemetry(slide: 2, item: 1));
    await tester.pumpWidget(app(show));
    await tester.pump();
    core.requests.clear();
    core.sent.clear();
    await tester.tap(find.byWidgetPredicate((w) => w is SlideTile && w.tally == Tally.live));
    await tester.pump();
    expect(core.sent.single.goSlide.presentationId, 'a');
    expect(core.sent.single.goSlide.index, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  },
};

Set<String> _surface() {
  final keys = <String>{};
  final seen = <String>{};
  void visit(GeneratedMessage message) {
    final info = message.info_;
    if (!seen.add(info.messageName)) return;
    for (final field in info.fieldInfo.values) {
      final key = '${info.messageName}.${field.name}';
      keys.add(key);
      for (final value in field.enumValues ?? const <ProtobufEnum>[]) {
        keys.add('$key.${value.name}');
      }
      if (field.subBuilder case final create?) visit(create());
    }
  }

  visit(Request());
  for (final path in ['api/src/lib.rs', 'core/src/cue.rs']) {
    final source = File('../$path').readAsStringSync();
    final body = source.split('pub enum Command {')[1].split('\n}').first;
    for (final match in RegExp(r'^    ([A-Z]\w+)', multiLine: true).allMatches(body)) {
      keys.add('$path.${match[1]}');
    }
  }
  return keys;
}

Iterable<String> _sent(GeneratedMessage message) sync* {
  final info = message.info_;
  for (final field in info.fieldInfo.values) {
    final key = '${info.messageName}.${field.name}';
    if (!field.isRepeated && !message.hasField(field.tagNumber)) continue;
    final value = message.getField(field.tagNumber);
    final values = field.isRepeated ? value as Iterable : [value];
    for (final child in values) {
      yield key;
      if (child is ProtobufEnum) yield '$key.${child.name}';
      if (child is GeneratedMessage) yield* _sent(child);
    }
  }
}

void main() {
  setUpAll(loadFonts);
  test('Every core input has an operator scenario or a reviewed disposition', () {
    final remaining = _surface();
    final baseline = File('../contracts/presenter/0.4.8.txt').readAsLinesSync();
    // A freshly generated inventory would let a missing UI ship unnoticed.
    expect(
      sha256.convert(utf8.encode(baseline.join('\n'))).toString(),
      '7f719e60693f2e219637820fdddf479b48016702c9b9993b565642d71ac8ef77',
      reason: 'Do not extend the historical inventory. Register a new operator scenario.',
    );
    final sources = <String, String>{};
    final historical = <String>{};
    final gaps = <String>{};
    for (final line in baseline) {
      if (line.startsWith('#') || line.isEmpty) continue;
      final parts = line.split(' ');
      final key = parts[1];
      switch (parts.first) {
        case 'data' || 'enum' || 'rust':
          for (final name in parts.skip(2)) {
            expect(historical.add('$key.$name'), isTrue, reason: line);
          }
        case 'gap' || 'via' || 'route':
          expect(historical.add(key), isTrue, reason: line);
          if (parts.first == 'gap') gaps.add(key);
          if (parts.first == 'route' && !_scenarios.containsKey(key)) {
            final path = parts[2];
            final source = sources.putIfAbsent(path, () => File('lib/$path').readAsStringSync());
            expect(
              source,
              contains(parts.skip(3).join(' ')),
              reason: 'Lost $key in $path. Prove the new operator path.',
            );
          }
        default:
          fail('Unknown inventory entry $line');
      }
    }
    expect(historical.difference(remaining), isEmpty, reason: 'Removed or renamed core inputs');
    final excluded = {..._importOnly, ..._retired, ..._pending};
    final proved = {..._scenarios.keys, ..._alsoSent.values.expand((fields) => fields)};
    expect(excluded.difference(gaps), isEmpty, reason: 'Only classify historical gaps here.');
    expect(_alsoSent.keys, everyElement(isIn(_scenarios.keys)));
    expect(proved.intersection(excluded), isEmpty, reason: 'Review the owner decision before adding an editor.');
    expect(gaps.difference({...excluded, ...proved}), isEmpty, reason: 'A resolved gap lost its UI scenario.');
    for (final key in proved) {
      expect(remaining.remove(key), isTrue, reason: 'Unknown scenario $key');
    }
    remaining.removeAll(historical);
    _commands.forEach((key, scenario) {
      expect(key, contains('.rs.'));
      expect(_scenarios, contains(scenario), reason: key);
      expect(remaining.remove(key), isTrue, reason: 'Unknown command $key');
    });
    _internal.forEach((key, reason) {
      expect(reason.trim(), isNotEmpty, reason: key);
      expect(remaining.remove(key), isTrue, reason: 'Unnecessary exception $key');
    });
    expect(remaining, isEmpty, reason: 'Add operator scenarios or explain internal consumers. Keep 0.4.8 fixed.');
  });
  _scenarios.forEach((key, perform) {
    testWidgets('Operator sends $key', (tester) async {
      final core = _Recorder();
      await perform(tester, core);
      expect(core.requests.expand(_sent), containsAll([key, ...?_alsoSent[key]]));
    });
  });
}
