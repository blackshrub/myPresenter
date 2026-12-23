import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/layout.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/window_frame.dart' show macDesktop;
import '../show/chrome.dart' show noteText;
import '../show/output_status.dart' show liveOutputName;
import '../show/practice.dart' show PracticeOffer;
import '../show/playlist_pane.dart' show Watch;
import 'guide.dart';
import 'help_controller.dart';
import 'markdown.dart';

/// The Help panel (docs/guide, owner's request 2026-12-11): Emergency, Ask, Guide and Keys. It lies over
/// the playlist and the slides; the air column (monitors, clears, timers) stays in view. While it is
/// open its field or buttons hold the keys, F1 to F6 still clear (the show's shortcuts sit above it),
/// and Esc closes it. It never changes the show by itself: only the Run button runs a proposal.
class HelpPanel extends StatefulWidget {
  const HelpPanel({super.key, required this.help, required this.onClose, this.onPractice});
  final HelpController help;
  final VoidCallback onClose;
  final VoidCallback? onPractice;

  @override
  State<HelpPanel> createState() => _HelpPanelState();
}

class _HelpPanelState extends State<HelpPanel> {
  final _scope = FocusScopeNode(debugLabel: 'help');
  final _askText = TextEditingController();
  final _askFocus = FocusNode(debugLabel: 'help question');
  final _cancelRemoval = FocusNode(debugLabel: 'cancel removal');
  final _guideText = TextEditingController();
  final _guideFocus = FocusNode(debugLabel: 'help guide search');
  final _currentTopic = GlobalKey();
  final _describeText = TextEditingController();
  final _describeFocus = FocusNode(debugLabel: 'help problem');
  final _scroll = ScrollController();
  final _tabs = PageStorageBucket();
  late int _turnCount;
  String? _page;
  HelpSymptom? _webSymptom;
  String _query = '';
  final _match = GlobalKey();
  (String?, String)? _lastSearch;

  HelpController get h => widget.help;

  @override
  void initState() {
    super.initState();
    _turnCount = h.turns.length;
    h.addListener(_changed);
    h.tab.addListener(_tabChanged);
    h.confirmation.addListener(_changed);
    _query = _guideText.text = h.guideSearch.value;
    h.guideSearch.addListener(_topicChanged);
    _guideText.addListener(() {
      if (_query == _guideText.text) return;
      _query = _guideText.text;
      setState(() => _page = null);
    });
    _focusTab();
  }

  void _topicChanged() => _guideText.text = h.guideSearch.value;

  @override
  void dispose() {
    h.removeListener(_changed);
    h.tab.removeListener(_tabChanged);
    h.confirmation.removeListener(_changed);
    h.guideSearch.removeListener(_topicChanged);
    for (final n in [_askFocus, _guideFocus, _describeFocus, _cancelRemoval]) {
      n.dispose();
    }
    _scope.dispose();
    _askText.dispose();
    _guideText.dispose();
    _describeText.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    // An answer can arrive in many pieces. Follow it only at the end, or
    // after the operator asks another question.
    final follow = h.turns.length > _turnCount || !_scroll.hasClients || _scroll.position.extentAfter <= 1;
    _turnCount = h.turns.length;
    setState(() {});
    if (!follow || h.tab.value != HelpTab.ask) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_scroll.hasClients && h.tab.value == HelpTab.ask) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  /// Each tab puts the keys where its work starts: the question field, the guide search, the first
  /// symptom (or the Run button once a fix is on offer, which takes focus itself).
  void _tabChanged() {
    if (!mounted) return;
    setState(() {});
    _focusTab();
  }

