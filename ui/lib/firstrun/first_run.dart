import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/logo.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/backup.dart';
import '../platform/window_frame.dart' show macDesktop;
import '../settings/backup.dart';
import '../settings/fields.dart';
import '../settings/import.dart' show openSongImport;
import '../settings/settings_sheet.dart' show audioChannelField, deviceFor, chooseDevice, deviceChoices, deviceKey, networkListen;
import '../settings/setup.dart';
import '../show/output_status.dart' show screenLabel;
import '../show/playlist_pane.dart' show Watch;
import '../show/practice.dart';

enum Role { operator, audience, stage, unused }

enum _Room { operator, projector, stage }

/// Number the projector and stage in system order. Do not assume the PC
/// display is first, or use the only display for a full-screen output.
Map<String, Role> _roomRoles(List<DisplayInfo> displays, _Room room) {
  final operator = displays.where((v) => v.primary).firstOrNull ?? displays.firstOrNull;
  int next = 0;
  return {
    for (final d in displays) d.id: d == operator ? Role.operator : switch (next++) {
      0 when room != _Room.operator => Role.audience,
      1 when room == _Room.stage => Role.stage,
      _ => Role.unused,
    },
  };
}

enum _Page { start, outputs, audio, summary }

enum _Library { import, test, empty, songs, keep }

/// What a display does, as the first run's display step offers it.
String roleName(S s, Role r) => switch (r) {
  Role.operator => s.frRoleOperator,
  Role.audience => s.frRoleAudience,
  Role.stage => s.frRoleStage,
  Role.unused => s.frRoleUnused,
};

/// The outputs the display step and the NDI outputs make: audience displays are "Screen", "Screen 2"…,
/// stage displays "Stage Screen"…, each at its display's size; every output runs at [fps].
List<OutputScreen> outputsFor(List<DisplayInfo> displays, Map<String, Role> roles, List<OutputScreen> ndi, double fps) {
  final out = <OutputScreen>[];
  var audience = 0, stage = 0;
  for (final d in displays) {
    if (d.id.isEmpty) continue; // The operator display may have no output route.
    final role = roles[d.id] ?? Role.unused;
    if (role != Role.audience && role != Role.stage) continue;
    final n = role == Role.audience ? ++audience : ++stage;
    final base = role == Role.audience ? 'Screen' : 'Stage Screen';
    out.add(
      OutputScreen(
        id: '${role == Role.audience ? 'screen' : 'stage'}${n == 1 ? '' : '-$n'}',
        name: n == 1 ? base : '$base $n',
        stage: role == Role.stage,
        output: 'display:${d.id}',
        width: d.width,
        height: d.height,
        fps: fps,
      ),
    );
  }
  return [...out, for (final o in ndi) o.deepCopy()..fps = fps];
}

/// An imported library supplies its own output IDs. Choose it first so the wizard
/// never asks the operator to assign displays that an import would replace.
class FirstRunSheet extends StatefulWidget {
  const FirstRunSheet({super.key, required this.setup, required this.onClose, required this.onApiSettings});
  final SetupController setup;
  final VoidCallback onClose, onApiSettings;

  @override
  State<FirstRunSheet> createState() => _FirstRunSheetState();
}

class _FirstRunSheetState extends State<FirstRunSheet> {
  var _step = 0;
  late final SetupInfo _info = widget.setup.info.value ?? SetupInfo(settings: Settings());
  late final Map<String, Role> _roles = _initialRoles();
  late final List<OutputScreen> _ndi = [
    for (final o in (_review ? _info.screensInUse : _info.settings.screens).where((o) => o.output.startsWith('ndi:'))) o.deepCopy(),
  ];
  late double _fps = switch (_info.settings.frameRate) {
    '30' => 30.0,
    '59.94' => 60000 / 1001,
    '60' => 60.0,
    _ => 30000 / 1001, // 29.97, vMix's
  };
  late String _device = _info.settings.audio.output;
  late String _channels = _info.settings.audio.channels.isEmpty ? '1,2' : _info.settings.audio.channels.join(',');
  var _more = false, _toned = false;
  String? _toneNote;
  bool _audioBusy = false;
  final _invalidAudio = <String>{};
  late bool _advanced = _ndi.isNotEmpty;
  OverlayEntry? _practice;
  final _tryFocus = FocusNode();
  final _practiceScope = FocusScopeNode(debugLabel: 'first service practice',
      traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);

