import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show GeneratedMessageGenericExtensions, Item, Layer, LiveGraphic, ScreenInfo;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart';
import '../settings/setup.dart';
import '../state/show.dart';
import 'air_pane.dart' show Monitor;
import 'media_preview.dart' show screenAspect;
import 'output_status.dart';
import 'playlist_pane.dart' show Watch;
import 'previews.dart';

List<ScreenInfo> graphicScreens(ShowController c, SetupController setup) => [
  for (final screen in liveOutputs(c.lib.value, setup.info.value))
    if (!screen.stage) screen,
];

/// The card a name banner most likely introduces: the live card, else the next card with a
/// speaker or title, else the last one before it.
Item? speakerCard(ShowController c) {
  final r = c.lib.value.rundown(c.playlistId.value);
  if (r == null) return null;
  final cards = [for (final g in r.segments) ...g.items];
  final position = c.livePositionFor(r.id);
  final live = position == null ? null : flat(r).ids.elementAtOrNull(position);
  final at = cards.indexWhere((i) => i.id == live).clamp(0, cards.length);
  bool named(Item i) => i.speaker.trim().isNotEmpty || i.topic.trim().isNotEmpty;
  return cards.skip(at).where(named).firstOrNull ?? cards.take(at).where(named).lastOrNull;
}

/// The same form in Edit and Live. Only the latter has a path to the output.
void openGraphic(BuildContext context, ShowController show, SetupController setup, {Previews? live, String? point}) {
  openReview(
    context,
    S.of(context).graphicTitle,
    (close) => _GraphicForm(show: show, setup: setup, live: live, point: point, close: close),
    width: 660,
  );
}

class _GraphicForm extends StatefulWidget {
  const _GraphicForm({required this.show, required this.setup, required this.close, this.live, this.point});
  final ShowController show;
  final SetupController setup;
  final Previews? live;
  final String? point;
  final VoidCallback close;
  @override
  State<_GraphicForm> createState() => _GraphicFormState();
}

