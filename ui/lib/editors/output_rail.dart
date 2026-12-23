part of 'look_editor.dart';

typedef _DesignObject = ({String text, String? detail, MpIcons icon, ShapeForm? form, bool hidden, bool locked});

String? _layerDetail(Element e, {bool fixed = false}) {
  if (e.hasImage() && e.image.path.isNotEmpty) return e.image.path.split(RegExp(r'[\\/]')).last;
  if (e.hasText() && (fixed || e.text.name == _fixedText) && e.text.text.trim().isNotEmpty) {
    return e.text.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
  return null;
}

String _purpose(S s, ScreenInfo target) {
  if (target.stage) return s.outputStage;
  final name = target.name.toLowerCase();
  if (name == 'broadcast' || name == 'stream' || name == 'siaran') return s.outputStream;
  return target.alpha ? s.outputAlpha : s.outputRoom;
}

String _targetLabel(S s, ScreenInfo target) {
  final role = _purpose(s, target);
  final name = liveOutputName(s, target);
  return name.trim().toLowerCase() == role.toLowerCase() ? name : '$name · $role';
}

/// Small program thumbnails are requested after the main picture has settled.
/// Keep each request independent of edits to unrelated audience outputs.
class _OutputTile extends StatelessWidget {
  const _OutputTile({super.key, required this.compact, required this.output, required this.setup, required this.request, required this.selected,
    required this.onSelect});
  final bool compact;
  final ScreenInfo output;
  final SetupController setup;
  final RenderOutput request;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), c = t.c;
    final s = S.of(context);
    final purpose = _purpose(s,output);
    final dimensions = output.width > 0 && output.height > 0 ? '${output.width} × ${output.height}' : '';
    final sameName = liveOutputName(s, output).toLowerCase() == purpose.toLowerCase();
    final description = sameName ? dimensions : purpose;
    final info = [screenLabel(s, output.name), if (!sameName) purpose, if (dimensions.isNotEmpty) dimensions];
    final data = request.deepCopy()..screenId = output.id..width = 192;
    if (!output.stage) {
      data.preset.clearStage();
      data.preset.look.screens.removeWhere((r) => r.screenId != output.id);
      data..clearNext()..clearNextPlayback()..clearNextSection()..clearNextPreset();
    }
    final thumbnail = SizedBox(width: compact ? 40 : 64, height: compact ? 23 : 38, child: ClipRRect(
      borderRadius: BorderRadius.circular(MpRadius.control),
      child: ColoredBox(color: c.bgBase, child: Center(child: AspectRatio(
        aspectRatio: output.height == 0 || output.width == 0 ? 16/9 : output.width/output.height,
        child: DraftPicture(core: setup.core, request: data, delay: const Duration(milliseconds: 260),
          builder: (context, frame, result, failed) => Stack(fit: StackFit.expand, children: [
            if (output.alpha) const Checker(),
            if (frame == null) Center(child: MpIcon(failed ? MpIcons.warn : MpIcons.monitor, color: failed ? c.warn : c.text3))
            else frame,
          ])),
      ))),
    ));
    return MpTooltip(message: info.join(' · '), child: Pressable(
      semanticLabel: info.join(', '),
      selected: selected, onPressed: onSelect, builder: (context, state) => FocusRing(show: state.focused,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: compact ? 5 : 7),
          decoration: BoxDecoration(
            color: state.pressed ? c.bgControlPress : selected ? c.select : state.hovered ? c.bgControl : null,
            border: selected ? Border.all(color: c.selectStroke) : Border.all(color: const Color(0x00000000)),
            borderRadius: BorderRadius.circular(MpRadius.card),
          ),
          child: Row(children: [
            thumbnail,
            const SizedBox(width: MpSpace.s2),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(screenLabel(s, output.name), style: selected ? t.bodyStrong : t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (!compact && description.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(description, style: t.caption.copyWith(color: selected ? c.text2 : c.text3), maxLines: 2,
                  overflow: TextOverflow.ellipsis),
              ],
            ])),
          ]),
        ),
      ),
    ));
  }
}