  // A sibling in the root overlay keeps every shortcut, including F1 to F6,
  // out of the booth. The wizard and the unsaved choices remain mounted.
  void _tryService() {
    if (_practice != null || serviceOn(setup.show.air.value)) return;
    final overlay = Overlay.of(context);
    _practice = OverlayEntry(builder: (_) => Positioned.fill(child: BlockSemantics(child: FocusScope(
      node: _practiceScope, autofocus: true, child: PracticeScreen(
      booth: setup.show.air, returnToSetup: true,
      onClose: () {
        _endPractice();
        if (!mounted) return;
        if (serviceOn(setup.show.air.value)) {
          _close();
        } else {
          _tryFocus.requestFocus();
        }
      },
    )))));
    overlay.insert(_practice!);
    _practiceScope.requestFocus();
  }

  void _endPractice() {
    _practice?.remove();
    _practice?.dispose();
    _practice = null;
  }

  /// The programs on this computer that have songs.
  var _programs = const <String>[];
  bool _choseLibrary = false;

  @override
  void initState() {
    super.initState();
    if (setup.canImport) {
      setup.songSources().then((found) {
        if (!mounted) return;
        setState(() {
          _programs = [for (final f in found) '${f.program} (${S.of(context).songImportCount(f.songs)})'];
          if (found.isNotEmpty && _library == _Library.empty && !_choseLibrary) _library = _Library.songs;
        });
      }, onError: (Object _) {});
    }
  }

  @override
  void dispose() {
    _endPractice();
    _practiceScope.dispose();
    _restoreFocus.dispose();
    _tryFocus.dispose();
    super.dispose();
  }

  Widget _practiceLink(S s) => PracticeOffer(focusNode: _tryFocus, onPressed: _tryService);

  Future<void> _saveAudio(void Function(AudioSettings) change) async {
    if (serviceOn(setup.show.air.value) || _audioBusy) return;
    setState(() => _audioBusy = true);
    final ok = await setup.save((next) => change(next.audio), ifLive: S.of(context).setAfterLive);
    if (!mounted) return;
    setState(() {
      _audioBusy = false;
      _toneNote = null;
      _toned = false;
      if (ok) {
        _device = setup.settings.audio.output;
        if (_device.isEmpty) _invalidAudio.clear();
        if (setup.settings.audio.channels.isNotEmpty) _channels = setup.settings.audio.channels.join(',');
      }
    });
  }
  late final bool _review = _info.settings.firstRun && backupPort?.read('review') != null;
  late final bool _repeat = !_info.settings.firstRun || _review;
  late bool _receiving = !_repeat && backupPort != null && (backupPort!.read('install') != null ||
      backupPort!.read('command.json') != null || backupPort!.read('incoming-id') != null);
  final _restoreFocus = FocusNode();
  late bool _keepOutputs = _repeat;
  late _Library _library = _repeat ? _Library.keep : _info.propresenter.isEmpty ? _Library.empty : _Library.import;
  String? _importFolder;

  // the check step
  bool? _saved;
  String? _saveError;
  var _importing = false;
  ImportReport? _imported;
  String? _importError;

  SetupController get setup => widget.setup;

  Map<String, Role> _initialRoles() {
    final used = {
      for (final o in _repeat ? _info.screensInUse : _info.settings.screens)
        if (o.output.startsWith('display:')) o.output.substring(8): o.stage ? Role.stage : Role.audience,
    };
    if (used.isEmpty) {
      return _roomRoles(_info.displays,
          _info.settings.screens.isEmpty && _info.displays.length > 1 ? _Room.projector : _Room.operator);
    }
    var audienceTaken = used.values.contains(Role.audience) || _info.settings.screens.isNotEmpty;
    return {
      for (final d in _info.displays)
        d.id:
            used[d.id] ??
            (d.primary
                ? Role.operator
                : (audienceTaken ? Role.unused : (() {
                    audienceTaken = true;
                    return Role.audience;
                  })())),
    };
  }

  bool get _operatorMissing => !_keepOutputs && !_import && _roles.isNotEmpty &&
      _roles.values.every((r) => r == Role.audience || r == Role.stage);

  bool get _ndiInvalid {
    if (_keepOutputs || _import) return false;
    final names = _ndi.map((o) => o.name.trim().toLowerCase()).toSet();
    return names.contains('') || names.length != _ndi.length;
  }

  List<(_Page, String)> _pages(S s) => [
    (_Page.start, s.frStepLanguage),
    if (!_import) (_Page.outputs, s.frStepOutputs),
    (_Page.audio, s.frStepAudio),
    (_Page.summary, s.frStepCheck),
  ];

  List<OutputScreen> get _outputs => _keepOutputs ? _info.screensInUse : outputsFor(_info.displays, _roles, _ndi, _fps);
  bool get _import => _library == _Library.import || _library == _Library.test;

  void _go(int step) {
    final finish = _pages(S.of(context))[step].$1 == _Page.summary;
    if (finish && (serviceOn(setup.show.air.value) || _operatorMissing || _ndiInvalid)) return;
    setState(() {
      _step = step;
      _invalidAudio.clear();
      if (finish) {
        _saved = null;
        _importError = null;
      }
    });
    if (finish) _finish();
  }

