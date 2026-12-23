import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/scheduler.dart' show SchedulerBinding, SchedulerPhase;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/strings.dart';
import 'theme.dart';
import 'widgets.dart';

/// What the running service needs from a window in the overlay, which lies outside the workspace and its shortcuts.
abstract final class LiveKeys {
  /// Set by the workspace: does what F1 to F8 do there. False for every other key.
  static bool Function(KeyEvent event)? run;

  /// Set by the workspace: does what F12 does there. False for every other key.
  static bool Function(KeyEvent event)? go;

  /// Set by the workspace: its Live and Edit tabs, for a page that covers them.
  static WidgetBuilder? tabs;

  /// Set by the workspace: the height of the strip at the bottom while a service runs, else 0. A window leaves it free.
  static double Function(BuildContext context)? strip;

  /// Edit is in view.
  static final editing = ValueNotifier(false);

  /// A page lies over the workspace and leaves only the strip at the bottom in view.
  static final covered = ValueNotifier(false);

  /// The windows, pages and questions over the workspace now.
  static final above = ValueNotifier(0);

  /// The nodes around those in view, the upper one last.
  static final _around = <FocusNode>[];

  /// On Web the focus can fall out of a window, and the browser then gives it to the first control of the page.
  /// The upper window takes the keys back, so that Escape still closes it. False: nothing lies over the workspace.
  static bool takeBack() {
    if (_around.isEmpty) return false;
    final upper = _around.lastOrNull;
    (upper is FocusScopeNode ? upper : upper?.descendants.whereType<FocusScopeNode>().firstOrNull)?.requestScopeFocus();
    return true;
  }

  /// The windows and pages that were opened in Edit. What they were opened from has to stay.
  static int fromEdit = 0;

  /// [leaving] runs when F12 goes to Live.
  static Widget over(Widget child, {VoidCallback? leaving}) => Focus(canRequestFocus: false, skipTraversal: true, child: child,
    onKeyEvent: (_, event) {
      if (run?.call(event) == true) return KeyEventResult.handled;
      if (!editing.value || go?.call(event) != true) return KeyEventResult.ignored;
      leaving?.call();
      return KeyEventResult.handled;
    });

  /// Everything of a window except the strip of the running service, which stays in view and in reach. What sizes
  /// itself by the screen fits in the rest.
  static Widget clear(Widget child) => Builder(builder: (context) {
    final height = strip?.call(context) ?? 0, screen = MediaQuery.of(context);
    return Padding(padding: EdgeInsets.only(bottom: height), child: MediaQuery(
      data: screen.copyWith(size: Size(screen.size.width, max(0, screen.size.height - height))), child: child));
  });
}

/// A window or page over the workspace, from its opening to its closing. One that was opened in Edit waits while Live
/// is in view, with everything in it, and is there again when the operator is back.
class WorkspaceWindow {
  WorkspaceWindow({this.covers = false}) {
    _count(1);
    if (covers) LiveKeys.covered.value = true;
    LiveKeys._around.add(_here);
    if (_edit) {
      LiveKeys.fromEdit++;
      LiveKeys.editing.addListener(_moved);
      FocusManager.instance.addListener(_focused);
    }
  }
  final bool covers;
  final _edit = LiveKeys.editing.value, _away = ValueNotifier(false);
  final _here = FocusNode(canRequestFocus: false, skipTraversal: true);
  /// What last had the focus in this window, not in a question above it.
  FocusNode? _keys;

  void _focused() {
    final now = FocusManager.instance.primaryFocus;
    if (now?.ancestors.contains(_here) == true) _keys = now;
  }

  void _moved() {
    final away = !LiveKeys.editing.value;
    if (covers) LiveKeys.covered.value = !away;
    _away.value = away;
    LiveKeys._around.remove(_here);
    if (!away) LiveKeys._around.add(_here);
    if (!away) WidgetsBinding.instance.addPostFrameCallback((_) { if (!_away.value) giveKeys(_keys); });
  }

