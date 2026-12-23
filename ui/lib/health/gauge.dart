import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../plan/plan.dart';
import '../settings/backup.dart' show cloudBackupFailed;
import '../show/output_status.dart' show ReceiverStatus;
import '../show/playlist_pane.dart' show Watch;
import 'health.dart';
import 'panel.dart';

// The core scores the studio checks independently of the background backup.
HealthLevel? _displayLevel(HealthReport? report) =>
    report != null && report.level == HealthLevel.HEALTH_LEVEL_OK && report.hasBackup() && cloudBackupFailed(report.backup)
        ? HealthLevel.HEALTH_LEVEL_WARNING : report?.level;

/// Readiness in the title bar: "Ready", or how many things to check. Red when something fails, amber
/// for a warning. The icon and the words say it too. The panel it opens holds both scores.
class HealthGauge extends StatefulWidget {
  const HealthGauge({super.key, required this.health, this.plan, this.rundown, this.onOpen, this.onVisibilityChanged, this.onSettings, this.anchor});

  // Give both lists their own vertical space on short desktop windows.
  static bool useColumns(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width >= 1024 && size.height < 660 && MpTheme.of(context).textScale <= 1;
  }

  final HealthController health;
  final LayerLink? anchor;
  final PlanController? plan;
  final Widget Function(VoidCallback close, int? item)? rundown;
  final VoidCallback? onOpen;
  final ValueChanged<bool>? onVisibilityChanged;
  final ValueChanged<String>? onSettings;

  @override
  HealthGaugeState createState() => HealthGaugeState();
}