  /// Saves everything (first_run off) and starts the import, once.
  Future<void> _finish() async {
    final language = setup.language.value ?? 'en';
    final ok = await setup.save((next) {
      next.firstRun = false;
      final o = next.hasOperator() ? next.operator : (next.operator = OperatorSettings(jumpLetters: true));
      o.language = language;
      next.audio
        ..output = _device
        ..channels.clear()
        ..channels.addAll(_channels.split(',').map(int.parse));
      if (!_keepOutputs) {
        next.frameRate = _fpsName(_fps);
        next.screens.clear();
        if (!_import) next.screens.addAll(_outputs);
      }
    }, ifLive: S.of(context).setAfterLive);
    if (!mounted) return;
    setState(() {
      _saved = ok;
      _saveError = ok ? null : setup.error.value;
    });
    if (ok && _library == _Library.songs) openSongImport(context, setup);
    if (ok && _import && _imported == null && !_importing) {
      setState(() => _importing = true);
      try {
        final r = _library == _Library.test
            ? await setup.openTestLibrary()
            : await setup.importProPresenter(_importFolder ?? '');
        if (mounted) setState(() => _imported = r);
      } on CoreError catch (e) {
        if (mounted) setState(() => _importError = e.message);
      } finally {
        if (mounted) setState(() => _importing = false);
      }
    }
  }

