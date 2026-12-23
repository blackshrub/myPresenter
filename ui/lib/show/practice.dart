import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;

import '../api/client.dart' show Link, CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../editors/canvas.dart';
import '../editors/draw.dart';
import '../editors/look_editor.dart' show OutputBoxFields;
import '../l10n/strings.dart';
import '../plan/check.dart';
import '../plan/plan.dart';
import '../platform/window_frame.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../settings/setup.dart' show serviceOn;
import '../state/show.dart';
import '../state/verse_pages.dart';
import 'air_pane.dart' show Clears;
import 'chrome.dart' show GridCell, GridRow;
import 'keys.dart';
import 'playlist_pane.dart';
import 'search.dart';
import 'service_map.dart';
import 'slides_pane.dart';

enum _Exercise { song, verse, file, layout, restart }

/// No control of the booth. Practice owns a separate overlay so all menus,
/// keyboards and dialogs go away together if another operator starts Live.
class PracticeScreen extends StatefulWidget {
  const PracticeScreen({super.key, required this.booth, required this.onClose, this.onFinished, this.returnToSetup = false});
  final bool returnToSetup;
  final ValueNotifier<Air> booth;
  final VoidCallback onClose;
  /// The last lesson is done.
  final VoidCallback? onFinished;

  @override
  State<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends State<PracticeScreen> {
  var _exercise = _Exercise.song;
  var _attempt = 0;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _stopped = serviceOn(widget.booth.value);
    widget.booth.addListener(_boothChanged);
  }

  void _boothChanged() {
    if (!_stopped && serviceOn(widget.booth.value)) setState(() => _stopped = true);
  }

  @override
  void dispose() {
    widget.booth.removeListener(_boothChanged);
    super.dispose();
  }

  void _start(_Exercise exercise) => setState(() {
    _exercise = exercise;
    _attempt++;
  });

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    if (_stopped) {
      // Require an explicit return. Space must never advance the real rundown.
      return CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): widget.onClose},
        child: Focus(autofocus: true, child: ColoredBox(
          color: t.c.bgPanel,
          child: Center(child: Padding(padding: const EdgeInsets.all(MpSpace.s4), child: Column(mainAxisSize: MainAxisSize.min, children: [
            Semantics(liveRegion: true, child: Text(s.practiceBoothLive, style: t.body, textAlign: TextAlign.center)),
            const SizedBox(height: MpSpace.s3),
            MpButton(icon: MpIcons.right, label: s.backToLive, tooltip: s.backToLiveTip, kind: ButtonKind.primary, onPressed: widget.onClose),
          ]))),
        )),
      );
    }
    return Overlay(key: ValueKey(_attempt), initialEntries: [
      OverlayEntry(builder: (context) => _Lesson(exercise: _exercise, onClose: widget.onClose, onFinished: widget.onFinished, onStart: _start, returnToSetup: widget.returnToSetup)),
    ]);
  }
}

class _Lesson extends StatefulWidget {
  const _Lesson({required this.exercise, required this.onClose, required this.onFinished, required this.onStart, required this.returnToSetup});
  final bool returnToSetup;
  final _Exercise exercise;
  final VoidCallback onClose;
  final VoidCallback? onFinished;
  final ValueChanged<_Exercise> onStart;

  @override
  State<_Lesson> createState() => _LessonState();
}

class _LessonState extends State<_Lesson> {
  final _size = ValueNotifier(1);
  final _reveal = ValueNotifier<int?>(null);
  final _keys = FocusNode(debugLabel: 'practice');
  final _canvas = GlobalKey<EditCanvasState>();
  Rect _lyrics = const Rect.fromLTWH(160, 780, 1600, 200);
  bool _applied = false;
  bool _search = false;
  bool _chorus = false;
  bool _cleared = false;
  late final _core = _PracticeCore(S.of(context), widget.exercise);
  late final _show = _core.show..air.addListener(_track);
  late final _plan = PlanController(_show)..runCheck();

  /// The second service shows the first slide of the first song: the end of the last lesson.
  bool get _restarted => widget.exercise == _Exercise.restart && _show.run.value > 1 &&
      _show.air.value.presentationId == _core.song.id && _show.air.value.slide == 0;

  void _track() {
    final air = _show.air.value;
    if (air.slide == 2 || air.slide == 4) _chorus = true;
    if (air.slide == null && _chorus) _cleared = true;
    if (_restarted) widget.onFinished?.call();
  }