class _ObjectRow extends StatelessWidget {
  const _ObjectRow({required this.item, required this.selected, required this.select, required this.show,
    required this.change, this.drag, this.reorder = false});
  final int? drag;
  final bool reorder;
  final _DesignObject item;
  final bool selected, change;
  final VoidCallback select;
  final VoidCallback? show;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), c = t.c;
    final s = S.of(context);
    final ink = item.hidden ? c.text3 : selected ? c.text1 : c.text2;
    final label = item.detail == null ? item.text : '${item.text} · ${item.detail}';
    return Row(children: [
      if (reorder)
        SizedBox(width: 24, height: t.height(34), child: drag == null ? null :
          ReorderableDragStartListener(index: drag!, child: MouseRegion(
            cursor: SystemMouseCursors.grab, child: MpTooltip(message: s.outputSelectTip,
              child: Center(child: MpIcon(MpIcons.grip, size: 18, color: c.text3))),
          ))),
      Expanded(child: Pressable(onPressed: select, semanticLabel: label, selected: selected,
        builder: (context, state) => FocusRing(show: state.focused, child: Container(
          constraints: BoxConstraints(minHeight: t.height(34)),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: 4),
          decoration: BoxDecoration(color: state.pressed ? c.bgControlPress : selected ? c.select : state.hovered ? c.bgControl : null,
            borderRadius: BorderRadius.circular(MpRadius.control)),
          child: Row(children: [
            if (!reorder || !item.locked && item.icon != MpIcons.text && item.text.length <= 14) ...[
              if (item.form case final form?) _ShapeIcon(form, selected ? c.text1 : c.text3, size: 16)
              else MpIcon(item.icon, color: selected ? c.text1 : c.text3),
              const SizedBox(width: MpSpace.s1),
            ],
            Expanded(child: MpTooltip(message: label, child: Text(item.detail ?? item.text,
              style: (selected ? t.bodyStrong : t.body).copyWith(color: ink),
              maxLines: 2, overflow: TextOverflow.ellipsis))),
            if (item.locked) ...[
              const SizedBox(width: MpSpace.s0),
              MpTooltip(message: s.outputLocked, child: MpIcon(MpIcons.lock, color: c.text3, size: 14)),
            ],
          ]),
        )))),
      if (show != null) MpButton(
        icon: item.hidden ? MpIcons.eyeOff : MpIcons.eye,
        tooltip: item.hidden ? s.outputShow(item.detail ?? item.text) : s.outputHide(item.detail ?? item.text),
        kind: ButtonKind.ghost, onPressed: change ? show : null,
      ),
    ]);
  }
}