  void _close() {
    setup.firstRun.value = false;
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final pages = _pages(s);
    final steps = pages.map((p) => p.$2).toList();
    final page = pages[_step].$1;
    final last = _step == steps.length - 1;
    final compact = MediaQuery.sizeOf(context).width / t.textScale < 900;
    return Watch([setup.show.air], (context) {
      final onAir = serviceOn(setup.show.air.value);
      if (_receiving && !onAir) {
        return BoothTransfer(onBack: () {
          setState(() => _receiving = false);
          WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _restoreFocus.requestFocus(); });
        });
      }
      final finishing = last && (_saved == null || _importing);
      final canReturn = !onAir && !_audioBusy && (!last || (_saved != null && !_importing && _imported == null));
      final saving = _step == steps.length - 2;
      final retry = last && _saved == false;
      final blocked = page == _Page.outputs && (_operatorMissing || _ndiInvalid) ||
          page == _Page.audio && _invalidAudio.isNotEmpty;
      return Sheet(
        page: _step,
        label: s.frTitle,
        onClose: finishing || _review && _saved != true ? null : _close,
        nav: ListView(
          children: [
            if (!_repeat && !onAir) const SetupBrand(),
            NavGroup(s.frTitle),
            for (final (i, name) in steps.indexed)
              _StepRow(n: i + 1, name: name, current: i == _step, done: i < _step,
                onPressed: i < _step && canReturn ? () => _go(i) : null),
          ],
        ),
        body: onAir && !last ? SheetPage(title: s.frTitle, children: [
          Notice(s.setAfterLive, icon: MpIcons.lock, boxed: true),
        ]) : _body(context, page),
        footer: Container(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s4, vertical: MpSpace.s2),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
          child: Row(
            children: [
              Expanded(child: Text(compact ? '${_step + 1} / ${steps.length}' : s.frStepOf(_step + 1, steps.length),
                semanticsLabel: s.frStepOf(_step + 1, steps.length), style: t.body)),
              if (_step > 0 && canReturn) ...[
                MpButton(label: compact ? null : s.frBack(steps[_step - 1]), icon: compact ? MpIcons.arrowLeft : null,
                  tooltip: s.frBackTip(steps[_step - 1]), onPressed: () => _go(_step - 1)),
                const SizedBox(width: MpSpace.s1),
              ],
              MpButton(
                tooltip: retry ? s.frRetrySaveTip : last ? s.frStartTip : saving ? (_import ? s.frSaveImportTip : s.frSaveTip) : s.frNextTip(steps[_step + 1]),
                label: retry ? s.frRetrySave : last ? s.frStart
                    : saving ? (_import ? s.frSaveImport : s.frSave) : s.frNext(steps[_step + 1]),
                kind: ButtonKind.primary,
                strong: true,
                onPressed: finishing ? null : retry && !onAir ? () => _go(_step)
                    : last ? (_saved == true ? _close : null) : onAir || _audioBusy || blocked ? null : () => _go(_step + 1),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _body(BuildContext context, _Page page) {
    final s = S.of(context);
    return switch (page) {
      _Page.start => SheetPage(
        title: _repeat ? s.frTitle : s.frWelcome,
        children: [
          FieldRow(label: s.setLanguage, labelWidth: 128, child: ValueListenableBuilder(
            valueListenable: setup.language,
            builder: (context, lang, _) => Segmented<String>(
              values: const [('en', 'English'), ('id', 'Bahasa Indonesia')],
              selected: lang ?? Localizations.localeOf(context).languageCode,
              onSelect: (v) => setup.language.value = v,
            ),
          )),
          if (_review) Notice(s.moveReview, icon: MpIcons.check, boxed: true)
          else if (_repeat) ...[
            Notice(s.frKeepLibrary, icon: MpIcons.check),
            Para(s.frKeepLibraryHint),
          ] else Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: MpSpace.s1, children: [
            Row(children: [
              Expanded(child: Semantics(header: true, child: Text(s.frChooseStart, style: MpTheme.of(context).bodyStrong))),
              if (backupPort != null) Flexible(flex: 2, child: MpDisclosureRow(label: s.moveStart, icon: MpIcons.arrowDown,
                focusNode: _restoreFocus, onPressed: () => setState(() => _receiving = true))),
            ]),
            ..._libraryChoices(s),
            _practiceLink(s),
          ]),
        ],
      ),
      _Page.outputs => _outputsStep(context),
      _Page.audio => AbsorbPointer(absorbing: _audioBusy, child: _audio(context)),
      _Page.summary => _check(context),
    };
  }

  List<Widget> _displays(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final displays = _info.displays;
    final operator = displays.indexWhere((d) => d.primary);
    final pc = operator < 0 ? 0 : operator;
    final choices = [
      (_Room.operator, s.frLocal),
      if (displays.length >= 2) (_Room.projector, s.frProjector),
      if (displays.length >= 3) (_Room.stage, s.frTwoScreens),
    ];
    final selected = choices.map((p) => p.$1).where((room) {
      final match = _roomRoles(displays, room);
      return displays.every((d) => _roles[d.id] == match[d.id]);
    }).firstOrNull;
    return [
        if (displays.isEmpty) Para(s.frNoDisplays),
        if (displays.length == 1) Para(s.frLaptop),
        if (displays.length >= 2) Row(children: [
          Expanded(child: ChoiceMenu<_Room>(
            label: s.frRoom, values: choices, selected: selected, icon: MpIcons.monitor,
            placeholder: [
              for (final (i, d) in displays.indexed) '${i + 1} ${roleName(s, _roles[d.id] ?? Role.unused)}',
            ].join(' · '),
            onSelect: (room) => setState(() => _roles.addAll(_roomRoles(displays, room))),
          )),
          const SizedBox(width: MpSpace.s2),
          MpButton(label: s.frIdentify, icon: MpIcons.monitor, tooltip: s.frIdentifyTip, kind: ButtonKind.standard, onPressed: () async {
            await setup.identify();
            if (mounted) setState(() {});
          }),
        ]),
        Wrap(
          spacing: MpSpace.s2,
          runSpacing: MpSpace.s2,
          children: [
            for (final (i, d) in displays.indexed)
              Container(
                width: t.textScale > 1.2 ? 286 : 200,
                padding: const EdgeInsets.all(MpSpace.s2),
                decoration: BoxDecoration(
                  color: t.c.bgRaised,
                  border: Border.all(color: _roles[d.id] == Role.operator ? t.c.selectStroke : t.c.stroke),
                  borderRadius: BorderRadius.circular(MpRadius.card),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text('${i + 1}', style: t.subtitle),
                      const SizedBox(width: MpSpace.s1),
                      Expanded(child: MpTooltip(message: d.name, onlyWhenClipped: true,
                        child: Text(d.name.isEmpty ? s.frDisplayN(i + 1) : d.name,
                          style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))),
                    ]),
                    Text(
                      '${d.width} × ${d.height}${d.primary ? ' · ${s.frMain}' : ''}',
                      style: t.caption.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                    ),
                    const SizedBox(height: MpSpace.s1),
                    if (d.id.isEmpty || displays.length == 1 && _roles[d.id] == Role.operator)
                      Text(s.frRoleOperator, style: t.bodyStrong)
                    else
                      ChoiceMenu<Role>(
                        label: s.frDisplayN(i + 1),
                        values: [for (final r in Role.values)
                          if (r != Role.operator || !displays.any((d) => d.id.isEmpty)) (r, roleName(s, r))],
                        selected: _roles[d.id] ?? Role.unused,
                        onSelect: (r) => setState(() {
                          if (r == Role.operator) {
                            _roles.updateAll((id, old) => old == Role.operator ? Role.unused : old);
                          }
                          _roles[d.id] = r;
                        }),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (_operatorMissing) ...[
          MpBanner(text: s.frReserve),
          MpButton(tooltip: s.frOperatorHereTip(pc + 1), label: s.frOperatorHere(pc + 1), onPressed: () => setState(() => _roles[displays[pc].id] = Role.operator)),
        ],
        if (setup.error.value case final error?) MpBanner(text: error),
    ];
  }

  Widget _outputsStep(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final outputs = _keepOutputs ? _outputs : _ndi;
    String alpha(OutputScreen o) => !o.alpha ? s.scrAlphaNone : (o.premultipliedAlpha ? s.scrAlphaPremultiplied : s.scrAlphaStraight);
    return SheetPage(
      title: s.frStepOutputs,
      children: [
        if (_repeat) ...[
          Segmented<bool>(
            values: [(true, s.frKeepOutputs), (false, s.frRoleChange)],
            selected: _keepOutputs,
            onSelect: (v) => setState(() => _keepOutputs = v),
          ),
          if (!_keepOutputs) Notice(s.frOutputsReplace, icon: MpIcons.warn, boxed: true),
        ],
        if (!_keepOutputs) ..._displays(context),
        if (_keepOutputs && outputs.isEmpty) Para(s.frNoOutputs, hint: true),
        if (!_keepOutputs)
          MpDisclosureRow(label: _info.ndiAvailable ? s.frDisplayTools : s.frDisplayRate, icon: MpIcons.gear,
            open: _advanced, summary: _advanced ? null : [if (_ndi.isNotEmpty) 'NDI × ${_ndi.length}', '${_fpsName(_fps)} FPS'].join(' · '),
            onPressed: () => setState(() => _advanced = !_advanced)),
        if (_ndiInvalid) MpBanner(text: s.frNdiNameError),
        if (outputs.isNotEmpty && (_keepOutputs || _advanced))
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Table(
              columnWidths: const {0: FlexColumnWidth(1.05), 1: FlexColumnWidth(1.28), 2: FlexColumnWidth(1.06), 3: FlexColumnWidth(1), 4: FixedColumnWidth(40)},
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                _head(context, [s.scrName, s.scrDestination, s.scrFormat, s.scrAlpha, '']),
                for (final o in outputs)
                  TableRow(
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeSubtle))),
                    children: [
                      _cell(
                        context,
                        !_keepOutputs && o.output.startsWith('ndi:')
                            ? CommitField(
                                value: o.name,
                                name: s.scrName,
                                onCommit: (v) => setState(() {
                                  final n = _ndi.firstWhere((x) => x.id == o.id);
                                  n
                                    ..name = v
                                    ..output = 'ndi:$v';
                                }),
                              )
                            : Text(screenLabel(s, o.name)),
                      ),
                      _cell(context, Text(_destination(s, o))),
                      _cell(context, Text(['${o.width} × ${o.height}', if (_keepOutputs) '${_fpsName(o.fps)} FPS'].join('\n'),
                        style: t.body.copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
                      _cell(
                        context,
                        !_keepOutputs && o.output.startsWith('ndi:')
                            ? ChoiceMenu<int>(
                                label: s.scrAlpha,
                                values: [(0, s.scrAlphaNone), (1, s.scrAlphaStraight), (2, s.scrAlphaPremultiplied)],
                                selected: !o.alpha ? 0 : (o.premultipliedAlpha ? 2 : 1),
                                onSelect: (v) => setState(() {
                                  _ndi.firstWhere((x) => x.id == o.id)
                                    ..alpha = v > 0
                                    ..premultipliedAlpha = v == 2;
                                }),
                              )
                            : Text(alpha(o)),
                      ),
                      !_keepOutputs && o.output.startsWith('ndi:')
                          ? MpButton(
                              icon: MpIcons.trash,
                              kind: ButtonKind.ghost,
                              tooltip: s.frRemoveOutputTip(screenLabel(s, o.name)),
                              onPressed: () => setState(() => _ndi.removeWhere((x) => x.id == o.id)),
                            )
                          : const SizedBox.shrink(),
                    ],
                  ),
              ],
            ),
          ),
        if (!_keepOutputs && _advanced) Wrap(
          spacing: MpSpace.s2,
          runSpacing: MpSpace.s1,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_info.ndiAvailable)
              MpButton(
                tooltip: s.frAddNdiTip,
                label: s.frAddNdi,
                icon: MpIcons.plus,
                onPressed: () => setState(() {
                  var n = _ndi.length + 1;
                  while (_ndi.any((x) => x.id == 'ndi-$n')) {
                    n++;
                  }
                  _ndi.add(OutputScreen(id: 'ndi-$n', name: 'NDI $n', output: 'ndi:NDI $n', width: 1920, height: 1080, fps: _fps));
                }),
              ),
            Text(s.frMixerRate, style: t.body.copyWith(color: t.c.text2)),
            ChoiceMenu<double>(
              label: s.frMixerRate,
              values: [for (final f in const [30000 / 1001, 30.0, 60000 / 1001, 60.0]) (f, _fpsName(f))],
              selected: _rates.firstWhere((f) => (f - _fps).abs() < 0.01, orElse: () => _fps),
              width: 120,
              onSelect: (v) => setState(() => _fps = v),
            ),
          ],
        ),
        if (!_keepOutputs && _advanced && !_info.ndiAvailable) Para(s.frNdiNo, hint: true),
        if (!_keepOutputs && _advanced) const NdiNotice(),
      ],
    );
  }

  static const _rates = [30000 / 1001, 30.0, 60000 / 1001, 60.0];

  String _destination(S s, OutputScreen o) {
    if (o.output.startsWith('ndi:')) return 'NDI · myPresenter ${o.name}';
    if (o.output.startsWith('omt:')) return 'OMT · myPresenter ${o.name}';
    if (o.output.startsWith('sdi:')) return 'SDI';
    if (o.output == 'none') return s.scrNoDestination;
    final i = _info.displays.indexWhere((d) => 'display:${d.id}' == o.output);
    return i < 0 ? s.scrMonitorOff : s.frDisplayN(i + 1);
  }

  Widget _audio(BuildContext context) {
    void input(String field, bool valid) {
      if (valid ? _invalidAudio.remove(field) : _invalidAudio.add(field)) setState(() => _toneNote = null);
    }
    final s = S.of(context);
    final device = deviceFor(_info.audioDevices, _device);
    final channels = (_device == 'default' ? _info.audioDevices.where((d) => d.isDefault).firstOrNull : device)?.channels ?? 2;
    return SheetPage(
      title: s.frStepAudio,
      children: [
        Para(s.frAudioBody),
        FieldRow(
          label: s.setDevice,
          child: ChoiceMenu<String>(
            label: s.setDevice,
            values: [
              if (!macDesktop || _device == 'default') ('default', s.setDeviceDefault),
              ...deviceChoices(_info.audioDevices),
              if (_device.isNotEmpty && _device != 'default' && device == null) (_device, s.setDeviceGone(_device)),
              ('', s.setDeviceNone),
            ],
            selected: device == null ? _device : deviceKey(device),
            onSelect: _audioBusy ? null : (v) => _saveAudio((a) => chooseDevice(a, _info.audioDevices, v)),
          ),
        ),
        if (setup.error.value case final error?) MpBanner(text: error),
        if (_device.isNotEmpty) ...[
          Row(
            children: [
              MpButton(
                tooltip: s.setTestToneTip,
                label: s.setTestTone,
                icon: MpIcons.play,
                busy: _audioBusy,
                onPressed: _audioBusy || _invalidAudio.isNotEmpty || device == null && _device != 'default'
                    ? null
                    : () async {
                        if (_audioBusy || _invalidAudio.isNotEmpty || serviceOn(setup.show.air.value)) return;
                        setState(() => _audioBusy = true);
                        final ok = await setup.testTone();
                        if (mounted) {
                          setState(() {
                            _audioBusy = false;
                            _toned = ok;
                            _toneNote = ok ? s.setTonePlayed : s.setToneNoDevice;
                          });
                        }
                      },
              ),
              const SizedBox(width: MpSpace.s2),
              Flexible(child: Para(s.frToneHint, hint: true)),
            ],
          ),
          if (_toneNote case final n?) Notice(n, icon: _toned ? MpIcons.check : MpIcons.warn),
          MpDisclosureRow(label: s.frAudioControls, icon: MpIcons.gear, open: _more,
            onPressed: () => setState(() {
              _more = !_more;
              if (!_more) _invalidAudio.clear();
            })),
          MpReveal(visible: _more, keepInView: true, child: Padding(
              padding: const EdgeInsets.only(top: MpSpace.s2),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: MpSpace.s2, children: [
                audioChannelField(context, channels, _channels,
                  onSelect: _audioBusy ? null : (pair) => _saveAudio((a) => a.channels..clear()..addAll(pair))),
                FieldRow(
                  label: s.setGain,
                  child: CommitField(
                    value: '${setup.settings.audio.gainDb.round()}',
                    name: s.setGain,
                    width: 100,
                    check: numberIn(context, -60, 12),
                    onEditing: (_, valid) => input('gain', valid),
                    onCommit: (v) => _saveAudio((a) => a.gainDb = parseNumber(v)),
                  ),
                ),
                FieldRow(
                  label: s.setDelay,
                  child: CommitField(
                    value: '${setup.settings.audio.delayMs.round()}',
                    name: s.setDelay,
                    width: 100,
                    check: numberIn(context, 0, 2000),
                    onEditing: (_, valid) => input('delay', valid),
                    onCommit: (v) => _saveAudio((a) => a.delayMs = parseNumber(v)),
                  ),
                ),
              ]))),
        ],
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: MpSwitch(value: setup.settings.audio.ndi, label: s.setNdiAudio,
            onChanged: _audioBusy ? null : (v) => _saveAudio((a) => a.ndi = v)),
        ),
        if (setup.settings.audio.ndi) Para(s.setNdiAudioHint, hint: true),
        const NdiNotice(),
      ],
    );
  }