  @override
  void dispose() {
    _show.air.removeListener(_track);
    if (widget.exercise == _Exercise.file) _plan.dispose();
    _size.dispose();
    _reveal.dispose();
    _keys.dispose();
    _core.link.dispose();
    _core.roundTrip.dispose();
    super.dispose();
  }

  void _palette(bool open) {
    setState(() => _search = open);
    if (!open) _keys.requestFocus();
  }

  Future<void> _findFile() async {
    final s = S.of(context);
    final use = await confirm(Overlay.of(context), title: _PracticeCore.filename, body: s.practiceFileSample,
        keep: s.editCancel, act: s.practiceFileUse);
    if (!mounted || !use) return;
    final next = _core.rundown.deepCopy()..segments.first.items.first.media.path = 'practice/${_PracticeCore.filename}';
    await _show.editRundown(next);
    if (mounted) await _plan.runCheck();
  }

  /// A wide window has the instruction beside the exercise. A narrow one has it above the slides.
  Widget _header(S s, MpTheme t, {bool guide = false}) {
    final names = [s.practiceSongs, s.practiceVerse, s.practiceFile, s.practiceLayout, s.practiceRestart];
    return Padding(padding: const EdgeInsets.all(MpSpace.s2), child: LayoutBuilder(builder: (context, box) {
      final title = Row(mainAxisSize: MainAxisSize.min, children: [
        const MpIcon(MpIcons.play),
        const SizedBox(width: MpSpace.s2),
        Flexible(child: Text(s.practiceNoOutput, style: t.body)),
      ]);
      final menu = ChoiceMenu<_Exercise>(
        label: s.practiceLesson, selected: widget.exercise,
        values: [for (final e in _Exercise.values) (e, '${e.index + 1}. ${names[e.index]}')],
        onSelect: widget.onStart,
      );
      final compact = box.maxWidth < 750 * t.textScale;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (!compact) ...[title, const SizedBox(width: MpSpace.s4)],
          if (guide) ...[
            SizedBox(width: 360 * t.textScale, child: menu),
            const SizedBox(width: MpSpace.s4),
            Expanded(child: _instruction(s, t, inline: true)),
            const SizedBox(width: MpSpace.s3),
          ] else Expanded(child: compact ? title : Align(alignment: Alignment.centerLeft,
              child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 360 * t.textScale), child: menu))),
          MpButton(icon: MpIcons.reset, tooltip: s.practiceAgainTip, kind: ButtonKind.quiet,
              large: true, onPressed: () => widget.onStart(widget.exercise)),
          const SizedBox(width: MpSpace.s1),
          MpButton(icon: widget.returnToSetup ? MpIcons.left : MpIcons.x,
            label: widget.returnToSetup && !compact ? s.frReturnSetup : null,
            tooltip: widget.returnToSetup ? s.frReturnSetupTip : s.practiceCloseTip, kind: ButtonKind.quiet, large: true, onPressed: widget.onClose),
        ]),
        if (compact) menu,
      ]);
    }));
  }

  Widget _workspace(S s, MpTheme t) {
    switch (widget.exercise) {
      case _Exercise.layout:
        final canvas = EditCanvas(
          key: _canvas, label: s.edCanvasLabel(1920, 1080), size: const Size(1920, 1080),
          selected: 0, safe: !_applied, clean: _applied, editable: !_applied,
          under: [Positioned.fill(child: ColoredBox(color: t.c.bgMat))],
          items: [CanvasItem(rect: _lyrics, label: s.edLyricPosition,
            child: DrawText(TextBox(rect: [_lyrics.left, _lyrics.top, _lyrics.width, _lyrics.height], text: s.practiceLine3, font: 'Noto Sans', bold: true, size: 96, color: [1, 1, 1, 1],
                valign: VAlign.V_ALIGN_MIDDLE)))],
          onRect: (_, r, _) => setState(() => _lyrics = r),
        );
        final fields = OutputBoxFields(canvas: _canvas, rect: _lyrics, onChanged: _applied ? null : (r) => setState(() => _lyrics = r));
        return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 660 * t.textScale && box.maxHeight > box.maxWidth * 0.7) {
            return Column(children: [
              Expanded(child: canvas),
              const SizedBox(height: MpSpace.s3),
              Flexible(child: SingleChildScrollView(child: fields)),
            ]);
          }
          return Row(children: [
            Expanded(child: canvas),
            const SizedBox(width: MpSpace.s3),
            SizedBox(width: (254 * t.textScale).clamp(0, box.maxWidth * 0.5), child: SingleChildScrollView(child: fields)),
          ]);
        }));
      case _Exercise.file:
        return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 620), child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3), child: Text(s.planCheck, style: t.subtitle)),
            _instruction(s, t),
            Flexible(child: LayoutBuilder(builder: (context, box) => CheckPanel(
              plan: _plan, maxHeight: box.maxHeight, showClose: false,
              canJump: false, showOutputStatus: false, repairMedia: (_, _) => _findFile,
            ))),
          ],
        )));
      case _Exercise.song || _Exercise.verse || _Exercise.restart:
        return LayoutBuilder(builder: (context, box) {
          final side = _side(box, t);
          final width = (box.maxWidth * 0.255).clamp(288.0, 408.0);
          final grid = Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (box.maxWidth > 610) SizedBox(width: (220 * t.textScale).clamp(180, box.maxWidth * 0.3),
                child: RundownRail(show: _show, reveal: _reveal)),
            Expanded(child: SlidesPane(show: _show, tileSize: _size)),
          ]);
          if (!side) {
            return Column(children: [
              Row(children: [
                if (box.maxWidth > 660 && box.maxHeight > 570) SizedBox(width: 182, child: _display(s, t, label: false)),
                Expanded(child: _instruction(s, t)),
              ]),
              Expanded(child: grid),
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: grid),
            SizedBox(width: width, child: ColoredBox(
              color: t.c.bgBase,
              child: Align(alignment: Alignment.topCenter, child: _display(s, t)),
            )),
          ]);
        });
    }
  }

  bool _side(BoxConstraints box, MpTheme t) => box.maxWidth >= 1060 && box.maxWidth > 820 * t.textScale;

  /// Next and Clear all, where Live has them.
  Widget _bottomBar() => LayoutBuilder(builder: (context, box) => GridRow(height: MpHeight.strip, top: true, lines: 2, children: [
    GridCell(child: Watch([
      _show.lib, _show.songOrderVersion, _show.playlistId, _show.viewed, _show.air, _show.cue, _show.pending, _show.sentShowing,
      _show.docsVersion, _show.temp, _show.advance, _show.run, _show.done, _show.core.link,
    ], (_) => LiveNextCue(show: _show))),
    GridCell(width: (box.maxWidth * .255).clamp(200.0, 408.0), left: true, child: Clears(show: _show)),
  ]));

  Widget _display(S s, MpTheme t, {bool label = true}) => Watch([_show.air, _show.docsVersion], (context) {
    final air = _show.air.value;
    final words = air.slide == null ? '' : _show.orderOf(air.item, air.presentationId).elementAtOrNull(air.slide!)?.text ?? '';
    return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (label) ...[
        Row(children: [
          Expanded(child: Text(s.practiceDisplay, style: t.bodyStrong)),
          if (words.isEmpty && air.presentationId.isNotEmpty) Text(s.cleared, style: t.caption),
        ]),
        const SizedBox(height: MpSpace.s2),
      ],
      AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: t.c.bgMat, child: Center(
        child: Padding(padding: const EdgeInsets.all(MpSpace.s2), child: FittedBox(fit: BoxFit.scaleDown,
          child: Text(words, textAlign: TextAlign.center, style: t.subtitle))),
      ))),
    ]));
  });

  Widget _instruction(S s, MpTheme t, {bool inline = false}) => Watch([
    _show.air, _show.cue, _show.run, if (widget.exercise == _Exercise.file) _plan.check,
  ], (context) => _guide(s, t, inline));

  Widget _guide(S s, MpTheme t, bool inline) {
    final air = _show.air.value;
    final reset = _show.run.value > 1;
    final centred = (_lyrics.center - const Offset(960, 540)).distance < 5 && _lyrics.width > 0 && _lyrics.height > 0;
    final added = _core.isVerse(_show.cue.value?.presentationId);
    final done = switch (widget.exercise) {
      _Exercise.song => _cleared,
      _Exercise.verse => _core.isVerse(air.presentationId) && air.slide != null,
      _Exercise.file => _plan.currentCheck?.findings?.isEmpty == true,
      _Exercise.layout => _applied,
      _Exercise.restart => _restarted,
    };
    final hint = switch (widget.exercise) {
      _Exercise.song => done ? s.practiceDoneHint : air.slide == null ? s.practiceStartHint :
          _chorus ? s.practiceClearHint : s.practiceJumpHint,
      _Exercise.verse => done ? s.practiceVerseShown : added ? s.practiceVerseReady : s.practiceVerseHint,
      _Exercise.file => done ? s.practiceFileDone : s.practiceFileHint,
      _Exercise.layout => done ? s.practiceLayoutDone : centred ? s.practiceLayoutReady : s.practiceLayoutHint,
      _Exercise.restart => done ? s.practiceRestartDone : reset ? s.practiceResetReady :
          air.slide == null ? s.practiceResetHint : s.practiceRestartHint,
    };
    final last = widget.exercise == _Exercise.restart;
    final action = done
        ? MpButton(label: last ? (widget.returnToSetup ? s.frReturnSetup : s.practiceClose) : s.practiceNext, icon: last ? MpIcons.check : MpIcons.right,
            tooltip: last ? (widget.returnToSetup ? s.frReturnSetupTip : s.practiceCloseTip) : s.practiceNextTip,
            kind: ButtonKind.primary, large: true, onPressed: last ? widget.onClose :
                () => widget.onStart(_Exercise.values[widget.exercise.index + 1]))
        : switch (widget.exercise) {
            _Exercise.restart when !reset && air.slide == null => ServiceSessionButton(show: _show),
            _Exercise.verse when !added => MpButton(icon: MpIcons.search, label: s.search,
                large: true, keys: keyName(Keys.search), tooltip: s.practiceSearchTip, onPressed: () => _palette(true)),
            _Exercise.layout => MpButton(label: s.setApply, large: true, kind: ButtonKind.primary, tooltip: s.practiceApplyTip,
                onPressed: centred ? () => setState(() => _applied = true) : null),
            _ => null,
          };
    final message = Semantics(liveRegion: true, child: Text(hint, style: t.bodyStrong));
    if (inline) {
      return Row(children: [
        if (done) ...[MpIcon(MpIcons.check, color: t.c.ok), const SizedBox(width: MpSpace.s2)],
        Flexible(child: message),
        if (action != null) ...[const SizedBox(width: MpSpace.s2), action],
      ]);
    }
    return Padding(padding: const EdgeInsets.all(MpSpace.s3), child: LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 510 * t.textScale) {
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!done) ...[
            Text(s.practiceStage, style: t.caption),
            const SizedBox(height: MpSpace.s1),
            message,
          ] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            MpIcon(MpIcons.check, color: t.c.ok),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: message),
          ]),
          if (action != null) ...[const SizedBox(height: MpSpace.s3), action],
        ]);
      }
      return Row(children: [
        if (done) ...[MpIcon(MpIcons.check, color: t.c.ok), const SizedBox(width: MpSpace.s2)],
        Expanded(child: message),
        if (action != null) ...[const SizedBox(width: MpSpace.s2), action],
      ]);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final grid = widget.exercise != _Exercise.layout && widget.exercise != _Exercise.file;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): _search ? () => _palette(false) : widget.onClose,
        if (!_search && grid) ...{
          const SingleActivator(LogicalKeyboardKey.space, includeRepeats: false): _show.goNext,
          const SingleActivator(LogicalKeyboardKey.arrowRight, includeRepeats: false): _show.goNext,
          const SingleActivator(LogicalKeyboardKey.arrowLeft, includeRepeats: false): _show.goPrevious,
          const SingleActivator(LogicalKeyboardKey.f1, includeRepeats: false): () => _show.clear(Layer.LAYER_ALL),
          if (widget.exercise == _Exercise.verse)
            Keys.search: () => _palette(true),
        },
      },
      child: Focus(focusNode: _keys, autofocus: true, child: ColoredBox(color: t.c.bgPanel,
        child: Stack(children: [
          LayoutBuilder(builder: (context, box) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: EdgeInsets.only(left: windowControlsWidth), child: _header(s, t, guide: grid && _side(box, t))),
            if (widget.exercise == _Exercise.layout) _instruction(s, t),
            Expanded(child: _workspace(s, t)),
            if (grid) _bottomBar(),
          ])),
          if (_search) Positioned.fill(child: SearchPalette(show: _show, onClose: () => _palette(false))),
        ]),
      )),
    );
  }
}