class _OutputRail extends StatelessWidget {
  const _OutputRail({required this.screens, required this.screen, required this.setup, required this.request,
    required this.current, required this.following, required this.choose, required this.objects, required this.selected, required this.select,
    required this.change, required this.show, required this.add, required this.fixedBack, required this.reorder, required this.menu,
    this.band});
  /// The text background, shown under the text it sits behind.
  final ({int after, _DesignObject item, bool selected, VoidCallback select})? band;
  final Widget Function(int, Widget) menu;
  final bool fixedBack;
  final void Function(int from, int to) reorder;
  final List<ScreenInfo> screens;
  final String screen;
  final SetupController setup;
  final RenderOutput request;
  final SlideRef? current, following;
  final ValueChanged<String> choose;
  final List<_DesignObject> objects;
  final int selected;
  final ValueChanged<int> select;
  final bool change;
  final ValueChanged<int>? show;
  final Widget? add;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context), t = MpTheme.of(context), c=t.c;
    final first = fixedBack ? 1 : 0;
    final count = math.max(0, objects.length - first);
    final canArrange = change && count > 1;
    final canMove = canArrange && selected >= first && selected < objects.length && !objects[selected].locked;
    Widget row(int i) {
      final item = objects[i];
      final move = canArrange && i >= first && !item.locked;
      final tile = menu(i, _ObjectRow(item: item, selected: selected == i, change: change,
        select: () => select(i), show: show == null ? null : () => show!(i), reorder: canArrange,
        drag: move ? objects.length - 1 - i : null));
      final b = band;
      if (b == null || b.after != i) return tile;
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        tile,
        Padding(padding: EdgeInsets.only(left: canArrange ? 24 + MpSpace.s1 : MpSpace.s2),
          child: _ObjectRow(item: b.item, selected: b.selected, select: b.select, show: null, change: change)),
      ]);
    }
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s1, MpSpace.s1, MpSpace.s1),
      child: Semantics(header: true, child: Text(text, style: t.label.copyWith(color: c.text3))),
    );
    return DecoratedBox(
      decoration: BoxDecoration(color: c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.card),
          border: Border.all(color: c.strokeSubtle)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s1),
        child: LayoutBuilder(builder: (context, bounds) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          heading(s.outputDestinations),
          ConstrainedBox(constraints: BoxConstraints(maxHeight: bounds.maxHeight * (screens.length == 3 && t.textScale > 1.1 ? .5 : .45)), child: ListView.separated(
            primary: false, shrinkWrap: true, padding: EdgeInsets.zero, itemCount: screens.length,
            separatorBuilder: (_, _) => const SizedBox(height: 3),
            itemBuilder: (context, i) => _OutputTile(
              key: ValueKey(screens[i].id), compact: bounds.maxHeight < t.height(505),
              output: screens[i], setup: setup, request: _requestForScreen(request, screens[i], current, following),
              selected: screens[i].id == screen, onSelect: () => choose(screens[i].id),
            ),
          )),
          if (objects.isNotEmpty || add != null) ...[
            SizedBox(height: bounds.maxHeight < t.height(505) ? MpSpace.s0 : MpSpace.s2),
            Container(height: 1, color: c.stroke),
            SizedBox(height: t.height(36), child: Row(children: [
              Expanded(child: heading(s.outputLayers)),
              if (canMove) ...[
                MpButton(icon: MpIcons.arrowUp, tooltip: s.layerForwardTip, kind: ButtonKind.ghost,
                  onPressed: selected < objects.length - 1 ? () => reorder(selected, selected + 1) : null),
                MpButton(icon: MpIcons.arrowDown, tooltip: s.layerBackTip, kind: ButtonKind.ghost,
                  onPressed: selected > first ? () => reorder(selected, selected - 1) : null),
              ],
            ])),
            Flexible(child: ReorderableList(
              key: ValueKey((screen, fixedBack)), primary: false, padding: EdgeInsets.zero,
              shrinkWrap: true, itemCount: count,
              itemBuilder: (context, at) => KeyedSubtree(key: ValueKey(at), child: row(objects.length - 1 - at)),
              onReorderItem: (from, to) {
                if (canArrange) reorder(objects.length - 1 - from, objects.length - 1 - to);
              },
              proxyDecorator: (child, index, animation) => DecoratedBox(
                decoration: BoxDecoration(color: c.bgControl, borderRadius: BorderRadius.circular(MpRadius.control),
                  border: Border.all(color: c.selectStroke), boxShadow: t.reducedMotion ? null : MpShadow.flyout),
                child: child,
              ),
            )),
            if (fixedBack && objects.isNotEmpty) row(0),
            if (add != null) ...[const SizedBox(height: MpSpace.s1), add!],
          ],
        ])),
      ),
    );
  }
}

/// Only the editing surface shows empty slots. Program, exports and the small
/// screen thumbnails always use the actual frame, with no sample text added.
class _EmptySlot extends StatelessWidget {
  const _EmptySlot(this.icon, this.label, this.height);
  final MpIcons icon;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final unit = height / 1080;
    const ink = Color(0xffb8d6fc);
    return ExcludeSemantics(child: DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0x1a5283ba),
        border: Border.all(color: const Color(0x916591c1), width: 2.0 * unit),
      ),
      child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Container(
        padding: EdgeInsets.symmetric(horizontal: 16*unit, vertical: 6*unit),
        decoration: BoxDecoration(
          color: const Color(0xe017263b), borderRadius: BorderRadius.circular(8*unit)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          MpIcon(icon, color: ink, size: 30*unit),
          SizedBox(width: 12*unit),
          Text(label, style: MpTheme.of(context).label.copyWith(color: ink, fontSize: 32*unit)),
        ]),
      ))),
    ));
  }
}
