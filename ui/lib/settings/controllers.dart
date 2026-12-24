import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import 'fields.dart';
import 'setup.dart';

/// MIDI devices and OSC are chosen here once, on the booth computer. The core runs their keys.
bool hasControllers(SetupController setup) =>
    setup.canConfigureDevices && setup.core.protocolMinor >= 89 && (setup.info.value?.settings.hasControllers() ?? false);

/// "note:60" as people read it on the device.
String controllerInput(S s, String input) {
  final [kind, number, ...] = [...input.split(':'), ''];
  return switch (kind) { 'note' => s.ctlNote(number), 'program' => s.ctlProgram(number), _ => s.ctlControl(number) };
}

/// The sections that have a letter (jumpLetter in state/slides.dart), by the names of the church's songs.
const _sections = [('V', 'Verse'), ('P', 'PreChorus'), ('C', 'Chorus'), ('B', 'Bridge'), ('R', 'Refrain'), ('T', 'Tag'), ('E', 'Ending'), ('O', 'Outro')];

List<(String, String)> controllerActions(S s) => [
  ('next', s.deckNext), ('previous', s.deckPrevious), ('next-card', s.ctlNextCard), ('previous-card', s.ctlPreviousCard),
  ('clear-text', s.clearSlideFull), ('clear-all', s.clearAll),
  ('slides', s.ctlSlides),
  for (final (letter, name) in _sections) ('section/$letter', s.ctlSection(name)),
];

String _actionName(S s, String action) => controllerActions(s).where((a) => a.$1 == action).firstOrNull?.$2 ?? switch (action.split('/')) {
  ['slide', final number] => s.slideNumber(int.tryParse(number) ?? 0),
  ['section', final name] => s.ctlSection(name),
  _ => action,
};

class ControllersPanel extends StatefulWidget {
  const ControllersPanel({super.key, required this.setup, required this.controllers, required this.onChange});
  final SetupController setup;
  final ControllerSettings controllers;
  final Future<void> Function(void Function(Settings) edit) onChange;

  @override
  State<ControllersPanel> createState() => _ControllersPanelState();
}

class _ControllersPanelState extends State<ControllersPanel> {
  static const double _width = 640;
  ControllerList? _now;
  Timer? _next, _fade;
  int? _count;
  late String _device;
  /// The key pressed last while this page is open, and whether that was just now.
  String _pressed = '';
  bool _fresh = false;

  ControllerSettings get _set => widget.controllers;
  bool get _listening => _set.midiDevice.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _device = _set.midiDevice;
    _look();
  }

  @override
  void didUpdateWidget(ControllersPanel old) {
    super.didUpdateWidget(old);
    if (_device == _set.midiDevice) return;
    // Another device: listen to it now, and forget the key of the old one.
    _device = _set.midiDevice;
    _pressed = '';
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
    final fresh = _listening && _pressed.isNotEmpty && !_set.keys.any((k) => k.input == _pressed);
    Widget title(String text) => Semantics(header: true, child: Text(text, style: t.subtitle));
    return ConstrainedBox(constraints: const BoxConstraints(maxWidth: _width), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      title(s.ctlMidi),
      const SizedBox(height: MpSpace.s1),
      Para(s.ctlLead),
      const SizedBox(height: MpSpace.s2),
      if (now == null) Notice(s.ctlLooking, icon: MpIcons.clock)
      else if (!now.midiAvailable && device.isEmpty) Para(s.ctlNoMidi, hint: true)
      else if (now.devices.isEmpty && device.isEmpty) Para(s.ctlNoDevice, hint: true)
      else FieldRow(label: s.ctlDevice, child: ChoiceMenu<String>(label: s.ctlDevice, tooltip: s.ctlDeviceTip, selected: device,
        values: [('', s.scrNone), for (final name in {...now.devices, if (device.isNotEmpty) device}) (name, name)],
        onSelect: (v) => unawaited(_change((c) => c.midiDevice = v)))),
      if (now != null && _listening) ...[
        if (!now.devices.contains(device)) Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Notice(s.ctlLost, icon: MpIcons.warn))
        else ...[
          const SizedBox(height: MpSpace.s3),
          Para(s.ctlPress),
          const SizedBox(height: MpSpace.s0),
          Para(s.ctlHeld, hint: true),
        ],
        const SizedBox(height: MpSpace.s2),
        for (final key in _set.keys) _row(s, t, key.input, key.action),
        if (fresh) _row(s, t, _pressed, null),
      ],
      const SizedBox(height: MpSpace.s5),
      title(s.ctlOsc),
      const SizedBox(height: MpSpace.s1),
      Para(s.ctlOscLead),
      const SizedBox(height: MpSpace.s2),
      MpSwitch(value: _set.oscPort != 0, label: s.ctlOscOn, minHeight: 36,
        onChanged: (on) => unawaited(_change((c) => c.oscPort = on ? 9000 : 0))),
      if (_set.oscPort != 0) ...[
        const SizedBox(height: MpSpace.s1),
        FieldRow(label: s.ctlOscPort, child: CommitField(value: '${_set.oscPort}', name: s.ctlOscPort, width: 112,
          check: (v) => int.tryParse(v, radix: 10) == null ? s.setRange('1024', '65535') : numberIn(context, 1024, 65535)(v),
          onCommit: (v) => unawaited(_change((c) => c.oscPort = int.parse(v))))),
        const SizedBox(height: MpSpace.s1),
        if (now != null && now.oscError.isNotEmpty) Notice(s.ctlOscTaken, icon: MpIcons.warn)
        else Para(s.ctlOscSend, hint: true),
      ],
    ]));
  }

  /// One key and what it does. [action] is null for a key that was pressed and has no action yet.
  Widget _row(S s, MpTheme t, String input, String? action) {
    final name = controllerInput(s, input), now = _fresh && input == _pressed;
    return Padding(key: ValueKey(input), padding: const EdgeInsets.symmetric(vertical: MpSpace.s0), child: AnimatedContainer(
      duration: t.reducedMotion ? Duration.zero : MpMotion.durMenu, curve: MpMotion.easeOut,
      padding: const EdgeInsets.fromLTRB(MpSpace.s2, MpSpace.s1, MpSpace.s1, MpSpace.s1),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(MpRadius.card),
        color: now ? t.c.bgControl : t.c.bgControl.withValues(alpha: 0), border: Border.all(color: now ? t.c.strokeStrong : t.c.strokeSubtle)),
      child: Row(children: [
        Expanded(child: Semantics(liveRegion: action == null, child: Text(name, style: t.bodyStrong))),
        SizedBox(width: 336, child: ChoiceMenu<String>(label: '${s.ctlAction} · $name', tooltip: s.ctlActionTip, placeholder: s.ctlChoose,
          searchable: false, selected: action, selectedLabel: action == null ? null : _actionName(s, action), values: controllerActions(s),
          onSelect: (v) => _setKey(input, v))),
        const SizedBox(width: MpSpace.s1),
        MpButton(icon: MpIcons.trash, kind: ButtonKind.ghost, semanticLabel: '${s.ctlRemove} · $name', tooltip: s.ctlRemoveTip,
          onPressed: action == null ? () => setState(() => _pressed = '')
            : () => unawaited(_change((c) => c.keys.removeWhere((k) => k.input == input)))),
      ]),
    ));
  }
}
