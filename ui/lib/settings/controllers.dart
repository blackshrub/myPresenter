import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import 'fields.dart';
import 'setup.dart';

/// MIDI devices and OSC are chosen here once, on the booth computer. The core runs their keys.
bool hasControllers(SetupController setup) =>
    setup.canConfigureDevices && setup.core.protocolMinor >= 89 && (setup.info.value?.settings.hasControllers() ?? false);

/// "note:60" as people read it on the device. 64 is the sustain pedal of every keyboard.
String controllerInput(S s, String input) {
  final [kind, number, ...] = [...input.split(':'), ''];
  return switch (kind) { 'note' => s.ctlNote(number), 'program' => s.ctlProgram(number), _ => number == '64' ? s.ctlSustain : s.ctlControl(number) };
}

/// The sections that have a letter (jumpLetter in state/slides.dart), by the names of the church's songs.
List<(String, String)> _sections(S s) => [('V', 'Verse'), ('P', 'PreChorus'), ('C', s.ctlChorus), ('B', 'Bridge'), ('R', 'Refrain'),
  ('T', 'Tag'), ('E', 'Ending'), ('O', 'Outro')];

/// What empties the screens stands last, away from the keys that are chosen most.
/// A pedal ([row] false) has no keys after it for the other slides.
List<(String, String)> controllerActions(S s, {bool row = true}) => [
  ('next', s.deckNext), ('previous', s.deckPrevious), ('next-card', s.ctlNextCard), ('previous-card', s.ctlPreviousCard),
  if (row) ('slides', s.ctlSlides),
  for (final (letter, name) in _sections(s)) ('section/$letter', s.ctlSection(name)),
  ('clear-text', s.clearSlideFull), ('clear-all', s.clearAll),
];

/// A row of slides takes this key and the 31 after it (ROW in core/src/controllers.rs).
String _rowName(S s, String input) {
  final [kind, number] = input.split(':');
  final first = int.parse(number), last = min(first + 31, 127);
  return kind == 'note' ? s.ctlNotes('$first', '$last') : s.ctlPrograms('$first', '$last');
}

String _actionName(S s, String action) => controllerActions(s).where((a) => a.$1 == action).firstOrNull?.$2 ?? switch (action.split('/')) {
  ['slide', final number] => s.ctlSlide(number),
  ['section', final name] => s.ctlSection(name),
  _ => action,
};

class ControllersPanel extends StatefulWidget {
  const ControllersPanel({super.key, required this.setup, required this.controllers, required this.onChange, required this.onHelp});
  final SetupController setup;
  final ControllerSettings controllers;
  final Future<void> Function(void Function(Settings) edit) onChange;
  /// Opens the guide at the OSC messages.
  final VoidCallback onHelp;

  @override
  State<ControllersPanel> createState() => _ControllersPanelState();
}

class _ControllersPanelState extends State<ControllersPanel> {
  static const double _width = 640;
  ControllerList? _now;
  Timer? _next, _fade;
  int? _count;
  late (String, bool, int) _source;
  /// The key pressed last while this page is open, and whether that was just now.
  String _pressed = '';
  bool _fresh = false;

  ControllerSettings get _set => widget.controllers;
  bool get _listening => _set.midiDevice.isNotEmpty || _set.osc;

  (String, bool, int) get _sourceNow => (_set.midiDevice, _set.osc, _set.oscPort);

  @override
  void initState() {
    super.initState();
    _source = _sourceNow;
    _look();
  }

  @override
  void didUpdateWidget(ControllersPanel old) {
    super.didUpdateWidget(old);
    if (_source == _sourceNow) return;
    // Another device or port: listen to it now, and forget the key of the old device.
    if (_source.$1 != _set.midiDevice) _pressed = '';
    _source = _sourceNow;
    unawaited(_look());
  }

  @override
  void dispose() {
    _next?.cancel();
    _fade?.cancel();
    // The keys work again at once.
    if (_listening) unawaited(_ask(false).then<void>((_) {}, onError: (_) {}));
    super.dispose();
  }