  List<Widget> _libraryChoices(S s) {
    final found = _info.propresenter.isNotEmpty;
    return [
        if (found || backupPort != null) _Choice(
          title: s.frLibImport,
          body: found ? s.frLibFound(_info.propresenter, _info.propresenterPresentations)
              : _importFolder ?? s.frLibChoose,
          chosen: _library == _Library.import,
          onPressed: () async {
            final path = found ? '' : await backupPort?.folder(s.frLibImport);
            if (!mounted || path == null || !found && path.isEmpty) return;
            setState(() {
              _importFolder = path;
              _library = _Library.import;
            });
          },
        ),
        if (setup.canImport) _Choice(
          title: s.frLibSongs,
          body: _programs.isEmpty ? s.frLibSongsBody : s.frLibSongsFound(_programs.join(', ')),
          chosen: _library == _Library.songs,
          onPressed: () => setState(() => _library = _Library.songs),
        ),
        _Choice(
          title: s.frLibEmpty,
          body: s.frLibEmptyBody,
          chosen: _library == _Library.empty,
          onPressed: () => setState(() { _library = _Library.empty; _choseLibrary = true; }),
        ),
        if (_info.testLibraryAvailable) _Choice(
          title: s.frLibTest,
          body: s.frLibTestBody,
          chosen: _library == _Library.test,
          onPressed: () => setState(() => _library = _Library.test),
        ),
    ];
  }