  Widget wrap(Widget child, {ValueListenable<bool>? hidden}) => ListenableBuilder(listenable: Listenable.merge([_away, hidden]), child: child,
    builder: (_, child) => Offstage(offstage: _away.value || hidden?.value == true, child: TickerMode(enabled: !_away.value,
      child: Focus(focusNode: _here, canRequestFocus: false, skipTraversal: true, child: ExcludeFocus(excluding: _away.value, child: child!)))));

  void close() {
    if (_edit) {
      LiveKeys.fromEdit = max(0, LiveKeys.fromEdit - 1);
      LiveKeys.editing.removeListener(_moved);
      FocusManager.instance.removeListener(_focused);
    }
    LiveKeys._around.remove(_here);
    WidgetsBinding.instance.addPostFrameCallback((_) => _here.dispose());
    if (covers) LiveKeys.covered.value = false;
    _count(-1);
  }

  /// A window that a widget draws opens and closes during a frame, when the strip cannot rebuild any more.
  static void _count(int by) {
    void change() => LiveKeys.above.value = max(0, LiveKeys.above.value + by);
    SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks
        ? WidgetsBinding.instance.addPostFrameCallback((_) => change()) : change();
  }

  static void giveKeys(FocusNode? to) {
    if (to?.context?.mounted == true && to!.canRequestFocus) to.requestFocus();
  }
}

/// A dialog, only for what cannot be undone (docs/ui/copy.md, Dialogs): the title asks, the body says
/// what the audience will see, the buttons are verbs with the safe one first and focused. Esc and a
/// click outside answer the safe way. Completes with true when the operator chose [act].
Future<bool> confirm(
  OverlayState overlay, {
  required String title,
  required String body,
  required String keep,
  required String act,
  bool destructive = false,
  Listenable? cancelOnChange,
  String? other,
  String? otherTip,
  VoidCallback? onOther,
}) {
  final answer = Completer<bool>();
  final scope = FocusScopeNode(debugLabel: 'confirm');
  late final OverlayEntry entry;
  late final VoidCallback cancel;
  LiveKeys.above.value++;
  LiveKeys._around.add(scope);
  void done(bool v) {
    if (answer.isCompleted) return;
    cancelOnChange?.removeListener(cancel);
    entry.remove();
    LiveKeys.above.value--;
    LiveKeys._around.remove(scope);
    WidgetsBinding.instance.addPostFrameCallback((_) => scope.dispose());
    answer.complete(v);
  }

  entry = OverlayEntry(
    // What lies behind is out of reach, also for the focus that a browser gives back to the last click.
    // F1 to F8 still run the service, F12 answers the safe way and goes to Live.
    builder: (_) => LiveKeys.over(leaving: () => done(false), BlockSemantics(child: _Confirm(title: title, body: body, keep: keep, act: act, destructive: destructive, onDone: done, scope: scope,
      other: other, otherTip: otherTip, onOther: () { onOther?.call(); done(false); }))),
  );
  cancel = () => done(false);
  cancelOnChange?.addListener(cancel);
  overlay.insert(entry);
  // Autofocus gives way to a page that already has the keys: Escape must reach this question and not the page.
  WidgetsBinding.instance.addPostFrameCallback((_) { if (!answer.isCompleted) scope.requestFocus(); });
  return answer.future;
}

