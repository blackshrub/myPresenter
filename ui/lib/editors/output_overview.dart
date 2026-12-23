part of 'look_editor.dart';

// The inspector, thumbnails and overview must show the same page on a given screen.
RenderOutput _requestForScreen(RenderOutput request, ScreenInfo screen, SlideRef? current, SlideRef? following) {
  if (current == null || current.reading == null) return request;
  final output = request.deepCopy()..slide = current.forScreen(screen).slide;
  if (following != null) output.next = following.forScreen(screen).slide;
  return output;
}

/// All outputs follow the same slide, including the next cue on Stage. Only
/// frames returned by the booth are shown here, without editing overlays.
class OutputOverview extends StatelessWidget {
  const OutputOverview({
    super.key,
    required this.setup,
    required this.screens,
    required this.request,
    this.current, this.following,
    required this.choose,
  });

  final SetupController setup;
  final List<ScreenInfo> screens;
  final RenderOutput request;
  final SlideRef? current, following;
  final ValueChanged<String> choose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    Widget tile(ScreenInfo screen) => _ScreenFrame(
      key: ValueKey(screen.id),
      setup: setup,
      screen: screen,
      request: _requestForScreen(request, screen, current, following),
      choose: () => choose(screen.id),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final w = bounds.maxWidth, h = bounds.maxHeight;
        // A draft can use just half the workspace. Keep the audience, broadcast
        // and stage pictures in view together there, too.
        final compact = w < 700;
        final gap = compact ? MpSpace.s1 : MpSpace.s3;
        final rowMin = t.height(compact ? 104 : 176);
        // In a booth with three outputs keep the selected one large. Short
        // windows give all three monitors the same height in one row.
        if (screens.length == 3 && w >= t.height(406) && h >= t.height(compact ? 220 : 276) && w / h < 3.25) {
          final main = screens.firstWhere((x) => x.id == request.screenId, orElse: () => screens.first);
          final others = screens.where((x) => x != main).toList();
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: compact ? 3 : 4, child: tile(main)),
              SizedBox(width: gap),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: tile(others.first)),
                    SizedBox(height: gap),
                    Expanded(child: tile(others.last)),
                  ],
                ),
              ),
            ],
          );
        }
        // Maximize the actual picture area. Five monitors in a single row
        // leave most of a desktop unused, while a 3 + 2 grid fits both rows.
        final limit = screens.length == 3 && !compact ? 3 :
            (w / t.height(compact ? 180 : 292)).floor().clamp(1, screens.length);
        var columns = limit;
        var best = 0.0;
        for (var count = 1; count <= limit; count++) {
          final rows = (screens.length / count).ceil();
          final height = (h - gap * (rows - 1)) / rows;
          if (rows > 1 && height < rowMin) continue;
          final width = (w - gap * (count - 1)) / count - MpSpace.s2 * 2;
          final pictureWidth = math.min(width, (height - t.height(52)) * 16 / 9);
          if (pictureWidth > best) {
            best = pictureWidth;
            columns = count;
          }
        }
        final rows = (screens.length / columns).ceil();
        final extent = rows == 1 ? math.max(t.height(95), h) : math.max(rowMin, (h - gap * (rows - 1)) / rows);
        return GridView.builder(
          primary: false,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: extent,
            crossAxisSpacing: gap,
            mainAxisSpacing: gap,
          ),
          itemCount: screens.length,
          itemBuilder: (_, i) => tile(screens[i]),
        );
      },
    );
  }
}

