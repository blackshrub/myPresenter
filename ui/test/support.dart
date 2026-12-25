// Shared test pieces: a fake core that records commands and answers like the real one, a small
// synthetic library (no copyrighted lyrics), fonts for goldens, and a window-size helper.
import 'dart:async';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Action, Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/app.dart';
import 'package:mypresenter_ui/design/widgets.dart' show MpButton;
import 'package:mypresenter_ui/show/slide_tile.dart';
import 'package:mypresenter_ui/state/show.dart';

/// Selawik, Microsoft's open Segoe UI substitute (OFL), stands in for Segoe UI Variable in goldens.
Future<void> loadFonts() async {
  for (final family in ['Segoe UI Variable Text', 'Segoe UI Variable Display']) {
    final loader = FontLoader(family);
    for (final f in ['selawk.ttf', 'selawksb.ttf', 'selawkb.ttf']) {
      loader.addFont(File('test/fonts/$f').readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }
}

Slide slide(String id, String text, {bool enabled = true, List<Action> actions = const []}) => Slide(
  id: id,
  enabled: enabled,
  elements: [if (text.isNotEmpty) Element(text: TextBox(text: text))],
  actions: actions,
);

Group group(String id, String name, List<Slide> slides, {List<double>? color}) =>
    Group(id: id, name: name, slides: slides, color: color ?? const []);

/// Song A: Verse 1 (2 slides), Chorus (2), Verse 2 (2, the second disabled), Chorus again, Bridge.
Presentation songA() => Presentation(
  id: 'a',
  name: 'Lagu Pembuka',
  library: 'Song',
  groups: [
    group('a-v1', 'Verse 1', [
      slide('a1', 'Baris satu bait pertama\nBaris dua bait pertama', actions: [Action(audienceLook: 'Lirik')]),
      slide('a2', 'Baris tiga bait pertama\nBaris empat bait pertama'),
    ], color: [0, 0.47, 0.8, 1]),
    group('a-c', 'Chorus', [slide('a3', 'Baris satu chorus\nBaris dua chorus'), slide('a4', 'Baris tiga chorus\nBaris empat chorus')], color: [0.8, 0, 0.31, 1]),
    group('a-v2', 'Verse 2', [slide('a5', 'Baris satu bait kedua'), slide('a6', 'Slide yang dimatikan', enabled: false)], color: [0, 0.47, 0.8, 1]),
    group('a-b', 'Bridge', [slide('a7', 'Baris satu bridge\nBaris dua bridge')], color: [0.46, 0, 0.8, 1]),
  ],
  arrangements: [
    Arrangement(id: 'arr', name: 'Minggu', groups: ['a-v1', 'a-c', 'a-v2', 'a-c', 'a-b']),
  ],
  selectedArrangement: 'arr',
  transition: Transition(name: 'Fade Gray', duration: 0.4),
);

Presentation songB() => Presentation(
  id: 'b',
  name: 'Lagu Kedua',
  library: 'Song',
  groups: [
    group('b-v', 'Verse', [slide('b1', 'Lagu kedua baris satu'), slide('b2', 'Lagu kedua baris dua')]),
    group('b-c', 'Chorus', [slide('b3', 'Lagu kedua chorus')]),
  ],
);

Presentation reading() => Presentation(
  id: 'r',
  name: 'Bacaan Alkitab',
  library: 'Ayat',
  groups: [group('r-g', 'Group', [slide('r1', 'Ayat satu'), slide('r2', 'Ayat dua'), slide('r3', 'Ayat tiga')])],
);

final docs = {for (final p in [songA(), songB(), reading()]) p.id: p};

int slideCount(Presentation p) {
  final order = p.hasSelectedArrangement()
      ? p.arrangements.first.groups.map((g) => p.groups.firstWhere((x) => x.id == g))
      : p.groups;
  return order.fold(0, (n, g) => n + g.slides.length);
}

PlaylistItem item(Presentation p) =>
    PlaylistItem(presentation: PresentationItem(name: p.name, presentationId: p.id));

Snapshot snapshot() => Snapshot(
  seq: Int64(1),
  presentations: [
    for (final p in docs.values)
      PresentationSummary(id: p.id, name: p.name, library: p.library, revision: Int64(1), slides: slideCount(p)),
  ],
  playlists: [
    PlaylistNode(
      id: 'pl',
      name: 'Ibadah Minggu',
      revision: Int64(1),
      items: [
        PlaylistItem(header: 'Persiapan'),
        item(songA()),
        item(songB()),
        PlaylistItem(header: 'Firman'),
        item(reading()),
        PlaylistItem(presentation: PresentationItem(name: 'Hilang dari pustaka', presentationId: 'gone')),
      ],
    ),
  ],
  screens: [
    ScreenInfo(id: 'scr', name: 'Screen'),
    ScreenInfo(id: 'bc', name: 'Broadcast'),
    ScreenInfo(id: 'bg', name: 'BG Only'),
    ScreenInfo(id: 'st', name: 'Stage Screen', stage: true),
  ],
  looks: ['Lirik', 'Ayat', 'Khotbah', 'Not Show Broadcast', 'Lirik 1', 'Kinetic'],
  timers: ['P&W', 'Khotbah'],
  stageLayouts: ['Multiview', 'Full', 'Slide', 'Lirik'],
  audioPlaylists: [
    PlaylistNode(
      id: 'au',
      name: 'Walk-in',
      items: [
        PlaylistItem(media: MediaItem(name: 'Piano 01', path: r'D:\Audio\Piano 01.mp3')),
        PlaylistItem(media: MediaItem(name: 'Piano 02', path: r'D:\Audio\Piano 02.mp3')),
      ],
    ),
  ],
);

/// Records live commands. Answers at once unless [hold] is set; then [release] answers them.
class FakeCore implements Core {
  @override
  String session = 'test';
  @override
  int protocolMinor = 10;
  @override
  final ValueNotifier<Link> link = ValueNotifier(Link.ok);
  @override
  final ValueNotifier<Duration?> roundTrip = ValueNotifier(const Duration(milliseconds: 2));
  final sent = <LiveCommand>[];
  var hold = false;
  final _held = <Completer<Response>>[];

  @override
  Future<Response> live(LiveCommand c) {
    sent.add(c);
    if (link.value == Link.lost) {
      return Future.error(CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'not connected'));
    }
    if (hold) {
      final done = Completer<Response>();
      _held.add(done);
      return done.future;
    }
    return Future.value(Response(done: Done()));
  }

  void release() {
    for (final d in _held) {
      d.complete(Response(done: Done()));
    }
    _held.clear();
  }

  /// Answers requests the fake does not know (suggestions, a song proposal) when set.
  Response? Function(Request)? answer;
  /// The same for an answer that takes its time.
  Future<Response>? Function(Request)? later;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (later?.call(r) case final res?) return res;
    if (answer?.call(r) case final res?) return res;
    if (r.hasGetPresentation()) {
      final p = docs[r.getPresentation.id];
      if (p == null) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, 'no presentation');
      return Response(presentation: PresentationDoc(presentation: p, revision: Int64(1)));
    }
    return Response(done: Done());
  }
}