  void _focusTab() {
    final field = switch (h.tab.value) {
      HelpTab.ask => _askFocus,
      HelpTab.guide => _guideFocus,
      _ => null,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (field ?? _scope).requestFocus();
    });
  }

  String get _status => h.show.note.value == null ? '' : noteText(S.of(context), h.show.note.value!);

  void _ask(String q) {
    if (q.trim().isEmpty) return;
    _askText.clear();
    h.ask(q.trim(), statusLine: _status);
    _askFocus.requestFocus(); // Enter must not take the keys away while the panel stays open
  }

  /// Escape cancels an active confirmation before it closes Help.
  Proposal? get _pending => switch (h.tab.value) {
    HelpTab.emergency => h.emergency?.fix,
    HelpTab.ask => h.turns.map((turn) => turn.proposal).firstWhere((p) => p?.phase == Phase.confirming, orElse: () => null),
    _ => null,
  };
  bool get _escCancels => _pending?.open == true;

  String _hint(S s) {
    if (_escCancels) return s.helpEscCancel;
    if (kIsWeb && h.tab.value == HelpTab.emergency) return s.helpWebBooth;
    if (!h.show.liveControlsAvailable) return 'Esc · ${s.close}';
    return s.helpClose;
  }

  void _escape() {
    final pending = _pending;
    if (pending != null && pending.open) {
      h.cancel(pending);
      if (h.tab.value == HelpTab.ask) _askFocus.requestFocus();
      return;
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    h.language = Localizations.localeOf(context).languageCode;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _escape},
      child: FocusScope(
        node: _scope,
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: s.helpTitle,
          child: RepaintBoundary(
            child: Container(
              decoration: BoxDecoration(
                color: t.c.bgPanel,
                border: Border(right: BorderSide(color: t.c.stroke)),
                boxShadow: MpShadow.flyout,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(t, s),
                  Container(height: 1, color: t.c.stroke),
                  if (widget.onPractice != null) ...[
                    Padding(padding: const EdgeInsets.all(MpSpace.s3), child: PracticeOffer(onPressed: widget.onPractice!)),
                    Container(height: 1, color: t.c.strokeSubtle),
                  ],
                  Expanded(
                    child: PageStorage(
                      bucket: _tabs,
                      child: MpPaneChange(depth: h.tab.value.index, child: switch (h.tab.value) {
                        HelpTab.emergency => _emergency(t, s),
                        HelpTab.ask => _askTab(t, s),
                        HelpTab.guide => _guide(t, s),
                        HelpTab.keys => _keys(t, s),
                      }),
                    ),
                  ),
                  Container(height: 1, color: t.c.strokeSubtle),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s1),
                    child: Row(children: [
                      Expanded(child: Text(_hint(s), style: t.caption.copyWith(color: t.c.text3))),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(MpTheme t, S s) => Padding(
    padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s2, MpSpace.s2, MpSpace.s2),
    child: Row(
      children: [
        MpIcon(MpIcons.help, color: t.c.text1),
        const SizedBox(width: MpSpace.s1),
        if (!LayoutClass.current(context).compact) ...[
          Text(s.helpTitle, style: t.subtitle),
          const SizedBox(width: MpSpace.s4),
        ],
        Expanded(child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 520 * t.textScale),
            child: Segmented<HelpTab>(
              values: [
                (HelpTab.emergency, s.helpEmergency),
                if (!kIsWeb) (HelpTab.ask, s.helpAsk),
                (HelpTab.guide, s.helpGuide),
                (HelpTab.keys, s.keysTitle),
              ],
              selected: h.tab.value,
              onSelect: (v) => h.tab.value = v,
            ),
          ),
        )),
        const SizedBox(width: MpSpace.s1),
        MpButton(icon: MpIcons.x, kind: ButtonKind.ghost, tooltip: _escCancels ? s.close : '${s.close} (Esc)', onPressed: widget.onClose),
      ],
    ),
  );

  /// Prose columns stay about 60 characters wide, centred in a wide panel.
  Widget _column(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
  );

  // ------------------------------------------------------------------ Ask

  Widget _askTab(MpTheme t, S s) {
    final turns = h.turns;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: turns.isEmpty
            ? Center(child: SingleChildScrollView(
                padding: const EdgeInsets.all(MpSpace.s2),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(s.helpAskIntro, style: t.body.copyWith(color: t.c.text2)),
                    const SizedBox(height: MpSpace.s1),
                    for (final (icon, q) in [
                      (MpIcons.book, s.helpSuggest1), (MpIcons.undo, s.helpSuggest2),
                      (MpIcons.chat, s.helpSuggest3), (MpIcons.monitor, s.helpSuggest4),
                    ]) ...[
                      const SizedBox(height: MpSpace.s1),
                      MpButton(tooltip: s.helpAskTip, icon: icon, label: q, wrapLabel: true,
                        expand: true, large: true, kind: ButtonKind.quiet, onPressed: () => _ask(q)),
                    ],
                  ]),
                ),
              ))
            : ListView(
                key: const PageStorageKey(HelpTab.ask),
                controller: _scroll,
                padding: const EdgeInsets.all(MpSpace.s4),
                children: [_column(Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final x in turns) _turn(t, s, x)],
                ))],
              )),
        Container(height: 1, color: t.c.strokeSubtle),
        Padding(
          padding: const EdgeInsets.all(MpSpace.s3),
          child: _column(
            Row(
              children: [
                Expanded(child: MpTextField(
                  controller: _askText, focusNode: _askFocus, name: s.helpAskField, hint: s.helpAskHint,
                  onSubmitted: _ask, onEscape: _escape,
                )),
                const SizedBox(width: MpSpace.s1),
                ValueListenableBuilder(
                  valueListenable: _askText,
                  builder: (_, value, _) => MpButton(
                    tooltip: s.helpAskTip,
                    label: s.helpAsk, keys: 'Enter', kind: ButtonKind.primary,
                    onPressed: value.text.trim().isEmpty ? null : () => _ask(value.text),
                  ),
                ),
                if (turns.isNotEmpty) ...[
                  const SizedBox(width: MpSpace.s1),
                  MpButton(icon: MpIcons.plus, kind: ButtonKind.ghost, tooltip: s.helpNewTip, onPressed: h.newConversation),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _turn(MpTheme t, S s, Turn x) => Padding(
    padding: const EdgeInsets.only(bottom: MpSpace.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: MpIcon(MpIcons.chat, color: t.c.text3)),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(x.question, style: t.bodyStrong.copyWith(color: t.c.text2))),
          ],
        ),
        const SizedBox(height: MpSpace.s2),
        _answer(t, s, x),
      ],
    ),
  );

  Widget _answer(MpTheme t, S s, Turn x) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (x.answer.isNotEmpty) Semantics(liveRegion: x.writing, child: Markdown(x.answer, onLink: _openPage)),
      if (x.writing) ...[
        if (x.answer.isNotEmpty) const SizedBox(height: MpSpace.s1),
        Text(x.rewriting ? s.helpRewriting : s.helpWriting, style: t.caption.copyWith(color: t.c.text3)),
      ],
      if (x.coreLost || x.problem != HelpProblem.HELP_PROBLEM_NONE) ...[
        const SizedBox(height: MpSpace.s1),
        _line(t, MpIcons.err, t.c.err, x.coreLost ? s.helpCoreLost : _problem(s, x.problem)),
      ],
      if (x.proposal != null) ...[const SizedBox(height: MpSpace.s2), _proposal(t, s, x.proposal!)],
    ],
  );

  String _problem(S s, HelpProblem p) => switch (p) {
    HelpProblem.HELP_PROBLEM_NO_KEY => macDesktop ? s.helpNoKeyMac : s.helpNoKey,
    HelpProblem.HELP_PROBLEM_OFFLINE => s.helpOffline,
    HelpProblem.HELP_PROBLEM_RATE_LIMITED => s.helpRateLimited,
    HelpProblem.HELP_PROBLEM_BUSY => s.helpBusy,
    HelpProblem.HELP_PROBLEM_KEY_REJECTED => s.helpKeyRejected,
    _ => s.helpFailed,
  };

  /// An icon that carries the meaning and text that stays text-1 (errors are never red text).
  Widget _line(MpTheme t, MpIcons icon, Color color, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: MpIcon(icon, color: color)),
      const SizedBox(width: MpSpace.s1),
      Expanded(child: Text(text, style: t.body)),
    ],
  );

  // ------------------------------------------------------------------ proposals

  /// One line per action, exactly what changes; LIVE where the screens change now. Run carries the
  /// operator's click; a typed "yes" never does.
  Widget _proposal(MpTheme t, S s, Proposal p, {bool focusRun = false}) {
    final blocked = h.confirmationOpen;
    final confirming = p.phase == Phase.confirming;
    final run = blocked ? null : () {
      if (!p.open || confirming != (p.phase == Phase.confirming)) return;
      if (p == h.emergency?.fix) {
        h.runFix(s);
      } else {
        h.run(p, s);
      }
      if (p.phase == Phase.confirming) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _pending == p && _cancelRemoval.context != null) _cancelRemoval.requestFocus();
        });
      }
    };
    return Container(
      padding: EdgeInsets.all(focusRun ? MpSpace.s4 : MpSpace.s3),
      decoration: BoxDecoration(
        color: t.c.bgRaised,
        border: Border.all(color: p.open ? t.c.strokeStrong : t.c.stroke),
        borderRadius: BorderRadius.circular(MpRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.helpProposal, style: focusRun ? t.subtitle : t.label),
          SizedBox(height: focusRun ? MpSpace.s2 : MpSpace.s1),
          for (final a in p.p.actions)
            Padding(
              padding: const EdgeInsets.only(bottom: MpSpace.s1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: MpSpace.s4 + MpSpace.s4 * t.textScale,
                    child: a.live ? Align(alignment: Alignment.topLeft, child: Tag(s.live, kind: TagKind.live)) : null,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(describe(s, a), style: t.body),
                        if (a.restart) Text(s.helpRestart, style: t.caption.copyWith(color: t.c.text2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (p.open) ...[
            if (confirming) ...[
              _line(t, MpIcons.warn, t.c.warn, s.helpConfirmRemove),
              const SizedBox(height: MpSpace.s1),
            ],
            if (p.blocked || blocked) ...[
              _line(t, MpIcons.warn, t.c.warn, s.helpBlocked),
              const SizedBox(height: MpSpace.s1),
            ],
            if (!confirming && !blocked && !p.blocked) Text(s.helpProposalNote, style: t.caption.copyWith(color: t.c.text2)),
            // Leave Run below the last row of the symptom picker. A second
            // click on Stage must not fall on an approval for a live change.
            SizedBox(height: focusRun ? MpSpace.s4 : MpSpace.s2),
            // A second click on Run must not approve the removal that just appeared.
            Wrap(
              alignment: confirming ? WrapAlignment.end : WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: MpSpace.s1, runSpacing: MpSpace.s1,
              children: [
                if (confirming)
                  MpButton(tooltip: s.helpKeepCardTip, label: s.helpCancel, keys: 'Esc', focusNode: _cancelRemoval,
                    strong: true, large: true, onPressed: _escape),
                if (p.destructive)
                  MpButton(
                    tooltip: confirming ? s.helpRemoveCardTip : s.helpRunConfirmTip,
                    key: ValueKey('remove ${p.p.id} ${p.phase}'),
                    label: confirming ? s.helpRemoveAnyway : s.helpRun,
                    icon: MpIcons.trash, large: true,
                    onPressed: run,
                  )
                else
                  _RunButton(
                    key: ValueKey('run ${p.p.id} ${p.phase}'),
                    label: s.helpRun, autofocus: focusRun,
                    onPressed: run,
                  ),
                if (!confirming)
                  MpButton(tooltip: s.helpCancelTip, label: s.helpCancel, keys: focusRun ? 'Esc' : null, large: focusRun || p.destructive, onPressed: () => h.cancel(p)),
              ],
            ),
          ],
          for (final r in p.results)
            Semantics(liveRegion: true, child: _line(t, r.confirmed ? MpIcons.check : MpIcons.err, r.confirmed ? t.c.text2 : t.c.err, r.text)),
          if (p.phase == Phase.cancelled) Text(s.helpCancelled, style: t.caption.copyWith(color: t.c.text2)),
          if (p.phase == Phase.replaced) Text(s.helpReplaced, style: t.caption.copyWith(color: t.c.text2)),
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ Emergency

  Widget _emergency(MpTheme t, S s) {
    final e = h.emergency;
    final selected = _webSymptom;
    final symptoms = [
      (HelpSymptom.HELP_SYMPTOM_BLACK, MpIcons.monitor, s.helpSymBlack),
      (HelpSymptom.HELP_SYMPTOM_LYRICS, MpIcons.broadcast, s.helpSymLyrics),
      (HelpSymptom.HELP_SYMPTOM_SOUND, MpIcons.note, s.helpSymSound),
      (HelpSymptom.HELP_SYMPTOM_WRONG_SLIDE, MpIcons.doc, s.helpSymWrong),
      (HelpSymptom.HELP_SYMPTOM_STAGE, MpIcons.eye, s.helpSymStage),
      (HelpSymptom.HELP_SYMPTOM_FROZEN, MpIcons.warn, s.helpSymFrozen),
    ];
    return SingleChildScrollView(
      key: ObjectKey(e),
      padding: EdgeInsets.all(LayoutClass.current(context).short ? MpSpace.s2 : MpSpace.s4),
      child: _column(
        !kIsWeb && e != null ? _check(t, s, e) : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.helpEmergencyIntro, style: t.subtitle),
            const SizedBox(height: MpSpace.s3),
            LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth >= 400 ? (box.maxWidth - MpSpace.s1) / 2 : box.maxWidth;
                return Wrap(
                  spacing: MpSpace.s1,
                  runSpacing: MpSpace.s1,
                  children: [
                    for (final (i, (sym, icon, label)) in symptoms.indexed)
                      SizedBox(
                        width: w,
                        child: _Symptom(
                          icon: icon,
                          label: label,
                          autofocus: selected == null ? i == 0 : selected == sym,
                          chosen: selected == sym,
                          onPressed: kIsWeb
                              ? () => setState(() => _webSymptom = sym)
                              : () => h.diagnose(sym, label, statusLine: _status),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (kIsWeb) ...[
              if (selected != null) _webSteps(t, s, selected),
            ] else ...[
              const SizedBox(height: MpSpace.s2),
              MpTextField(
                controller: _describeText, focusNode: _describeFocus, name: s.helpDescribeField, hint: s.helpSymOther,
                onEscape: _escape,
                onSubmitted: (v) {
                  if (v.trim().isEmpty) return;
                  h.diagnose(HelpSymptom.HELP_SYMPTOM_UNSPECIFIED, v.trim(), statusLine: _status);
                  _describeText.clear();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Browsers have the guide and the booth's output status. Only the booth
  /// app can request a diagnosis, ask the assistant or run a proposed fix.
  Widget _webSteps(MpTheme t, S s, HelpSymptom symptom) {
    final (steps, slug) = switch (symptom) {
      HelpSymptom.HELP_SYMPTOM_BLACK => (s.helpWebBlack, '14-previews'),
      HelpSymptom.HELP_SYMPTOM_LYRICS => (s.helpWebLyrics, '04-looks-and-stage'),
      HelpSymptom.HELP_SYMPTOM_SOUND => (s.helpWebSound, '07-audio'),
      HelpSymptom.HELP_SYMPTOM_WRONG_SLIDE => (s.helpWebWrong, '02-going-live'),
      HelpSymptom.HELP_SYMPTOM_STAGE => (s.helpWebStage, '04-looks-and-stage'),
      _ => (s.helpWebFrozen, '15-problems'),
    };
    final page = guideIn(h.language).firstWhere((p) => p.slug == slug);
    final show = h.show;
    return Padding(
      padding: const EdgeInsets.only(top: MpSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Watch([show.lib, show.hiddenOutputs, show.core.link], (context) {
            final hidden = show.lib.value.screens.where((screen) {
              if (!show.boothConnected || !show.hiddenOutputs.value.contains(screen.id)) return false;
              return switch (symptom) {
                HelpSymptom.HELP_SYMPTOM_BLACK => true,
                HelpSymptom.HELP_SYMPTOM_LYRICS => !screen.stage,
                HelpSymptom.HELP_SYMPTOM_STAGE => screen.stage,
                _ => false,
              };
            }).map((screen) => liveOutputName(s, screen));
            final advice = hidden.isEmpty ? steps : s.helpWebHidden(hidden.join(', '));
            return Semantics(container: true, liveRegion: true, child: Text(advice, style: t.body));
          }),
          const SizedBox(height: MpSpace.s2),
          MpButton(tooltip: s.helpPageTip(page.title), icon: MpIcons.book, label: page.title, wrapLabel: true, large: true, onPressed: () => _openPage(slug)),
        ],
      ),
    );
  }

  Widget _check(MpTheme t, S s, EmergencyCheck e) {
    // The next Enter may change a live output. Replace the picker so the
    // diagnosis, proposed effect and Run stay together even at 1024 by 560.
    final children = <Widget>[
      Row(children: [
        Expanded(child: Text(e.label, style: t.title)),
        const SizedBox(width: MpSpace.s2),
        MpButton(
          tooltip: s.helpOtherTip,
          key: ValueKey((e.checking, e.fix?.phase)),
          label: s.helpOtherSymptoms,
          icon: MpIcons.list,
          kind: ButtonKind.ghost,
          large: true,
          autofocus: !e.checking && !_escCancels,
          onPressed: h.endEmergency,
        ),
      ]),
      const SizedBox(height: MpSpace.s3),
    ];
    void gap() => children.add(const SizedBox(height: MpSpace.s2));
    final cause = e.cause;
    if (e.checking) {
      children.add(Text(s.helpChecking, style: t.body.copyWith(color: t.c.text2)));
    } else if (e.coreLost) {
      children
        ..add(Semantics(liveRegion: true, child: _line(t, MpIcons.err, t.c.err, s.lostBanner)))
        ..add(const SizedBox(height: MpSpace.s1))
        ..add(Text(s.helpPerson, style: t.caption.copyWith(color: t.c.text2)));
    } else if (e.symptom == HelpSymptom.HELP_SYMPTOM_FROZEN && e.asked == null) {
      children.add(Semantics(liveRegion: true, child: _line(t, MpIcons.check, t.c.text2, s.helpCoreAnswers(e.took!.inMilliseconds))));
      gap();
      children.add(Align(alignment: Alignment.centerLeft, child: MpButton(tooltip: s.helpAskAssistantTip, label: s.helpAskAssistant, onPressed: () => h.askAboutEmergency(statusLine: _status))));
    } else if (cause != null) {
      // every cause the checks found; the fix on offer under the cause it fixes
      for (final (i, c) in e.causes.indexed) {
        if (i > 0) children.add(const SizedBox(height: MpSpace.s1));
        children.add(Semantics(liveRegion: i == 0, child: _line(t, MpIcons.warn, t.c.warn, causeText(s, c))));
        if (i == e.at && e.fix != null) {
          children.add(const SizedBox(height: MpSpace.s4));
          children.add(e.fix!.phase == Phase.cancelled
              ? Semantics(liveRegion: true, child: Text(s.helpCancelled, style: t.body))
              : _proposal(t, s, e.fix!, focusRun: true));
        } else if (!(c.hasFix() && c.fix.actions.isNotEmpty)) {
          children.add(Padding(padding: const EdgeInsets.only(left: 24), child: Text(s.helpPerson, style: t.caption.copyWith(color: t.c.text2))));
        }
      }
    }
    if (e.result != null) {
      gap();
      children.add(Semantics(liveRegion: true, child: _line(t, e.fixed ? MpIcons.check : MpIcons.warn, e.fixed ? t.c.text2 : t.c.warn, e.result!)));
    }
    final asked = e.asked;
    if (asked != null) {
      gap();
      if (asked.writing && asked.answer.isEmpty) children.add(Text(s.helpLooking, style: t.body.copyWith(color: t.c.text2)));
      children.add(_answer(t, s, asked));
    } else if (!e.checking && !e.coreLost && e.result == null && e.causes.isEmpty && e.symptom != HelpSymptom.HELP_SYMPTOM_FROZEN) {
      children.add(Text(s.helpNoCause, style: t.body));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  // ------------------------------------------------------------------ Guide and Keys

  void _openPage(String target) {
    final slug = target.split('#').first.replaceAll('.md', '').split('/').last;
    if (!guideIn(h.language).any((p) => p.slug == slug)) return;
    _guideText.clear();
    setState(() => _page = slug);
    h.tab.value = HelpTab.guide;
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealTopic());
  }

  /// A link can go to a topic far down the index. Keep the index and the
  /// article together. Enter on arrival must not open the first guide page.
  void _revealTopic({bool focus = true}) {
    final topic = _currentTopic.currentContext;
    if (topic == null) return;
    Scrollable.ensureVisible(topic, alignment: .5);
    if (focus) Focus.of(topic).requestFocus();
  }

  Widget _guide(MpTheme t, S s) {
    final lang = h.language;
    final hits = searchGuide(lang, _guideText.text);
    final page = hits.where((p) => p.slug == _page).firstOrNull ?? hits.firstOrNull;
    // Browse the matching articles without giving up the search caret. Enter moves to
    // the selected topic, so a keyboard user can keep navigating down the index.
    void move(int delta) {
      if (page == null || !_guideText.value.composing.isCollapsed) return;
      final index = hits.indexOf(page) + delta;
      if (index < 0 || index >= hits.length) return;
      setState(() => _page = hits[index].slug);
      final focus = !_guideFocus.hasFocus;
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealTopic(focus: focus));
    }

    final search = (page?.slug, _query);
    if (search != _lastSearch) {
      _lastSearch = search;
      if (_query.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final row = _match.currentContext;
          if (row != null && search == _lastSearch) Scrollable.ensureVisible(row, alignment: .25);
        });
      }
    }
    return LayoutBuilder(builder: (context, box) {
      final navWidth = (box.maxWidth * .36).clamp(188.0, 260.0);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: navWidth,
            color: t.c.bgBase,
            child: CallbackShortcuts(bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
              const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
            }, child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(MpSpace.s2),
                  child: Row(children: [
                    Expanded(child: MpTextField(
                      controller: _guideText, focusNode: _guideFocus, name: s.helpGuideField, hint: s.helpGuideSearch,
                      onEscape: _escape,
                      onEditingComplete: _guideText.clearComposing,
                      onSubmitted: (_) { if (page != null) _revealTopic(); },
                    )),
                    if (_query.isNotEmpty)
                      MpTextField.clearButton(_guideText, _guideFocus, tooltip: s.clearSearchTip),
                  ]),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    key: PageStorageKey(_query),
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
                    child: Column(children: [
                      if (hits.isEmpty) Semantics(liveRegion: true, child: Text(s.helpGuideNone(_query), style: t.caption)),
                      for (final p in hits)
                        Pressable(
                          selected: p == page,
                          onPressed: () => setState(() => _page = p.slug),
                          builder: (context, st) => FocusRing(
                            show: st.focused,
                            child: AnimatedContainer(
                              duration: st.pressed || st.focused ? Duration.zero : t.dur(MpMotion.durPress),
                              curve: MpMotion.easeOut,
                              constraints: BoxConstraints(minHeight: t.height(MpHeight.row)),
                              padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: st.pressed ? t.c.bgControlPress : p == page ? t.c.select : st.hovered ? t.c.bgRaised : null,
                                borderRadius: BorderRadius.circular(MpRadius.control),
                              ),
                              child: Text(p.title, key: p == page ? _currentTopic : null,
                                style: p == page ? t.body.copyWith(color: t.c.text1) : t.body),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ],
            )),
          ),
          Container(width: 1, color: t.c.stroke),
          Expanded(
            child: page == null
                ? const SizedBox.shrink()
                : SingleChildScrollView(
                    key: PageStorageKey(search),
                    padding: EdgeInsets.all(box.maxWidth < 700 ? MpSpace.s2 : MpSpace.s4),
                    child: Align(alignment: Alignment.topCenter, child: Markdown(page.markdown, onLink: _openPage, query: _query, match: _match)),
                  ),
          ),
        ],
      );
    });
  }

  Widget _keys(MpTheme t, S s) => SingleChildScrollView(
    key: const PageStorageKey(HelpTab.keys),
    padding: const EdgeInsets.all(MpSpace.s4),
    child: _column(Markdown(keysPage(h.language).markdown, keys: true, maxWidth: 720, onLink: _openPage)),
  );
}

/// One symptom: a large target (Fitts), the label in full.
class _Symptom extends StatelessWidget {
  const _Symptom({required this.icon, required this.label, required this.onPressed, this.autofocus = false, this.chosen = false});
  final MpIcons icon;
  final String label;
  final VoidCallback onPressed;
  final bool autofocus, chosen;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Pressable(
      autofocus: autofocus,
      selected: chosen,
      onPressed: onPressed,
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: Container(
          constraints: BoxConstraints(minHeight: t.height(56)),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3, vertical: MpSpace.s2),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: chosen ? t.c.select : (st.pressed ? t.c.bgControlPress : (st.hovered ? t.c.bgControlHover : t.c.bgControl)),
            border: Border.all(color: chosen ? t.c.selectStroke : t.c.stroke),
            borderRadius: BorderRadius.circular(MpRadius.card),
          ),
          child: Row(children: [
            Container(
              width: 30, height: 30,
              decoration: BoxDecoration(
                color: chosen ? t.c.bgRaised : t.c.bgPanel,
                borderRadius: BorderRadius.circular(MpRadius.control),
              ),
              alignment: Alignment.center,
              child: MpIcon(icon, size: 16, color: chosen ? t.c.text1 : t.c.warn),
            ),
            const SizedBox(width: MpSpace.s2),
            Expanded(child: Text(label, style: t.bodyStrong)),
            const SizedBox(width: MpSpace.s1),
            SizedBox(width: 16, child: MpIcon(chosen ? MpIcons.check : MpIcons.right, size: 14, color: chosen ? t.c.text1 : t.c.text3)),
          ]),
        ),
      ),
    );
  }
}

/// Run: the operator's approval. Large, a strong edge, focused when a fix is on offer so Enter runs it.
class _RunButton extends StatefulWidget {
  const _RunButton({super.key, required this.label, required this.onPressed, this.autofocus = false});
  final String label;
  final VoidCallback? onPressed;
  final bool autofocus;

  @override
  State<_RunButton> createState() => _RunButtonState();
}

class _RunButtonState extends State<_RunButton> {
  final _focus = FocusNode(debugLabel: 'run');

  @override
  void initState() {
    super.initState();
    if (!widget.autofocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // A proposal with many causes can be taller than a short window.
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
      _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final label = widget.label;
    return Pressable(
      focusNode: _focus,
      semanticLabel: label,
      onPressed: widget.onPressed,
      builder: (context, st) {
        final fg = st.enabled ? t.c.text1 : t.c.text4;
        return FocusRing(
          show: st.focused,
          child: Container(
            height: t.height(MpHeight.controlLg),
            padding: const EdgeInsets.symmetric(horizontal: MpSpace.s3),
            decoration: BoxDecoration(
              color: !st.enabled ? t.c.bgRaised : (st.pressed ? t.c.bgControlPress : (st.hovered ? t.c.bgControlHover : t.c.bgControl)),
              border: Border.all(color: st.enabled ? t.c.text2 : t.c.strokeSubtle, width: st.enabled ? 2 : 1),
              borderRadius: BorderRadius.circular(MpRadius.button),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MpIcon(MpIcons.play, color: fg),
                const SizedBox(width: MpSpace.s1),
                Text(label, style: t.bodyStrong.copyWith(color: fg)),
              ],
            ),
          ),
        );
      },
    );
  }
}