class _ScreenFrame extends StatelessWidget {
  const _ScreenFrame({
    super.key,
    required this.setup,
    required this.screen,
    required this.request,
    required this.choose,
  });
  final SetupController setup;
  final ScreenInfo screen;
  final RenderOutput request;
  final VoidCallback choose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), c = t.c;
    final s = S.of(context);
    final selected = request.screenId == screen.id;
    final role = _purpose(s, screen);
    final size = screen.width > 0 && screen.height > 0;
    final name = screenLabel(s, screen.name);
    final detail = [
      if (role.toLowerCase() != name.toLowerCase()) role,
      if (size) '${screen.width} × ${screen.height}',
    ].join(' · ');
    final row = request.preset.look.screens.where((r) => r.screenId == screen.id).firstOrNull;
    final hidden = !screen.stage && row?.foreground == false;
    final timerPreview = previewsCountdown(request, screen, row);
    return LayoutBuilder(
      builder: (context, bounds) {
        final data = request.deepCopy()
          ..screenId = screen.id
          ..width = (bounds.maxWidth * 1.5).round().clamp(320, 1280);
        return DraftPicture(
          core: setup.core,
          request: data,
          builder: (context, frame, info, failed) {
            final warning = failed
                ? s.clipUnavailable
                : info?.mediaMissing == true
                ? s.layoutMissing
                : info?.textTooLarge == true
                ? s.layoutTextLarge
                : info != null && info.missingFonts.isNotEmpty
                ? s.layoutFontMissing(info.missingFonts.first)
                : info != null && info.outsideSafePx > 0 ? s.edSafeWarn(info.outsideSafePx) : null;
            final status = warning ?? (hidden ? s.outputHiddenSlide : detail);
            final label = [name, status, if (timerPreview) s.segStartHint].join(' · ');
            final fontIssue =
                !failed && info != null && !info.mediaMissing && !info.textTooLarge && info.missingFonts.isNotEmpty;
            final narrow = bounds.maxWidth < 385 * t.textScale;
            final timerIcon = timerPreview && !hidden && warning == null && bounds.maxWidth < 300 * t.textScale;
            final extra = fontIssue
                ? s.outputFontSubstitution(info.missingFonts.first)
                : warning != null || hidden
                ? status
                : timerPreview
                ? s.segStartView
                : narrow
                ? ''
                : detail;
            return Pressable(
              semanticLabel: label,
              selected: selected,
              onPressed: choose,
              builder: (context, state) => FocusRing(
                show: state.focused,
                child: Container(
                  padding: EdgeInsets.all(bounds.maxHeight < t.height(167) ? MpSpace.s1 : MpSpace.s2),
                  decoration: BoxDecoration(
                    color: state.hovered ? c.bgControl : c.bgRaised,
                    borderRadius: BorderRadius.circular(MpRadius.card),
                    border: Border.all(
                      color: selected
                          ? c.selectStroke
                          : state.hovered
                          ? c.strokeStrong
                          : c.strokeSubtle,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      MpTooltip(
                        message: label,
                        child: Row(
                          children: [
                            MpIcon(screen.stage ? MpIcons.stage : MpIcons.monitor, color: c.text2),
                            const SizedBox(width: MpSpace.s1),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: name, style: t.bodyStrong),
                                    if (extra.isNotEmpty && !timerIcon)
                                      TextSpan(
                                        text: '   $extra',
                                        style: t.caption.copyWith(color: warning != null ? c.warn : c.text2),
                                      ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (timerIcon) ...[
                              const SizedBox(width: MpSpace.s1),
                              MpIcon(MpIcons.timer, color: c.text2),
                            ] else if (warning != null || hidden) ...[
                              const SizedBox(width: MpSpace.s1),
                              MpIcon(
                                warning != null ? MpIcons.warn : MpIcons.eyeOff,
                                color: warning != null ? c.warn : c.text2,
                              ),
                            ],
                            const SizedBox(width: MpSpace.s1),
                            MpIcon(MpIcons.right, color: c.text3),
                          ],
                        ),
                      ),
                      const SizedBox(height: MpSpace.s1),
                      Expanded(
                        child: ColoredBox(
                          color: c.bgBase,
                          child: Center(
                            child: frame == null || info == null
                                ? failed
                                    ? Text(s.clipUnavailable, style: t.caption, textAlign: TextAlign.center)
                                    : DraftWaiting(child: Text(s.outputLoading, style: t.caption, textAlign: TextAlign.center))
                                : AspectRatio(
                                    aspectRatio: size ? screen.width / screen.height : 16 / 9,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [if (screen.alpha) const Checker(), frame],
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