/// Exercise requests end here. There is no socket, file picker, saved
/// preference or connection to the booth's library, including on the Web.
class _PracticeCore implements Core {
  @override
  String get session => 'practice';
  @override
  int get protocolMinor => 26;
  static const filename = 'Welcome.png';
  static const _reference = 'Yohanes 11:35';
  static const _text = 'Maka menangislah Yesus.';
  late final Presentation song, closing;
  final _readings = <String, Presentation>{};
  late final ShowController show;
  late Rundown rundown;
  late final String _searchHelp;
  int _run = 1;
  String _item = '';
  int _last = 0;

  _PracticeCore(S s, _Exercise exercise) {
    _searchHelp = s.practiceSearchHelp;
    Slide line(String id, String text) => Slide(id: id, enabled: true, elements: [Element(text: TextBox(text: text))]);
    song = Presentation(id: 'practice-song', name: exercise == _Exercise.restart ? s.practiceOpening : s.practiceSong, library: 'Song', groups: [
      Group(id: 'v1', name: s.practiceVerse1, color: [0.18, 0.55, 0.88, 1], slides: [line('v1a', s.practiceLine1), line('v1b', s.practiceLine2)]),
      Group(id: 'c', name: s.practiceChorus, color: [0.7, 0.25, 0.67, 1], slides: [line('c1', s.practiceLine3)]),
      Group(id: 'v2', name: s.practiceVerse2, color: [0.18, 0.55, 0.88, 1], slides: [line('v2a', s.practiceLine4)]),
    ], arrangements: [Arrangement(id: 'demo', groups: ['v1', 'c', 'v2', 'c'])], selectedArrangement: 'demo');
    final verse = Presentation(id: 'practice-verse', name: _reference, library: 'Ayat', groups: [
      Group(id: 'reading', name: _reference, slides: [
        Slide(id: 'verse', enabled: true, elements: [
          Element(text: TextBox(name: 'Scripture verse', text: _text)),
          Element(text: TextBox(name: 'Scripture reference', text: _reference)),
        ]),
      ]),
    ]);
    final pages = VersePages.at(Doc(verse, Int64.ONE).order, 0)!;
    for (final parts in [0, 2, 3]) {
      final reading = verse.deepCopy()..id = 'practice-verse-$parts';
      reading.groups.first.slides..clear()..addAll(pages.pages(pages.split(parts)));
      _readings[reading.id] = reading;
    }
    closing = Presentation(id: 'practice-closing', name: s.practiceClosing, library: 'Song', groups: [
      Group(id: 'end', name: s.practiceChorus, slides: [line('end', s.practiceLine4)]),
    ]);
    Item entry(String id, Presentation doc) => Item(id: id, level: ItemLevel.ITEM_LEVEL_RUNDOWN,
        presentation: PresentationItem(presentationId: doc.id, name: doc.name));
    rundown = Rundown(id: 'practice', name: s.practiceTitle, revision: Int64.ONE, segments: [
      Segment(id: 'service', name: s.practiceTitle, items: [
        if (exercise == _Exercise.file)
          Item(id: 'poster', level: ItemLevel.ITEM_LEVEL_RUNDOWN,
              media: MediaItem(name: filename, path: 'old/$filename', standalone: true))
        else entry('opening', song),
        if (exercise == _Exercise.restart) entry('closing', closing),
      ]),
    ]);
    show = ShowController(this);
    show.onSnapshot(Snapshot(rundowns: [rundown], presentations: [
      for (final p in [song, if (exercise == _Exercise.restart) closing])
        PresentationSummary(id: p.id, name: p.name, library: p.library, slides: _count(p), revision: Int64.ONE),
    ]));
    if (exercise == _Exercise.verse || exercise == _Exercise.restart) {
      final end = exercise == _Exercise.restart;
      _item = end ? 'closing' : 'opening';
      _last = end ? 0 : 2;
      _report(end ? closing : song, _last);
    } else {
      _report(null, null);
    }
  }