  Widget _check(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final outputs = _outputs;
    final device = switch (_device) {
      '' => s.setDeviceNone,
      'default' => s.setDeviceDefault,
      final d => deviceFor(_info.audioDevices, d)?.name ?? d,
    };
    Widget line(bool? ok, String text, {bool result = false, Widget? action}) => Semantics(
      liveRegion: result || ok != true,
      child: Row(
        crossAxisAlignment: action == null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: MpIcon(ok == null ? MpIcons.reset : (ok ? MpIcons.check : MpIcons.warn), color: ok == false ? t.c.warn : t.c.text2),
          ),
          const SizedBox(width: MpSpace.s1),
          Expanded(child: Text(text, style: result || ok == false ? t.bodyStrong : t.body)),
          if (action != null) ...[const SizedBox(width: MpSpace.s1), action],
        ],
      ),
    );
    return SheetPage(
      title: s.frStepCheck,
      children: [
        if (_saved == null)
          line(null, s.frCheckSaving, result: true)
        else if (_saved == false)
          line(false, s.frCheckNotSaved(_saveError ?? ''))
        else ...[
          line(true, s.frCheckSaved, result: true),
          if (_importError != null)
            line(false, s.frCheckImportFailed(_importError!))
          else if (_importing)
            line(null, _library == _Library.test ? s.frCheckTestLoading : s.frCheckImporting)
          else if (_imported != null) ...[
            line(true, s.frCheckImported(_imported!.presentations)),
            line(true, _library == _Library.test ? s.frCheckOutputsTest : s.frCheckOutputsPP),
          ] else ...[
            line(true, _repeat ? s.frCheckKept : s.frCheckEmpty),
            if (outputs.isEmpty)
              line(true, _library == _Library.empty || _library == _Library.songs ? s.frLocalSummary : s.frCheckNoOutputs)
            else
              line(true, s.frCheckOutputs(outputs.length, outputs.map((o) => screenLabel(s, o.name)).join(', '))),
          ],
          if (_device.isNotEmpty)
            line(_toned, _toned ? s.frCheckTone(device) : s.frCheckNoTone(device),
              action: _toned || serviceOn(setup.show.air.value) ? null : MpButton(
                icon: MpIcons.play,
                label: s.setTestTone,
                tooltip: s.setTestToneTip,
                kind: ButtonKind.quiet,
                busy: _audioBusy,
                onPressed: _audioBusy ? null : () async {
                  setState(() => _audioBusy = true);
                  final ok = await setup.testTone();
                  if (mounted) {
                    setState(() {
                      _audioBusy = false;
                      _toned = ok;
                    });
                  }
                },
              ),
            )
          else line(true, device),
          if (setup.settings.audio.ndi) line(true, s.frNdiActive),
          line(true, networkListen(setup.settings.api.listen) ? s.frCheckNetwork : s.frCheckLocal,
            action: _importing || _importError != null || serviceOn(setup.show.air.value) ? null : MpButton(
              label: s.frApiSettings, tooltip: s.frApiSettingsTip, kind: ButtonKind.quiet,
              onPressed: _audioBusy ? null : widget.onApiSettings,
            ),
          ),
          const SizedBox(height: MpSpace.s2),
          if (_library == _Library.empty || _library == _Library.songs) ...[
            Para(s.frFirstService),
            if (!serviceOn(setup.show.air.value)) _practiceLink(s),
          ] else Para(s.frFinishHint, hint: true),
        ],
      ],
    );
  }
}