/// A controller on a fake core with the synthetic library loaded and its documents fetched.
Future<(ShowController, FakeCore)> loaded(WidgetTester tester) async {
  final core = FakeCore();
  final show = ShowController(core)..onSnapshot(snapshot());
  core.sent.clear(); // the playlist selection
  await tester.pump();
  return (show, core);
}

Telemetry telemetry({
  String id = 'a',
  int? slide,
  int? item,
  String? look = 'Lirik',
  List<TimerState>? timers,
  String? message,
  String? audio,
  List<String> props = const [],
  String? background,
  List<OutputState>? outputs,
}) => Telemetry(
  presentationId: id,
  slide: slide,
  slides: docs[id] == null ? 0 : slideCount(docs[id]!),
  playlist: 'pl',
  playlistItem: item,
  look: look,
  timers: timers ?? [TimerState(name: 'P&W', remaining: 1500), TimerState(name: 'Khotbah', remaining: 2100)],
  stageMessage: message,
  audio: audio,
  props: props,
  background: background,
  stageLayouts: [StageLayoutState(screenId: 'st', layout: 'Lirik')],
  outputs:
      outputs ??
      [
        OutputState(screenId: 'scr', receivers: 1, program: true),
        OutputState(screenId: 'bc', receivers: 1),
        OutputState(screenId: 'bg', receivers: 0),
      ],
);

/// Sets the test window in epx at device pixel ratio 1, with a Windows text size.
/// A tooltip that names [name]: tooltips say "Name. What happens." (docs/ui/copy.md#tooltips).
bool tipNamed(String? tooltip, String name) => tooltip == name || (tooltip?.startsWith('$name. ') ?? false);

/// Opens the rundown in Edit as pictures or as a list. A window of 1200 px or more starts with pictures.
Future<void> editBoard(WidgetTester tester, {required bool pictures}) async {
  final view = find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, pictures ? 'Show pictures' : 'Show list'));
  if (view.evaluate().isEmpty) return;
  await tester.tap(view);
  await tester.pumpAndSettle();
}

/// The slides of the open card in Live, without the picture of the next slide beside them.
Finder gridSlides([int? index]) => find.descendant(of: find.byType(GridView),
    matching: find.byWidgetPredicate((w) => w is SlideTile && (index == null || w.slide.index == index)));