class _Confirm extends StatelessWidget {
  const _Confirm({
    required this.title,
    required this.body,
    required this.keep,
    required this.act,
    required this.destructive,
    required this.onDone,
    required this.scope,
    this.other,
    this.otherTip,
    this.onOther,
  });
  /// A third way out, such as saving first. The answer is then false.
  final String? other, otherTip;
  final VoidCallback? onOther;
  final String title, body, keep, act;
  final bool destructive;
  final void Function(bool) onDone;
  final FocusScopeNode scope;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    // The caller words both buttons; the message says what the action does.
    final s = Localizations.of<S>(context, S);
    Widget appear(Widget Function(double v) child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: t.dur(MpMotion.durDialog),
      curve: MpMotion.easeOut,
      builder: (context, v, _) => child(v),
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => onDone(false)},
      child: FocusScope(
        node: scope,
        autofocus: true,
        child: LiveKeys.clear(Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => onDone(false),
                child: appear((v) => ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.45 * v))),
              ),
            ),
            Center(
              child: appear(
                (v) => Opacity(
                  opacity: v,
                  child: Transform.scale(
                    scale: 0.97 + 0.03 * v,
                    child: Semantics(
                      scopesRoute: true,
                      namesRoute: true,
                      explicitChildNodes: true,
                      label: title,
                      child: Container(
                        width: ((other == null ? 440 : 520) * t.textScale).clamp(440.0, 680.0),
                        margin: const EdgeInsets.all(MpSpace.s3),
                        padding: const EdgeInsets.all(MpSpace.s4),
                        decoration: BoxDecoration(
                          color: t.c.bgRaised,
                          border: Border.all(color: t.c.stroke),
                          borderRadius: BorderRadius.circular(MpRadius.overlay),
                          boxShadow: MpShadow.dialog,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Flexible(child: SingleChildScrollView(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(header: true, child: Text(title, style: t.subtitle)),
                                const SizedBox(height: MpSpace.s1),
                                Text(body, style: t.body),
                              ],
                            ))),
                            const SizedBox(height: MpSpace.s4),
                            Wrap(
                              alignment: WrapAlignment.end,
                              spacing: MpSpace.s1,
                              runSpacing: MpSpace.s1,
                              children: [
                                MpButton(label: keep, wrapLabel: true, strong: true, autofocus: true, tooltip: s == null ? null : '$keep. ${s.confirmKeepTip}', onPressed: () => onDone(false)),
                                if (other != null) MpButton(label: other!, wrapLabel: true, tooltip: otherTip, onPressed: onOther),
                                MpButton(label: act, destructive: destructive, wrapLabel: true, tooltip: '$act. $body', onPressed: () => onDone(true)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        )),
      ),
    );
  }
}

/// A bounded review step. Keep the active operator shortcuts outside this
/// focus scope and return to the exact control that opened the sheet.
void openReview(BuildContext context, String title, Widget Function(VoidCallback close) content,
    {double? width = 880, VoidCallback? onClose, bool Function()? canClose, ValueListenable<bool>? hidden}) {
  final overlay = Overlay.of(context);
  final origin = FocusManager.instance.primaryFocus;
  final scope = FocusScopeNode(traversalEdgeBehavior: TraversalEdgeBehavior.closedLoop);
  final window = WorkspaceWindow();
  late final OverlayEntry entry;
  var closed = false;
  void close() {
    if (closed || canClose?.call() == false) return;
    closed = true;
    onClose?.call();
    entry.remove();
    entry.dispose();
    window.close();
    WidgetsBinding.instance.addPostFrameCallback((_) => scope.dispose());
    WorkspaceWindow.giveKeys(origin);
  }
  entry = OverlayEntry(builder: (context) {
    final t = MpTheme.of(context);
    final review = LiveKeys.over(CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
      child: FocusScope(
        autofocus: true,
        node: scope,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: t.reducedMotion ? 1.0 : 0.0, end: 1.0),
          duration: t.dur(MpMotion.durDialog),
          curve: MpMotion.easeOut,
          builder: (context, v, child) => LiveKeys.clear(Stack(children: [
            Positioned.fill(child: GestureDetector(onTap: close,
              child: ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.56 * v)))),
            Center(child: Opacity(
              opacity: v,
              child: Transform.scale(
                scale: 0.975 + 0.025 * v,
                child: child,
              ),
            )),
          ])),
          child: Semantics(scopesRoute: true, namesRoute: true, label: title,
            explicitChildNodes: true,
            child: Container(
              width: width,
              margin: const EdgeInsets.all(MpSpace.s3),
              padding: const EdgeInsets.all(MpSpace.s4),
              decoration: BoxDecoration(color: t.c.bgRaised,
                border: Border.all(color: t.c.stroke),
                borderRadius: BorderRadius.circular(MpRadius.overlay),
                boxShadow: MpShadow.dialog),
              child: content(close),
            ),
          ),
        ),
      ),
    ));
    // Another page can take its place for a while. It keeps its state.
    // What lies behind it is out of the reading order. A hint that opened took the keys back there.
    return window.wrap(BlockSemantics(child: review), hidden: hidden);
  });
  overlay.insert(entry);
}