String _fpsName(double f) => switch (f) {
  _ when (f - 30000 / 1001).abs() < 0.01 => '29.97',
  _ when (f - 60000 / 1001).abs() < 0.01 => '59.94',
  _ => f.toStringAsFixed(f == f.roundToDouble() ? 0 : 2),
};

TableRow _head(BuildContext context, List<String> names) {
  final t = MpTheme.of(context);
  return TableRow(
    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: t.c.strokeSubtle))),
    children: [
      for (final n in names)
        Padding(padding: const EdgeInsets.fromLTRB(0, MpSpace.s1, MpSpace.s2, MpSpace.s1), child: Text(n, style: t.label)),
    ],
  );
}

Widget _cell(BuildContext context, Widget child) => Padding(
  padding: const EdgeInsets.fromLTRB(0, MpSpace.s0, MpSpace.s2, MpSpace.s0),
  child: ConstrainedBox(constraints: BoxConstraints(minHeight: MpTheme.of(context).height(44)), child: Align(alignment: Alignment.centerLeft, child: child)),
);

/// A step in the wizard's navigation: number (a check once done) and name.
class _StepRow extends StatelessWidget {
  const _StepRow({required this.n, required this.name, required this.current, required this.done, required this.onPressed});
  final VoidCallback? onPressed;
  final int n;
  final String name;
  final bool current, done;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    Widget row(PressState st) => AnimatedContainer(
        duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
        curve: MpMotion.easeOut,
        constraints: BoxConstraints(minHeight: t.height(MpHeight.row)),
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
        decoration: BoxDecoration(
          color: st.pressed ? t.c.bgControlPress : current ? t.c.select : st.hovered ? t.rowHover : null,
          borderRadius: BorderRadius.circular(MpRadius.control),
        ),
        child: Row(
          children: [
            Container(
              width: t.height(22),
              height: t.height(22),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: current ? t.c.text1 : null,
                border: Border.all(color: current ? t.c.text1 : (done ? t.c.text2 : t.c.strokeStrong)),
              ),
              child: done
                  ? MpTick(checked: true, color: t.c.text2, enter: true)
                  : Text('$n', style: t.caption.copyWith(color: current ? t.c.bgBase : t.c.text2)),
            ),
            const SizedBox(width: MpSpace.s1),
            Expanded(
              child: Text(
                name,
                style: current ? t.bodyStrong : t.body.copyWith(color: t.c.text2),
              ),
            ),
          ],
        ),
      );
    if (onPressed == null) return Semantics(selected: current, child: row(const PressState()));
    return Pressable(onPressed: onPressed, semanticLabel: name,
      builder: (context, state) => FocusRing(show: state.focused, child: row(state)));
  }
}