  Future<Response> _ask(bool learn) =>
      widget.setup.core.request(Request(findControllers: FindControllers(learn: learn)), timeout: const Duration(seconds: 5));

  Future<void> _look() async {
    _next?.cancel();
    try {
      final now = (await _ask(_listening)).controllers;
      if (!mounted) return;
      setState(() {
        if (_count != null && now.count != _count && now.lastInput.isNotEmpty) {
          _pressed = now.lastInput;
          _fresh = true;
          _fade?.cancel();
          _fade = Timer(const Duration(milliseconds: 900), () { if (mounted) setState(() => _fresh = false); });
        }
        _count = now.count;
        _now = now;
      });
    } on CoreError {
      // The strip says that the booth is away. The next try follows.
    }
    // Two questions can overlap after a change. Only one timer goes on.
    _next?.cancel();
    if (mounted) _next = Timer(Duration(milliseconds: _listening ? 250 : 2000), _look);
  }

  Future<void> _change(void Function(ControllerSettings) edit) async {
    await widget.onChange((st) => edit(st.ensureControllers()));
    if (mounted) unawaited(_look());
  }

  void _setKey(String input, String action) => unawaited(_change((c) {
    final key = c.keys.where((k) => k.input == input).firstOrNull;
    if (key == null) { c.keys.add(ControllerKey(input: input, action: action)); } else { key.action = action; }
  }));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context), now = _now, device = _set.midiDevice;
    Widget title(String text) => Semantics(header: true, child: Text(text, style: t.subtitle));
    Widget warning(String text) => Padding(padding: const EdgeInsets.only(top: MpSpace.s1),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: MpIcon(MpIcons.warn, color: t.c.warn)),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(text, style: t.body)),
      ]));
    return ConstrainedBox(constraints: const BoxConstraints(maxWidth: _width), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_listening) ...[Para(s.ctlHeld, hint: true), const SizedBox(height: MpSpace.s3)],
      title(s.ctlMidi),
      const SizedBox(height: MpSpace.s1),
      Para(s.ctlLead),
      const SizedBox(height: MpSpace.s2),
      if (now == null) Notice(s.ctlLooking, icon: MpIcons.clock)
      else if (!now.midiAvailable && device.isEmpty) Para(s.ctlNoMidi, hint: true)
      else if (now.devices.isEmpty && device.isEmpty) Para(s.ctlNoDevice, hint: true)
      else FieldRow(label: s.ctlDevice, child: ChoiceMenu<String>(label: s.ctlDevice, tooltip: s.ctlDeviceTip, selected: device,
        selectedLabel: device.isEmpty ? s.ctlPick : device,
        values: [('', s.scrNone), for (final name in {...now.devices, if (device.isNotEmpty) device}) (name, name)],
        onSelect: (v) => unawaited(_change((c) => c.midiDevice = v)))),
      if (now != null && device.isNotEmpty) ...[
        if (!now.devices.contains(device)) warning(s.ctlLost) else ...[const SizedBox(height: MpSpace.s2), _last(s, t, now)],
        const SizedBox(height: MpSpace.s2),
        for (final key in _set.keys) Padding(key: ValueKey(key.input), padding: const EdgeInsets.symmetric(vertical: MpSpace.s0),
          child: _frame(t, _fresh && key.input == _pressed, _key(s, t, key.input, key.action, saved: true))),
      ],
      const SizedBox(height: MpSpace.s5),
      title(s.ctlOsc),
      const SizedBox(height: MpSpace.s1),
      Para(s.ctlOscLead),
      const SizedBox(height: MpSpace.s2),
      MpSwitch(value: _set.osc, label: s.ctlOscOn, minHeight: 36, onChanged: (on) => unawaited(_change((c) => c.osc = on))),
      if (_set.osc) ...[
        if (now != null && now.oscError.isNotEmpty) warning(s.ctlOscTaken),
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.ctlOscPort, child: CommitField(value: '${_set.oscPort}', name: s.ctlOscPort, width: 112,
          check: (v) => int.tryParse(v, radix: 10) == null ? s.setRange('1024', '65535') : numberIn(context, 1024, 65535)(v),
          onCommit: (v) => unawaited(_change((c) => c.oscPort = int.parse(v))))),
        if (now != null && now.oscError.isEmpty) ...[
          const SizedBox(height: MpSpace.s1),
          FieldRow(label: s.ctlOscAddress, child: Text(now.address.isEmpty ? s.ctlOscNoNetwork : now.address, style: t.body)),
          const SizedBox(height: MpSpace.s1),
          Semantics(liveRegion: true, child: now.lastMessage.isNotEmpty && !now.messageKnown ? warning(s.ctlOscUnknown(now.lastMessage))
            : FieldRow(label: s.ctlOscLast, child: Text(now.lastMessage.isEmpty ? s.ctlOscNone : _message(s, now.lastMessage), style: t.body))),
        ],
        const SizedBox(height: MpSpace.s1),
        MpDisclosureRow(flush: true, label: s.ctlOscGuide, icon: MpIcons.book, onPressed: widget.onHelp),
      ],
    ]));
  }

  /// The key pressed last, always in this place, with what it does now.
  Widget _last(S s, MpTheme t, ControllerList now) {
    final own = _set.keys.where((k) => k.input == _pressed).firstOrNull?.action;
    final part = now.lastInput == _pressed ? now.lastAction : '';
    return _frame(t, _pressed.isNotEmpty, _pressed.isEmpty
      ? SizedBox(height: t.height(MpHeight.control), child: Align(alignment: Alignment.centerLeft, child: Text(s.ctlPress, style: t.body)))
      : Semantics(liveRegion: true, child: _key(s, t, _pressed, own ?? (part.isEmpty ? null : part))));
  }

  /// "/mypresenter/next (Next slide)"
  String _message(S s, String address) {
    final name = controllerActions(s).where((a) => address == '/mypresenter/${a.$1}').firstOrNull?.$2;
    return name == null ? address : '$address ($name)';
  }

  Widget _frame(MpTheme t, bool marked, Widget child) => AnimatedContainer(
    duration: t.reducedMotion ? Duration.zero : MpMotion.durMenu, curve: MpMotion.easeOut,
    padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s1, MpSpace.s1, MpSpace.s1),
    decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.card),
      color: t.c.bgControl.withValues(alpha: marked ? .45 : 0), border: Border.all(color: marked ? t.c.strokeStrong : t.c.strokeSubtle)),
    child: child);

  /// One key and what it does. [action] is null for a key that has no action yet.
  Widget _key(S s, MpTheme t, String input, String? action, {bool saved = false}) {
    final name = saved && action == 'slides' ? _rowName(s, input) : controllerInput(s, input);
    return Row(children: [
      // The menu stands below the menu of the device: the label column of FieldRow, less the frame.
      SizedBox(width: 192 - MpSpace.s2 - 1, child: Padding(padding: const EdgeInsets.only(right: MpSpace.s1), child: Text(name, style: t.bodyStrong))),
      Expanded(child: ChoiceMenu<String>(label: '${s.ctlAction} · $name', tooltip: s.ctlActionTip, placeholder: s.ctlChoose,
        searchable: false, selected: action, selectedLabel: action == null ? null : _actionName(s, action), values: controllerActions(s, row: !input.startsWith('cc:')),
        onSelect: (v) => _setKey(input, v))),
      const SizedBox(width: MpSpace.s1),
      if (saved) MpButton(icon: MpIcons.trash, kind: ButtonKind.ghost, semanticLabel: '${s.ctlRemove} · $name', tooltip: s.ctlRemoveTip,
        onPressed: () => unawaited(_change((c) => c.keys.removeWhere((k) => k.input == input))))
      else SizedBox(width: t.height(MpHeight.control)),
    ]);
  }
}