class HealthGaugeState extends State<HealthGauge> {
  final _panel = OverlayPortalController();
  final _link = LayerLink();
  final _button = FocusNode(debugLabel: 'health');
  final _scope = FocusScopeNode(debugLabel: 'Readiness', traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  FocusNode? _returnFocus;
  int? _item;
  String? _screenId;

  void open({int? item, String? screenId}) {
    _returnFocus = item == null && screenId == null ? _button : FocusManager.instance.primaryFocus;
    widget.onOpen?.call();
    widget.onVisibilityChanged?.call(true);
    setState(() {
      _item = item;
      _screenId = screenId;
      _panel.show();
    });
    // Pointer activation can leave focus on the storyboard. Move it inside
    // the open panel so Escape and Tab stay local, including after a recheck.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _panel.isShowing && !_scope.hasFocus) _scope.requestFocus();
    });
  }

  @override
  void dispose() {
    _scope.dispose();
    _button.dispose();
    super.dispose();
  }

  void _close() {
    _panel.hide();
    widget.onVisibilityChanged?.call(false);
    final previous = _returnFocus;
    (previous != null && previous.context != null && previous.canRequestFocus ? previous : _button).requestFocus();
    _returnFocus = null;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final plan = widget.plan;
    return Watch(
      [widget.health.report, widget.health.problem, widget.health.show.core.link, widget.health.show.outputs,
        if (plan != null) ...[plan.check, plan.show.lib, plan.show.displayVersion,
        plan.playlistId, plan.show.playlistId, ?plan.materials]],
      (context) {
        final health = widget.health;
        final r = health.waitingForOutputs ? null : health.report.value;
        final connected = health.connected;
        final checked = connected && r != null && r.checkedMs > 0 && r.level != HealthLevel.HEALTH_LEVEL_UNSPECIFIED;
        final failed = health.problem.value != null;
        final run = plan?.currentCheck;
        final hasPlan = plan?.playlist != null;
        // The label counts the rows that the panel lists: the rundown's content, then the system and its screens.
        final system = checked ? health.openFindings(s) : const <HealthFinding>[];
        final missing = health.unseenScreens(s);
        final open = (connected && hasPlan ? plan!.openThings : 0) + system.length +
            (checked && r.hasBackup() && cloudBackupFailed(r.backup) ? 1 : 0) + (missing.isEmpty ? 0 : 1);
        final contentKnown = !hasPlan || run?.findings != null && !run!.kept;
        final ready = open == 0 && checked && !failed && contentKnown && r.level == HealthLevel.HEALTH_LEVEL_OK;
        final broken = checked && r.level == HealthLevel.HEALTH_LEVEL_CRITICAL || system.any((f) => f.critical) ||
            connected && hasPlan && plan!.cardIssues.values.any((f) => f.fails);
        final (icon, color) = broken ? (MpIcons.err, t.c.err)
            : open > 0 || failed || run?.error != null || checked && r.level != HealthLevel.HEALTH_LEVEL_OK ? (MpIcons.warn, t.c.warn)
            : ready ? (MpIcons.check, t.c.next) : (MpIcons.clock, t.c.text3);
        // An unfinished check never reads as ready. Until then the button keeps the name of the panel.
        final label = open > 0 ? s.readyThings(open) : ready ? s.readyAll : s.planCheck;
        final details = [
          if (label != s.planCheck) label,
          if (connected && hasPlan)
            if (run == null) s.readyUnchecked
            else if (run.error != null) s.planCheckFailed
            else if (!contentKnown) run.filesOnly ? s.planCheckingFiles : s.planChecking
            else if (run.filesOnly) s.readySlidesPending,
          if (missing.isNotEmpty) s.planNdiMissing(missing.join(', ')),
          if (!connected) s.healthOffline else if (!checked && !failed) s.healthChecking,
        ];
        final combined = widget.rundown != null;
        final onSettings = widget.onSettings == null ? null : (String section) { _close(); widget.onSettings!(section); };
        final portal = OverlayPortal(
            controller: _panel,
            overlayChildBuilder: (context) => Positioned.fill(
              child: Stack(
                children: [
                  // light dismiss, as a Windows flyout: a click outside closes it
                  Positioned.fill(
                    child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _close,
                      child: const ColoredBox(color: Color(0x3D000000))),
                  ),
                  _position(context, combined,
                    CallbackShortcuts(
                      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
                      child: FocusScope(
                        node: _scope,
                        autofocus: true,
                        child: MpArrive(origin: Alignment.topRight,
                          child: combined
                              ? _ReadinessCenter(health: widget.health, rundown: widget.rundown!(_close, _item),
                                  rundownName: plan?.playlist?.name, screenId: _screenId, onClose: _close, onSettings: onSettings)
                              : HealthPanel(health: widget.health, screenId: _screenId, onClose: _close, onSettings: onSettings),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            child: LayoutBuilder(builder: (context, box) {
              final marksOnly = box.maxWidth < 2 * MpSpace.s1 + 16 + 2 * MpSpace.s1 + 14 + 4 + TextPainter.computeWidth(
                text: TextSpan(text: label, style: t.caption), textDirection: Directionality.of(context),
                textScaler: MediaQuery.textScalerOf(context), maxLines: 1);
              return MpTooltip(
                message: [s.planCheck, ...details].join(' · '),
                excludeFromSemantics: true,
                child: Pressable(
                  focusNode: _button,
                  semanticLabel: [s.planCheck, ...details].map((d) => d.endsWith('.') ? d : '$d.').join(' '),
                  onPressed: () => _panel.isShowing ? _close() : this.open(),
                  builder: (context, st) => FocusRing(
                    show: st.focused,
                    child: AnimatedContainer(
                      duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
                      curve: MpMotion.easeOut,
                      height: t.height(MpHeight.control),
                      padding: EdgeInsets.symmetric(horizontal: marksOnly ? MpSpace.s0 : MpSpace.s1),
                      decoration: BoxDecoration(
                        color: st.pressed || _panel.isShowing
                            ? t.c.bgControlPress : st.hovered ? t.c.bgControlHover : t.c.bgRaised,
                        border: t.highContrast ? Border.all(color: t.c.stroke) : null,
                        borderRadius: BorderRadius.circular(MpRadius.button),
                      ),
                      child: ExcludeSemantics(child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          MpIcon(icon, color: color),
                          if (!marksOnly) ...[
                            const SizedBox(width: MpSpace.s1),
                            Text(label, style: t.caption.copyWith(color: t.c.text1)),
                            const SizedBox(width: MpSpace.s1),
                            MpIcon(MpIcons.chevron, size: 14, color: t.c.text3),
                          ],
                        ],
                      )),
                    ),
                  ),
                ),
              );
            }),
        );
        return widget.anchor == null ? CompositedTransformTarget(link: _link, child: portal) : portal;
      },
    );
  }

  Widget _position(BuildContext context, bool combined, Widget child) {
    // Keep both outer edges available to dismiss even when an update
    // notice changes the position of the gauge in the title bar.
    if (combined && HealthGauge.useColumns(context)) {
      return Positioned(right: _ReadinessCenter.rightInset, top: MpTheme.of(context).height(MpHeight.titlebar), child: child);
    }
    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: widget.anchor ?? _link,
        targetAnchor: Alignment.bottomRight,
        followerAnchor: Alignment.topRight,
        offset: const Offset(0, MpSpace.s1),
        child: child,
      ),
    );
  }
}

class _ReadinessCenter extends StatelessWidget {
  static const rightInset = 80.0, leftInset = 96.0;
  const _ReadinessCenter({required this.health, required this.rundown, required this.rundownName, required this.screenId, required this.onClose, this.onSettings});
  final ValueChanged<String>? onSettings;
  final HealthController health;
  final Widget rundown;
  final String? rundownName;
  final String? screenId;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final size = MediaQuery.sizeOf(context);
    final columns = HealthGauge.useColumns(context);
    final title = Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s3, 0, MpSpace.s3, MpSpace.s1),
      child: Text(
        [s.planCheckContentTitle, ?rundownName].join(' · '),
        style: t.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final system = HealthPanel(health: health, screenId: screenId, width: double.infinity, onSettings: onSettings, showOutputs: columns);
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: s.planCheck,
      child: Container(
        width: columns
            ? math.min(880, size.width - leftInset - rightInset)
            : math.min(520 * t.textScale.clamp(1.0, 1.35), size.width - 240),
        // The current and next cues stay readable below the open panel.
        constraints: BoxConstraints(maxHeight: size.height - t.height(MpHeight.titlebar) - t.height(MpHeight.strip) - MpSpace.s1),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.c.bgRaised,
          border: Border.all(color: t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.overlay),
          boxShadow: MpShadow.flyout,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s1, MpSpace.s1, MpSpace.s1),
              child: Row(children: [
                Expanded(child: Text(s.planCheck, style: t.subtitle)),
                MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, tooltip: s.closeTip, onPressed: onClose),
              ]),
            ),
            if (columns)
              Flexible(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 46, child: FocusTraversalGroup(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [title, Flexible(child: rundown)],
                ))),
                Expanded(flex: 54, child: DecoratedBox(
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: t.c.stroke))),
                  child: FocusTraversalGroup(child: system),
                )),
              ]))
            else ...[
              // First: without a connected screen the congregation can see nothing.
              ReceiverStatus(show: health.show, screenId: screenId, steady: true),
              title,
              rundown,
              ColoredBox(color: t.c.stroke, child: const SizedBox(height: 1)),
              Flexible(child: system),
            ],
          ],
        ),
      ),
    );
  }
}