void window(WidgetTester tester, Size size, {double text = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget app(ShowController show, {Locale locale = const Locale('en')}) =>
    MpApp(show: show, locale: locale, animationsOff: () => false);

/// A Sunday rundown in six segments (layout v2 goldens and the live-safety tests): pictures and a
/// video before the service, songs and a reading in Praise & Worship, a stage note in Firman.
const sundayItems = <String>['hdr', 'pic', 'hdr', 'vid', 'hdr', 'a', 'r', 'b', 'hdr', 'note', 'r', 'hdr', 'b', 'hdr', 'pic2'];
Snapshot sundaySnapshot() {
  final s = snapshot();
  final heads = ['Pre-service', 'Opening', 'Praise & Worship', 'Firman', 'Penutup', 'Pengumuman'];
  var h = 0;
  s.playlists
    ..clear()
    ..add(
      PlaylistNode(
        id: 'pl',
        name: 'Ibadah Minggu · 13 Des 2026',
        revision: Int64(1),
        items: [
          for (final k in sundayItems)
            switch (k) {
              'hdr' => PlaylistItem(header: heads[h++]),
              'pic' => PlaylistItem(media: MediaItem(name: 'welcome.jpg', path: r'D:\Media\welcome.jpg')),
              'pic2' => PlaylistItem(media: MediaItem(name: 'Pengumuman 01.jpg', path: r'D:\Media\Pengumuman 01.jpg')),
              'vid' => PlaylistItem(media: MediaItem(name: 'Visi New 2.mp4', path: r'D:\Media\Visi New 2.mp4')),
              'note' => PlaylistItem(stageNote: 'Pengkhotbah naik mimbar'),
              _ => item(docs[k]!),
            },
        ],
      ),
    );
  return s;
}

/// The index of the [n]th rundown item that is the presentation [id].
int sundayIndex(String id, [int n = 0]) => [for (final (i, k) in sundayItems.indexed) if (k == id) i][n];

/// A controller on a fake core with the Sunday rundown.
Future<(ShowController, FakeCore)> loadedSunday(WidgetTester tester) async {
  final core = FakeCore();
  final show = ShowController(core)..onSnapshot(sundaySnapshot());
  core.sent.clear();
  await tester.pump();
  return (show, core);
}

/// The Sunday as a rundown made from the template "Ibadah Minggu" (core with rundowns): Pre-service
/// and Opening hold the template's items, the rest are the rundown's own; Firman receives decks and
/// Pengumuman pictures.
Snapshot sundayRundownSnapshot() {
  final s = snapshot()..playlists.clear();
  Item pres(String id, Presentation p, {bool tpl = false}) => Item(
    id: id,
    level: tpl ? ItemLevel.ITEM_LEVEL_TEMPLATE : ItemLevel.ITEM_LEVEL_RUNDOWN,
    presentation: PresentationItem(name: p.name, presentationId: p.id),
  );
  Item media(String id, String name, {bool tpl = false}) => Item(
    id: id,
    level: tpl ? ItemLevel.ITEM_LEVEL_TEMPLATE : ItemLevel.ITEM_LEVEL_RUNDOWN,
    media: MediaItem(name: name, path: 'D:\\Media\\$name'),
  );
  final segs = [
    Segment(id: 'g1', name: 'Pre-service', fromTemplate: true, items: [media('i1', 'welcome.jpg', tpl: true)]),
    Segment(id: 'g2', name: 'Opening', fromTemplate: true, items: [media('i2', 'Visi New 2.mp4', tpl: true)]),
    Segment(id: 'g3', name: 'Praise & Worship', items: [pres('i3', songA()), pres('i4', reading()), pres('i5', songB())]),
    Segment(id: 'g4', name: 'Firman', receives: Receives.RECEIVES_DECKS),
    Segment(id: 'g5', name: 'Penutup', items: [pres('i6', songB())]),
    Segment(id: 'g6', name: 'Pengumuman', receives: Receives.RECEIVES_ANNOUNCEMENTS, items: [media('i7', 'Pengumuman 01.jpg')]),
  ];
  s.templates.add(
    Template(
      id: 't1',
      name: 'Ibadah Minggu',
      revision: Int64(1),
      segments: [
        for (final g in segs)
          Segment(id: g.id, name: g.name, receives: g.receives, items: [for (final it in g.items) if (it.level == ItemLevel.ITEM_LEVEL_TEMPLATE) it.deepCopy()..clearLevel()]),
      ],
    ),
  );
  s.rundowns.add(Rundown(id: 'r1', name: 'Ibadah Minggu', date: '2026-12-13', templateId: 't1', revision: Int64(1), segments: segs));
  s.rundowns.add(Rundown(id: 'old', name: 'IBADAH', archived: true, revision: Int64(1), segments: [Segment(id: 'o1', items: [pres('o2', songB())])]));
  return s;
}

/// A controller on a fake core with the Sunday rundown selected.
Future<(ShowController, FakeCore)> loadedRundown(WidgetTester tester, {FakeCore? fake}) async {
  final core = fake ?? FakeCore();
  final show = ShowController(core)..onSnapshot(sundayRundownSnapshot());
  core.sent.clear();
  await tester.pump();
  return (show, core);
}

/// Telemetry for the rundown: [item] is the item id at the live position, [done] the done marks.
Telemetry rundownTelemetry({
  String id = 'a',
  int? slide,
  String item = 'i3',
  List<String> done = const ['i1', 'i2'],
  String? message,
  String? audio,
  List<String> props = const [],
}) =>
    telemetry(id: id, slide: slide, message: message, audio: audio, props: props)
      ..clearPlaylist()
      ..clearPlaylistItem()
      ..rundown = 'r1'
      ..progress = RundownProgress(itemId: item, done: done, run: 1);