/// One of the library step's choices (prototype .choice): a title, what it means, the chosen one
/// outlined in the accent colour.
class _Choice extends StatelessWidget {
  const _Choice({required this.title, required this.body, required this.chosen, this.onPressed});
  final String title, body;
  final bool chosen;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 640),
      child: Pressable(
        onPressed: onPressed,
        selected: chosen,
        semanticLabel: '$title. $body',
        builder: (context, st) => FocusRing(
          show: st.focused,
          child: AnimatedContainer(
            duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
            curve: MpMotion.easeOut,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
            decoration: BoxDecoration(
              color: st.pressed ? t.c.bgControlPress : st.hovered && st.enabled ? t.c.bgControl : chosen ? t.c.select : t.c.bgRaised,
              borderRadius: BorderRadius.circular(MpRadius.card),
            ),
            foregroundDecoration: BoxDecoration(
              border: Border.all(color: chosen ? t.c.selectStroke : t.c.stroke, width: chosen ? 2 : 1),
              borderRadius: BorderRadius.circular(MpRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(title, style: t.bodyStrong.copyWith(color: st.enabled ? t.c.text1 : t.c.text4))),
                  MpTick(checked: chosen, color: t.c.text1),
                ]),
                const SizedBox(height: MpSpace.s0),
                Text(body, style: t.body.copyWith(color: st.enabled ? t.c.text2 : t.c.text4)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