/// The ring: a track, an arc to the score in the level's colour, and the level's icon inside.
class HealthRing extends StatelessWidget {
  const HealthRing({super.key, required this.report, this.size = 22});
  final HealthReport? report;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final r = report;
    final (MpIcons? icon, Color color) = switch (_displayLevel(r)) {
      HealthLevel.HEALTH_LEVEL_OK => (MpIcons.check, t.c.ok),
      HealthLevel.HEALTH_LEVEL_WARNING => (MpIcons.warn, t.c.warn),
      HealthLevel.HEALTH_LEVEL_CRITICAL => (MpIcons.err, t.c.err),
      _ => (null, t.c.text3),
    };
    final fraction = r == null || r.level == HealthLevel.HEALTH_LEVEL_UNSPECIFIED ? 0.0 : r.score / 100;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(fraction, color, t.c.meterTrack, size / 9),
        child: icon == null
            ? null
            : Center(
                child: MpIcon(icon, color: color, size: size * 0.55),
              ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.fraction, this.color, this.track, this.width);
  final double fraction, width;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * fraction.clamp(0.0, 1.0),
        false,
        paint
          ..color = color
          ..strokeCap = fraction >= 1 ? StrokeCap.butt : StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.fraction != fraction || old.color != color || old.track != track;
}