class _GraphicFormState extends State<_GraphicForm> {
  final _head = TextEditingController(), _detail = TextEditingController();
  final _first = FocusNode(), _second = FocusNode();
  final _duration = TextEditingController();
  final _timeFocus = FocusNode();
  bool _custom = false;
  late final LiveGraphic _value;
  int? _background;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final c = widget.show;
    final outputs = graphicScreens(c, widget.setup);
    final destination =
        outputs.where((s) => isBroadcastOutput(s.id, s.name)).firstOrNull ??
        outputs.where((s) => s.alpha).firstOrNull ??
        outputs.firstOrNull;
    final draft = widget.point != null && c.graphicDraft.value?.headline != widget.point
        ? null
        : c.graphicDraft.value ?? c.air.value.graphic;
    // The banner stays off until the operator shows it. It starts from the card's speaker and title.
    final talk = draft == null && widget.point == null ? speakerCard(c) : null;
    _value =
        (draft?.deepCopy()?..clearTakeId()) ??
        LiveGraphic(
          screenId: destination?.id,
          seconds: 8,
          sermon: widget.point != null,
          headline: widget.point ?? talk?.speaker.trim(),
          detail: talk?.topic.trim(),
        );
    if (c.core.protocolMinor < 50) _value.clearTop();
    _head.text = _value.headline;
    ensureEditorFont(_value.headline + _value.detail);
    _detail.text = _value.detail;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _first.requestFocus();
    });
  }

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _head.dispose();
    _detail.dispose();
    _timeFocus.dispose();
    _duration.dispose();
    super.dispose();
  }

  // Compare the measured width at the smallest readable type size with the
  // usable width of the plate. Character count alone misses wide glyphs.
  bool _fits(String line, double aspect, bool main) {
    if (line.runes.length > (main ? 64 : 80) || RegExp(r'[\x00-\x1F\x7F-\x9F]').hasMatch(line)) return false;
    final p = TextPainter(
      text: TextSpan(text: line, style: _type(main, main ? 34 : 25)),
      textDirection: TextDirection.ltr,
    )..layout();
    final allowed = (_value.sermon ? .831 : .596) * aspect * 1080;
    final fits = p.width <= allowed;
    p.dispose();
    return fits;
  }

  void _split() {
    final line = _head.text.trim();
    final gaps = RegExp(r'\s+').allMatches(line).toList();
    if (gaps.isEmpty) return;
    final cut = gaps.reduce((a, b) => (a.start - line.length / 2).abs() < (b.start - line.length / 2).abs() ? a : b);
    setState(() {
      _head.text = _value.headline = line.substring(0, cut.start);
      _detail.text = _value.detail = line.substring(cut.end);
    });
    _second.requestFocus();
  }

  int? get _seconds {
    if (!_custom) return _value.seconds;
    final raw = _duration.text.trim();
    if (!RegExp(r'^[0-9]{1,3}$').hasMatch(raw)) return null;
    final n = int.parse(raw);
    return n >= 1 && n <= 600 ? n : null;
  }

  LiveGraphic get _draft => _value.deepCopy()..seconds = _seconds!;

  void _setTime(int seconds) {
    if (seconds >= 0) {
      setState(() {
        _custom = false;
        _value.seconds = seconds;
      });
      return;
    }
    _duration.text = _value.seconds == 0 ? '' : _value.seconds.toString();
    setState(() => _custom = true);
    _timeFocus.requestFocus();
  }

  Future<void> _take() async {
    if (_sending || _seconds == null) return;
    setState(() => _sending = true);
    final sent = _draft;
    final ok = await widget.show.takeGraphic(sent);
    if (!mounted) return;
    if (ok && _seconds != null && _draft == sent) {
      widget.close();
    } else {
      setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.show, live = widget.live;
    final s = S.of(context), t = MpTheme.of(context);
    // Keep the duration and position visible above the action bar on short windows.
    final height = MediaQuery.sizeOf(context).height;
    final previewHeight = (height - 436).clamp(64.0, 340.0);
    Widget field(String name, Widget child) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(name, style: t.label),
        const SizedBox(height: MpSpace.s0),
        child,
      ],
    );
    Widget fields(Widget left, Widget? second) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        if (second != null) ...[
          const SizedBox(width: MpSpace.s3),
          Expanded(child: second),
        ],
      ],
    );
    const gap = SizedBox(height: MpSpace.s2);
    return Watch(
      [
        c.air,
        c.core.link,
        c.graphicBusy,
        c.lib,
        widget.setup.info,
        c.hiddenOutputs,
        if (live != null) ...[live.textures, live.pictures],
      ],
      (_) {
        final outputs = graphicScreens(c, widget.setup);
        final target = outputs.where((e) => e.id == _value.screenId).firstOrNull;
        final name = target == null ? '' : liveOutputName(s, target);
        final hidden = c.hiddenOutputs.value.contains(_value.screenId);
        final aspect = screenAspect(target);
        final head = _value.headline, detail = _value.detail;
        final title = _value.sermon ? s.graphicHeadline : s.graphicPerson;
        final sub = _value.sermon ? s.graphicNote : s.graphicRole;
        final valid = _fits(head, aspect, true) && _fits(detail, aspect, false);
        final invalidDuration = _seconds == null;
        final ready = valid && head.isNotEmpty && target != null && !_sending && !invalidDuration;
        final texture = live?.textures.value[_value.screenId], picture = live?.pictures.value[_value.screenId];
        final hasFeed =
            c.boothConnected &&
            !hidden &&
            (texture != null || picture != null) &&
            c.air.value.graphic?.screenId != _value.screenId;
        final bg = hasFeed
            ? _background ?? 2
            : _background == 1
            ? 1
            : 0;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(s.graphicTitle, style: t.subtitle)),
                MpButton(icon: MpIcons.x, tooltip: s.graphicCloseTip, semanticLabel: s.close, kind: ButtonKind.ghost, onPressed: widget.close),
              ],
            ),
            gap,
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    fields(
                      field(
                        s.graphicStyle,
                        ChoiceMenu<bool>(
                          label: s.graphicStyle,
                          selected: _value.sermon,
                          values: [(false, s.graphicPerson), (true, s.graphicSermon)],
                          onSelect: (v) => setState(() => _value.sermon = v),
                        ),
                      ),
                      field(
                        s.graphicOutput,
                        target != null && outputs.length == 1
                            ? SizedBox(height: t.height(MpHeight.control), child: Align(alignment: Alignment.centerLeft,
                                child: MpTooltip(message: name, onlyWhenClipped: true,
                                  child: Text(name, style: t.body, maxLines: 1, overflow: TextOverflow.ellipsis))))
                            : ChoiceMenu<String>(
                                label: s.graphicOutput,
                                selected: target?.id,
                                placeholder: s.graphicMissing,
                                values: [for (final e in outputs) (e.id, liveOutputName(s, e))],
                                onSelect: (v) => setState(() => _value.screenId = v),
                              ),
                      ),
                    ),
                    gap,
                    Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxHeight: previewHeight),
                        child: AspectRatio(
                          aspectRatio: aspect,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (bg == 2)
                                ExcludeSemantics(
                                  child: Monitor(text: '', texture: texture, picture: picture, aspect: aspect),
                                )
                              else
                                ColoredBox(color: bg == 0 ? const Color(0xff161e2a) : const Color(0xfff5f3ed)),
                              if (head.isNotEmpty)
                                _Plate(graphic: _value)
                              else
                                Align(
                                  alignment: _value.top ? Alignment.topCenter : Alignment.bottomCenter,
                                  child: Container(
                                    margin: const EdgeInsets.all(MpSpace.s3),
                                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xAA181A1D),
                                      borderRadius: BorderRadius.circular(MpRadius.control),
                                      border: Border.all(color: t.c.stroke),
                                    ),
                                    child: Text(
                                      title,
                                      style: t.caption.copyWith(color: t.c.text3),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Flexible(child: Text(s.graphicBehind, style: t.caption.copyWith(color: t.c.text2))),
                      const SizedBox(width: MpSpace.s1),
                      Flexible(child: ChoiceMenu<int>(
                        label: s.graphicBehind, kind: ButtonKind.ghost, width: 204,
                        selected: bg, tooltip: s.graphicBehindTip,
                        values: [if (hasFeed) (2, s.monitorFromBooth), (0, s.graphicDark), (1, s.graphicLight)],
                        onSelect: (v) => setState(() => _background = v),
                      )),
                    ]),
                    gap,
                    fields(
                      field(
                        title,
                        MpTextField(
                          key: const ValueKey('graphicHeadline'),
                          controller: _head,
                          focusNode: _first,
                          selectAllOnFocus: true,
                          name: title,
                          onEscape: widget.close,
                          onSubmitted: (_) => _second.requestFocus(),
                          onChanged: (v) {
                            ensureEditorFont(v);
                            setState(() => _value.headline = v.trim());
                          },
                        ),
                      ),
                      field(
                        sub,
                        MpTextField(
                          key: const ValueKey('graphicDetail'),
                          controller: _detail,
                          focusNode: _second,
                          name: sub,
                          onEscape: widget.close,
                          onChanged: (v) {
                            ensureEditorFont(v);
                            setState(() => _value.detail = v.trim());
                          },
                        ),
                      ),
                    ),
                    if (!valid)
                      Row(
                        children: [
                          Expanded(
                            child: Text(s.graphicTooLong, style: t.body.copyWith(color: t.c.warn)),
                          ),
                          if (detail.isEmpty && head.contains(' ')) MpButton(label: s.graphicWrap, tooltip: s.graphicWrapTip, onPressed: _split),
                        ],
                      ),
                    gap,
                    fields(
                      field(
                        _custom ? s.graphicDurationBounds : s.graphicTime,
                        _custom ? Row(children: [
                          Expanded(child: MpTextField(
                            key: const ValueKey('graphicDuration'),
                            controller: _duration, focusNode: _timeFocus, selectAllOnFocus: true,
                            name: s.graphicDurationBounds, hint: '1–600', keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            onEscape: () => _setTime(_value.seconds),
                            onSubmitted: (_) { if (_seconds != null) _setTime(_seconds!); },
                          )),
                          MpButton(tooltip: s.graphicDurationUndoTip, icon: MpIcons.x, kind: ButtonKind.ghost,
                            onPressed: () => _setTime(_value.seconds)),
                        ]) : ChoiceMenu<int>(
                          key: const ValueKey('graphicTime'),
                          label: s.graphicTime,
                          selected: _value.seconds,
                          values: [
                            for (final n in {5, 8, 12, 20, if (_value.seconds > 0) _value.seconds})
                              (n, s.graphicSeconds('$n')),
                            (-1, s.graphicDurationCustom),
                            (0, s.graphicHold),
                          ],
                          onSelect: _setTime,
                        ),
                      ),
                      c.core.protocolMinor >= 50 ? field(
                        s.edPosition,
                        ChoiceMenu<bool>(
                          key: const ValueKey('graphicPosition'), label: s.edPosition, selected: _value.top,
                          values: [(false, s.edBottom), (true, s.edTop)],
                          onSelect: (v) => setState(() => _value.top = v),
                        ),
                      ) : null,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: MpSpace.s3),
            Row(
              children: [
                if (invalidDuration || hidden || target == null)
                  Expanded(
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        invalidDuration ? s.graphicTimeInvalid : hidden ? s.liveOutputHidden : s.graphicMissing,
                        style: t.caption.copyWith(color: t.c.warn),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                MpButton(
                  key: const ValueKey('saveGraphic'),
                  label: s.graphicKeep,
                  tooltip: s.graphicKeepTip,
                  kind: live == null ? ButtonKind.primary : ButtonKind.quiet,
                  large: true,
                  onPressed: !ready
                      ? null
                      : () {
                          c.graphicDraft.value = _draft;
                          c.say(StatusNote(Note.editor, arg: s.graphicSaved));
                          widget.close();
                        },
                ),
                if (live != null && target != null) ...[
                  const SizedBox(width: MpSpace.s1),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 295),
                    child: MpButton(
                      key: const ValueKey('takeGraphic'),
                      label: s.graphicOn(name),
                      tooltip: s.graphicOnTip(name),
                      kind: ButtonKind.primary,
                      large: true,
                      busy: _sending,
                      wrapLabel: true,
                      maxLabelLines: 2,
                      onPressed: ready && !c.graphicBusy.value && !hidden && c.boothConnected && c.liveControlsAvailable ? _take : null,
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

TextStyle _type(bool main, double size) => TextStyle(
  fontFamily: MpFont.text.first,
  fontFamilyFallback: displayFontFallback,
  fontSize: size,
  fontWeight: main ? FontWeight.w700 : FontWeight.w400,
  height: 1.15,
  color: main ? const Color(0xffffffff) : const Color(0xffd2e3ef),
);

class _Plate extends StatelessWidget {
  const _Plate({required this.graphic});
  final LiveGraphic graphic;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, box) {
      final v = graphic, w = box.maxWidth, h = box.maxHeight;
      final height = h * (v.detail.isEmpty ? .112 : .161);
      Widget line(String text, double y, double size, double area, bool main) => Positioned(
        top: y * h,
        left: w * .022,
        right: w * .022,
        height: area * h,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(text, textScaler: TextScaler.noScaling, maxLines: 1, style: _type(main, size * h)),
        ),
      );
      return Stack(
        children: [
          Positioned(
            top: v.top ? h * .084 : null,
            bottom: v.top ? null : h * .084,
            left: w * .0625,
            width: w * (v.sermon ? .875 : .64),
            height: height,
            child: ColoredBox(
              color: const Color(0xf209111c),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: w * .004,
                    child: ColoredBox(color: v.sermon ? const Color(0xfff5ba63) : const Color(0xff57dbc4)),
                  ),
                  line(v.headline, .018, .053, .076, true),
                  if (v.detail.isNotEmpty) line(v.detail, .089, .034, .056, false),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A saved graphic can be taken again directly. Never silently re-target a
/// missing or hidden screen. The confirmed booth layer always takes priority.
class GraphicAction extends StatefulWidget {
  const GraphicAction({super.key, required this.show, required this.setup, required this.edit});
  final ShowController show;
  final SetupController setup;
  final VoidCallback edit;
  @override
  State<GraphicAction> createState() => _GraphicActionState();
}

class _GraphicActionState extends State<GraphicAction> {
  ShowController get show => widget.show;
  SetupController get setup => widget.setup;
  Timer? _repeat;

  // A booth confirmation can turn Show into Hide under the pointer
  // between two taps. This guard stays local to the button. F4 stays instant.
  void _press(LiveGraphic? active, LiveGraphic draft) {
    if (_repeat?.isActive == true || show.graphicBusy.value || active != show.air.value.graphic) return;
    _repeat = Timer(kDoubleTapTimeout, () {});
    if (active != null) {
      if (show.core.protocolMinor >= 50) {
        unawaited(show.hideGraphic(active));
      } else {
        unawaited(show.clear(Layer.LAYER_PROPS));
      }
    } else if (show.graphicDraft.value == draft) {
      unawaited(show.takeGraphic(draft));
    }
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Watch([show.air, show.graphicDraft, show.graphicBusy, show.core.link, show.lib, show.hiddenOutputs, setup.info], (_) {
        final active = show.air.value.graphic;
        final g = active ?? show.graphicDraft.value;
        if (g == null || show.core.protocolMinor < 49 || !show.liveControlsAvailable) return const SizedBox.shrink();
        final s = S.of(context);
        final screen = graphicScreens(show, setup).where((v) => v.id == g.screenId).firstOrNull;
        final name = screen == null ? '' : liveOutputName(s, screen);
        final disabled = screen == null || show.hiddenOutputs.value.contains(g.screenId) ||
            g.top && show.core.protocolMinor < 50;
        final label = active != null
            ? show.core.protocolMinor >= 50 ? s.graphicHide : s.clearPropsFull
            : disabled
            ? s.graphicTitle
            : s.graphicOn(name);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          child: Row(
            children: [
              Expanded(
                child: MpButton(
                  key: const ValueKey('graphicAction'),
                  label: label,
                  overline: g.headline,
                  large: true,
                  tooltip: '${g.headline} · $label',
                  expand: true,
                  busy: show.graphicBusy.value,
                  onPressed: !show.boothConnected
                      ? null
                      : active == null && disabled ? widget.edit : () => _press(active, g),
                ),
              ),
              MpButton(
                icon: MpIcons.layers,
                large: true,
                kind: ButtonKind.ghost,
                tooltip: s.graphicPrepareTip,
                onPressed: widget.edit,
              ),
            ],
          ),
        );
      });
}