  @override
  final ValueNotifier<Link> link = ValueNotifier(Link.ok);
  @override
  final ValueNotifier<Duration?> roundTrip = ValueNotifier<Duration?>(null);

  bool isVerse(String? id) => _readings.containsKey(id);
  Presentation _doc(String id) => _readings[id] ?? (id == closing.id ? closing : song);
  int _count(Presentation p) => p == song ? 5 : p.groups.first.slides.length;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetPresentation() || r.hasMakeScripture()) {
      final doc = r.hasMakeScripture()
          ? _readings['practice-verse-${r.makeScripture.slideParts}'] ?? _readings.values.first
          : _doc(r.getPresentation.id);
      return Response(presentation: PresentationDoc(presentation: doc, revision: Int64.ONE));
    }
    if (r.hasListBibles()) {
      return Response(bibles: BibleList(bibles: [BibleInfo(abbreviation: 'TB', name: 'Terjemahan Baru', language: 'id', books: 66)]));
    }
    if (r.hasLookupScripture()) {
      if (!RegExp(r'^(?:(?:yoh(?:anes)?|john|jn)\.?\s*)?11\s*[:.]\s*35$', caseSensitive: false)
          .hasMatch(r.lookupScripture.reference.trim())) {
        throw CoreError(ErrorCode.ERROR_CODE_BAD_REQUEST, _searchHelp);
      }
      return Response(scripture: Scripture(label: _reference, bible: 'TB',
          verses: [Verse(book: 'Yohanes', chapter: 11, verse: 35, text: _text)]));
    }
    if (r.hasSearchScripture()) {
      final query = r.searchScripture.query.trim().toLowerCase();
      return Response(scriptureHits: ScriptureHits(hits: [
        if ('$_reference $_text'.toLowerCase().contains(query))
          ScriptureHit(label: _reference, reference: _reference, text: _text),
      ]));
    }
    if (r.hasSearchLibrary()) return Response(libraryHits: LibraryHits());
    if (r.hasCheckPlaylist() || r.hasCheckRundownFiles()) {
      final path = rundown.segments.first.items.first.media.path;
      return Response(playlistCheck: PlaylistCheck(playlistId: rundown.id, revision: rundown.revision, slides: 1, findings: [
        if (path.startsWith('old/')) CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_MISSING, item: 0, text: path),
      ]));
    }
    if (r.hasEditRundown()) {
      rundown = r.editRundown.replace.deepCopy()..revision = rundown.revision + Int64.ONE;
      show.onEvent(Event(rundownChanged: RundownChanged(id: rundown.id, revision: rundown.revision, rundown: rundown)));
      return Response(done: Done(id: rundown.id, revision: rundown.revision));
    }
    return Response(done: Done());
  }

  void _report(Presentation? doc, int? slide) {
    show.onTelemetry(Telemetry(
      rundown: rundown.id, presentationId: doc?.id, slide: slide, slides: doc == null ? 0 : _count(doc),
      progress: RundownProgress(itemId: _item, run: _run, done: [if (_item == 'closing') 'opening']),
    ));
  }

  @override
  Future<Response> live(LiveCommand c) async {
    final air = show.air.value;
    final current = air.presentationId.isEmpty ? null : _doc(air.presentationId);
    if (c.hasStartOver()) {
      _run++;
      _item = '';
      _report(current, air.slide);
    } else if (c.hasClear_8()) {
      _report(current, null);
    } else if (c.hasGoSlide() || c.hasGoItemId() || c.hasNext() || c.hasPrevious()) {
      final entries = rundown.segments.first.items;
      final id = c.hasGoItemId() ? c.goItemId : c.hasGoSlide() ? c.goSlide.itemId : _item;
      final selected = entries.where((i) => i.id == id).firstOrNull ?? entries.first;
      final doc = _doc(selected.presentation.presentationId);
      _item = selected.id;
      _last = switch (c.whichCmd()) {
        LiveCommand_Cmd.goSlide => c.goSlide.index,
        LiveCommand_Cmd.goItemId => 0,
        _ => (air.slide == null ? _last : air.slide! + (c.hasPrevious() ? -1 : 1)).clamp(0, _count(doc) - 1),
      };
      _report(doc, _last);
    }
    return Response(done: Done());
  }
}

/// The same offer opens Help and the first run.
class PracticeOffer extends StatelessWidget {
  const PracticeOffer({super.key, required this.onPressed, this.focusNode});
  final VoidCallback onPressed;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context);
    return Wrap(spacing: MpSpace.s2, runSpacing: MpSpace.s1, crossAxisAlignment: WrapCrossAlignment.center, children: [
      MpButton(tooltip: s.helpPracticeTip, label: s.practiceOffer, icon: MpIcons.play, large: true, focusNode: focusNode, onPressed: onPressed),
      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: Text(s.frTryTip, style: t.caption)),
    ]);
  }
}
