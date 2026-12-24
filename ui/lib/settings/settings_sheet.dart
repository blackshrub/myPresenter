import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, listEquals;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../api/client.dart' show CoreError, Link;
import '../api/pb/api.pb.dart' hide Align;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/window_frame.dart' show macDesktop, loginStatus, openLoginItems;
import '../show/keys.dart';
import '../show/output_status.dart' show screenLabel;
import '../show/playlist_pane.dart' show Watch;
import '../show/chrome.dart' show restartToUpdate, updateStatus;
import '../state/show.dart' show Note, StatusNote, operatorDate;
import '../platform/backup.dart';
import '../platform/windows.dart' show pickPicture;
import '../show/media_preview.dart' show loadPoster, mediaFileName, posterImage;
import 'backup.dart';
import 'cameras.dart';
import 'controllers.dart';
import 'booth_access.dart';
import 'fields.dart';
import 'import.dart';
import 'setup.dart';

/// Settings (docs/ui/setup-and-settings.md): an overlay page with a left navigation, opened with the
/// gear or Ctrl+,. Changes are saved as they are made, except Audio and Remote control while
/// something is on air: those are locked until Unlock, and then wait for Apply.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.setup,
    required this.onClose,
    required this.onScreens,
    required this.onKeys,
    required this.onGuide,
    required this.onFirstRun,
    required this.section,
    required this.onSelect,
  });
  final SetupController setup;
  final VoidCallback onClose, onScreens, onKeys;
  /// Opens the guide with this search.
  final ValueChanged<String> onGuide;
  final VoidCallback? onFirstRun;
  final String section;
  final ValueChanged<String> onSelect;

  // The command palette and the navigation rail must agree about which
  // pages this booth supports. Outputs already has its own workspace.
  static List<(String?, String, String)> pages(SetupController setup, S s) {
    final info = setup.info.value;
    return [
      (s.setGroupOperator, 'general', s.setGeneral),
      (null, 'shortcuts', s.setShortcuts),
      if (setup.core.protocolMinor >= 64) (null, 'appearance', s.setAppearance),
      (s.setGroupComputer, 'audio', s.audio),
      (null, 'outputs', s.setOutputs),
      if (hasCameras(setup)) (null, 'cameras', s.setCameras),
      if (hasControllers(setup)) (null, 'controllers', s.setControllers),
      if (info?.settings.hasStudio() ?? false) (null, 'studio', s.setStudio),
      if (_canAccessBooth(setup)) (null, 'remote', s.boothAccess),
      (null, 'backups', s.setLibrary),
      if (setup.core.protocolMinor < 14) (null, 'auto', s.setAutoLooks),
      if (info != null && reports(info, updateTag)) (null, 'updates', s.setUpdates),
      (null, 'localApi', s.boothLocalApi),
    ];
  }

  static bool _canAccessBooth(SetupController setup) => setup.core.protocolMinor >= 13 && !setup.show.remoteReadOnly;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

/// Connections that few churches use. They stay behind one row, always in the same place.
const _rare = {'cameras', 'controllers', 'studio', 'localApi'};

/// Sections that change what the outputs or the sound do: locked during a service.
const _guarded = {'audio', 'remote', 'localApi', 'studio'};

class _SettingsSheetState extends State<SettingsSheet> {
  // The two repair links from Readiness open different controls on the same page.
  String get _section => switch (widget.section) {
    'backupFolder' || 'backupSync' => 'backups',
    _ => widget.section,
  };
  var _unlocked = false, _tokenShown = false;

  /// Only the fields changed while unlocked are waiting for Apply.
  ({Settings base, Settings edited})? _draft;
  String? _note;
  bool _applying = false, _testing = false;
  int _audioWrites = 0;
  final _invalidAudio = <String>{};

  var _more = false;
  final _lastRare = GlobalKey();

  void _toggleMore() {
    setState(() => _more = !_more);
    // On a short window the rows open below the edge of the menu.
    if (!_more) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_lastRare.currentContext case final row?) {
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: MpTheme.of(context).dur(MpMotion.durMove), curve: MpMotion.easeOut);
      }
    });
  }

  void _select(String page) => setState(() {
    if (page != _section) _invalidAudio.clear();
    widget.onSelect(page);
    _note = null;
    _tokenShown = false;
  });

  Future<void> _leave(VoidCallback leave) async {
    if (_applying) return;
    if (_draft != null) {
      final s = S.of(context);
      final discard = await confirm(Overlay.of(context),
        title: s.setDiscardTitle, body: s.setDiscardHint, keep: s.setEditing, act: s.setDiscard, destructive: true);
      if (!mounted || !discard) return;
    }
    leave();
  }

  SetupController get setup => widget.setup;
  bool get _onAir => serviceOn(setup.show.air.value);
  bool get _locked => _applying || (_onAir && !_unlocked);

  @override
  void initState() {
    super.initState();
    setup.show.air.addListener(_serviceChanged);
    if (widget.section == 'backupFolder') {
      _backupOptions = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final folder = _backupButton.currentContext;
        if (folder != null) Scrollable.ensureVisible(folder, alignment: .32);
      });
    }
  }

  void _serviceChanged() {
    if (!_onAir) _unlocked = false;
    if (_locked) _invalidAudio.clear();
  }

  @override
  void dispose() {
    setup.show.air.removeListener(_serviceChanged);
    super.dispose();
  }

  /// Keep confirmed values from a reconnect, a Help fix or another page
  /// unless the operator explicitly edited that field here.
  Settings get _shown {
    final d = _draft;
    if (d == null) return setup.settings;
    final merged = setup.settings.deepCopy();
    _mergeDraft(merged, d);
    return merged;
  }

  static void _mergeDraft(Settings merged, ({Settings base, Settings edited}) d) {
    final before = d.base.audio, after = d.edited.audio;
    if (before.output != after.output) merged.audio.output = after.output;
    if (!listEquals(before.channels, after.channels)) {
      merged.audio.channels
        ..clear()
        ..addAll(after.channels);
    }
    if (before.gainDb != after.gainDb) merged.audio.gainDb = after.gainDb;
    if (before.delayMs != after.delayMs) merged.audio.delayMs = after.delayMs;
    if (before.ndi != after.ndi) merged.audio.ndi = after.ndi;
    if (d.base.api.listen != d.edited.api.listen) merged.api.listen = d.edited.api.listen;
    if (merged.hasStudio()) {
      final old = d.base.studio, next = d.edited.studio;
      if (old.obsHost != next.obsHost) merged.studio.obsHost = next.obsHost;
      if (old.obsPort != next.obsPort) merged.studio.obsPort = next.obsPort;
      if (old.vmixUrl != next.vmixUrl) merged.studio.vmixUrl = next.vmixUrl;
    }
  }

  /// Applies [edit] to a copy and saves it, or keeps it as a draft (a guarded change during a service).
  Future<void> _change(void Function(Settings) edit, {bool guarded = false}) async {
    if (guarded && _locked) return;
    if (guarded && (_onAir || _draft != null)) {
      final next = _shown.deepCopy();
      edit(next);
      setState(() {
        _draft = (base: setup.settings, edited: next);
        if (_shown == setup.settings) _draft = null;
      });
      return;
    }
    setState(() => _note = null);
    await setup.save(edit, ifLive: guarded ? S.of(context).setLocked : null);
  }

  final _backupButton = GlobalKey();
  var _backupOptions = false, _moreBackups = false, _details = false, _clearKeys = false;
  bool get _canReplace => setup.libraryChange.value?.busy != true && setup.core.link.value == Link.ok;

  /// An import or a restore: the core backs up, loads the new library and swaps it in while running.
  Future<void> _library(String title, {String? backup, bool chooseFolder = false}) async {
    if (!_canReplace) return;
    final s = S.of(context);
    final source = _section;
    final folder = chooseFolder ? await backupPort?.folder(s.frLibImport) : '';
    if (!mounted || folder == null || chooseFolder && folder.isEmpty || !_canReplace || source != _section) return;
    // The previous library is a separate backup. Ctrl+Z cannot bring back
    // the rundown an operator is preparing for the next cue.
    final replace = await confirm(Overlay.of(context),
      title: chooseFolder ? s.setImportFolder(folder) : title, body: s.setImportBody, keep: s.editCancel,
      act: backup == null ? s.frLibImport : s.setRestore, destructive: true);
    if (!mounted || !replace || !_canReplace || _section != source) return;
    try {
      await (backup == null ? setup.importProPresenter(folder) : setup.restoreBackup(backup));
    } on CoreError {
      // The result and any error follow the job, including after this sheet closes.
    }
  }

  Future<void> _apply() async {
    final draft = _draft;
    if (draft == null || _locked) return;
    setState(() => _applying = true);
    final ok = await setup.save((next) => _mergeDraft(next, draft), ifLive: _unlocked ? null : S.of(context).setLocked);
    if (!mounted) return;
    setState(() {
      _applying = false;
      if (ok) {
        _draft = null;
        _unlocked = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Watch([setup.info, setup.error, setup.show.air, setup.show.core.link, setup.libraryChange,
        setup.show.updateChecking, setup.show.updateReady], (context) {
      final info = setup.info.value;
      final pages = SettingsSheet.pages(setup, s);
      final folded = [for (final p in pages) if (_rare.contains(p.$2)) p];
      // One page behind a row saves nothing. A link from elsewhere opens the row for its page.
      if (folded.length == 1) folded.clear();
      final more = _more || folded.any((p) => p.$2 == _section);
      Widget item((String?, String, String) page) => _item(page.$2, page.$3);
      return Sheet(
        label: s.settings,
        page: pages.indexWhere((p) => p.$2 == _section),
        onClose: _applying ? null : () => _leave(widget.onClose),
        // Keep Tab inside the navigation until it reaches the last category.
        // Sorting both columns by y interleaves the form with the sidebar.
        nav: FocusTraversalGroup(child: SingleChildScrollView(child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final page in pages) if (!folded.contains(page)) ...[
              if (page.$1 case final group?) NavGroup(group),
              item(page),
            ],
            if (folded.isNotEmpty) ...[
              _NavItem(name: s.setMore, icon: MpIcons.link, current: false, open: more,
                onPressed: folded.any((p) => p.$2 == _section) ? null : _toggleMore),
              if (more) for (final page in folded) Padding(key: page == folded.last ? _lastRare : null,
                padding: const EdgeInsets.only(left: MpSpace.s2), child: item(page)),
            ],
          ],
        ))),
        body: FocusTraversalGroup(child: info == null ? _waiting(context) : _page(context, info)),
        footer: _draft == null ? null : _applyBar(context),
      );
    });
  }

  Widget _item(String key, String name) => _NavItem(
    name: name, current: key == _section,
    icon: switch (key) {
      'shortcuts' => MpIcons.keyboard,
      'appearance' => MpIcons.eye,
      'audio' => MpIcons.song,
      'outputs' => MpIcons.monitor,
      'cameras' => MpIcons.camera,
      'controllers' => MpIcons.piano,
      'studio' => MpIcons.broadcast,
      'remote' => MpIcons.remote,
      'localApi' => MpIcons.lock,
      'backups' => MpIcons.clock,
      'auto' => MpIcons.layers,
      'updates' => MpIcons.download,
      _ => MpIcons.gear,
    },
    external: key == 'outputs',
    onPressed: key == 'outputs' ? () => _leave(widget.onScreens) : () => _select(key),
  );

  Widget _waiting(BuildContext context) {
    final s = S.of(context);
    final lost = setup.show.core.link.value == Link.lost;
    final error = setup.error.value;
    return SheetPage(title: s.settings, children: [
      if (lost || error != null) ...[
        MpBanner(text: lost ? s.setCoreLost : error!),
        MpButton(tooltip: s.tryAgainTip, label: s.editReflowRetry, onPressed: lost ? null : setup.load),
      ] else Para(s.setLoading),
    ]);
  }

  Widget _applyBar(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s4, vertical: MpSpace.s2),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.strokeSubtle))),
      child: Row(
        children: [
          Expanded(child: Text(s.setPending, style: t.bodyStrong)),
          const SizedBox(width: MpSpace.s1),
          MpButton(tooltip: s.setDiscardTip, label: s.setDiscard, destructive: true, onPressed: _applying ? null : () => setState(() {
            _draft = null;
            _unlocked = false;
            _invalidAudio.clear();
          })),
          const SizedBox(width: MpSpace.s1),
          MpButton(tooltip: s.setApplyTip, label: s.setApply, kind: ButtonKind.primary, strong: true, busy: _applying,
            onPressed: _locked || _invalidAudio.isNotEmpty || setup.info.value == null ? null : _apply),
        ],
      ),
    );
  }

  Widget _page(BuildContext context, SetupInfo info) {
    final s = S.of(context);
    final st = _shown;
    final change = setup.libraryChange.value;
    final restoring = change?.backup;
    final busy = change?.busy == true;
    final common = <Widget>[
      if (setup.error.value case final e?) MpBanner(text: s.setNotSaved(e)),
      if (_guarded.contains(_section) && _locked && !_applying)
        LockBanner(text: s.setLocked, unlock: s.setUnlock, onUnlock: () => setState(() => _unlocked = true)),
    ];
    final t = MpTheme.of(context);
    return switch (_section) {
      'shortcuts' => _shortcuts(context, st, common),
      'appearance' => _appearance(context, st, common),
      'audio' => Watch([setup.show.audio], (context) => _audio(context, info, st, common)),
      'remote' when SettingsSheet._canAccessBooth(setup) => SheetPage(title: s.boothAccess, children: [
        BoothAccessPanel(core: setup.core),
      ]),
      'remote' || 'localApi' => _remote(context, info, st, common),
      'backups' => SheetPage(
        title: s.setLibrary,
        children: [
          ...common,
          if (backupPort != null) ...[
            Watch([setup.show.lib, setup.show.air], (_) => BoothTransfer(
              openDetails: widget.section == 'backupSync', rundowns: setup.show.lib.value.rundowns, live: serviceOn(setup.show.air.value))),
            Container(height: 1, color: t.c.strokeSubtle),
          ],
          if (!busy && !_canReplace && setup.error.value == null && change?.error == null)
            if (setup.core.link.value == Link.lost) MpBanner(text: s.setCoreLost)
            else Notice(setup.core.link.value == Link.connecting ? s.coreConnecting : s.coreSlow, icon: MpIcons.clock),
          if (busy) Semantics(liveRegion: true, child: Notice(
            restoring == null ? s.setImporting : s.setRestoring, icon: MpIcons.reset)),
          if (change?.error case final e?) MpBanner(text: e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE
              ? s.setLibraryUnconfirmed : e.message),
          if (change?.count case final n?) Semantics(liveRegion: true, child: Notice(
            restoring == null ? s.setImported(n) : s.setRestored(n), icon: MpIcons.check, boxed: true)),
          _withDetails(Row(children: [
            Expanded(child: Semantics(header: true, child: Text(s.setBackupList, style: t.subtitle))),
            MpButton(key: _backupButton, autofocus: widget.section == 'backupFolder',
              tooltip: s.setBackupSettingsTip, label: s.setBackupSettings, expanded: _backupOptions,
              kind: ButtonKind.quiet, onPressed: () => setState(() => _backupOptions = !_backupOptions)),
          ]), visible: _backupOptions, keepInView: true, details: [
            FieldRow(label: s.setBackupFolder, child: CommitField(
              value: st.backup.dir, name: s.setBackupFolder, onCommit: (v) => _change((x) => x.backup.dir = v),
            )),
            Para(macDesktop ? s.setBackupBeside : s.setBackupDefault, hint: true),
            FieldRow(label: s.setBackupKeep, child: CommitField(
              value: '${st.backup.keep}', name: s.setBackupKeep, width: 100, check: numberIn(context, 1, 1000),
              onCommit: (v) => _change((x) => x.backup.keep = parseNumber(v).round()),
            )),
            Para(s.setBackupWhen, hint: true),
          ]),
          if (info.backups.isEmpty) Para(s.setBackupNone, hint: true)
          else Column(children: [
            for (final b in _moreBackups ? info.backups : info.backups.take(4))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: MpSpace.sMinus1),
                child: Row(children: [
                  Expanded(child: Text(_when(b), style: t.body)),
                  Text('${(b.bytes.toInt() / 1e6).toStringAsFixed(1)} MB', style: t.caption),
                  const SizedBox(width: MpSpace.s3),
                  MpButton(tooltip: s.setRestoreTip, label: s.setRestore, icon: MpIcons.reset, kind: ButtonKind.quiet, busy: busy && restoring == b.path,
                    semanticLabel: '${s.setRestore} · ${_when(b)}',
                    onPressed: !_canReplace ? null : () => _library(s.setRestoreTitle(_when(b)), backup: b.path)),
                ]),
              ),
          ]),
          if (info.backups.length > 4)
            MpButton(tooltip: _moreBackups ? s.setFewerBackupsTip : s.setAllBackupsTip, label: _moreBackups ? s.setFewerBackups : s.setAllBackups, kind: ButtonKind.ghost,
              onPressed: () => setState(() => _moreBackups = !_moreBackups)),
          Container(height: 1, color: t.c.strokeSubtle),
          if (setup.canImport) ...[
            BibleShelf(setup),
            Container(height: 1, color: t.c.strokeSubtle),
          ],
          // A church moves once. What it uses again stays above (owner, 24 Dec 2026).
          Semantics(header: true, child: Text(s.setMove, style: t.subtitle)),
          for (final (name, warning, effect, button) in [
            if (setup.canImport) (s.setMoveSongs, '', s.setMoveSongsHint, MpButton(tooltip: s.songImportTip, label: s.songImport,
              icon: MpIcons.arrowDown, onPressed: () => openSongImport(context, setup))),
            ('ProPresenter', s.setProPresenterReplaces, info.propresenter.isNotEmpty ? s.frLibFound(info.propresenter, info.propresenterPresentations)
                : backupPort == null ? s.frLibNotFound : s.frLibChoose,
              MpButton(tooltip: s.setImportTip, label: s.frLibImport, icon: MpIcons.arrowDown, busy: busy && restoring == null,
                onPressed: !_canReplace || info.propresenter.isEmpty && backupPort == null ? null
                    : () => _library(s.setImportTitle(info.propresenterPresentations), chooseFolder: info.propresenter.isEmpty))),
          ]) Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: t.bodyStrong),
              const SizedBox(height: MpSpace.s0),
              if (warning.isNotEmpty) Para(warning),
              Para(effect, hint: true),
            ])),
            const SizedBox(width: MpSpace.s3),
            button,
          ]),
        ],
      ),
      'auto' => _auto(context, info, st, common),
      'updates' => _updates(context, info, st, common),
      'studio' => _studio(context, st.studio, common),
      'cameras' => SheetPage(title: s.setCameras, children: [
        ...common,
        CamerasPanel(setup: setup, cameras: st.cameras.list, onChange: _change),
      ]),
      'controllers' => SheetPage(title: s.setControllers, children: [
        ...common,
        ControllersPanel(setup: setup, controllers: st.controllers, onChange: _change, onHelp: () => widget.onGuide('/mypresenter/next')),
      ]),
      _ => _general(context, info, st, common),
    };
  }

  OperatorSettings _operator(Settings st) =>
      st.hasOperator() ? st.operator : OperatorSettings(language: 'en', jumpLetters: true);

  void _preference(void Function(OperatorSettings) edit) => _change((st) {
    if (!st.hasOperator()) st.operator = _operator(st);
    edit(st.operator);
  });

  Widget _general(BuildContext context, SetupInfo info, Settings st, List<Widget> common) {
    final s = S.of(context);
    final o = _operator(st);
    return SheetPage(
      title: s.setGeneral,
      children: [
        ...common,
        FieldRow(
          label: s.setLanguage,
          maxWidth: double.infinity, minControlWidth: 336,
          child: Segmented<String>(
            values: const [('en', 'English'), ('id', 'Bahasa Indonesia')],
            selected: o.language.isEmpty ? 'en' : o.language,
            onSelect: (v) => _preference((x) => x.language = v),
          ),
        ),
        FieldRow(
          label: s.setClick,
          maxWidth: double.infinity, minControlWidth: 336,
          child: Segmented<bool>(
            values: [(false, s.setClickLive), (true, s.setClickCue)],
            selected: o.clickCues,
            onSelect: (v) => _preference((x) => x.clickCues = v),
          ),
        ),
        // Machine settings are saved on the booth only (web_policy.rs).
        if (!kIsWeb && setup.core.protocolMinor >= 74) _standbyPicture(context, st),
        if (reports(info, updateTag) && info.update.version.isNotEmpty)
          if (macDesktop) const _MacStartup()
          else MpSwitch(
            value: flagAt(st, startAtSignInTag), label: s.setStartup, labelLines: 3, minHeight: 36,
            onChanged: (v) => _change((x) => setFlagAt(x, startAtSignInTag, v)),
          ),
        Container(height: 1, color: MpTheme.of(context).c.strokeSubtle),
        if (widget.onFirstRun case final start?) ...[
          MpTooltip(message: _onAir ? s.setAfterLive : s.setAgainHint, child: MpDisclosureRow(
            label: s.setAgain, icon: MpIcons.gear, onPressed: _onAir ? null : () => _leave(start),
          )),
          if (_onAir) Para(s.setAfterLive, hint: true),
        ],
        _withDetails(MpDisclosureRow(label: s.setDetails, icon: MpIcons.chat, open: _details,
          onPressed: () => setState(() => _details = !_details)), visible: _details, details: [
          Notice(info.helpKey ? s.setHelpKey : s.setHelpNoKey, icon: info.helpKey ? MpIcons.check : MpIcons.chat),
          Para(macDesktop ? s.setHelpWhereMac : s.setHelpWhere, hint: true),
          if (setup.core.protocolMinor < 64) Para(macDesktop ? s.setTextSizeMac : s.setTextSize, hint: true),
          Notice(macDesktop ? s.setWhereMac : s.setWhere),
        ]),
      ],
    );
  }

  /// What Standby (F7) shows on every screen but Stage: this picture whole on black, or black.
  Widget _standbyPicture(BuildContext context, Settings st) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final path = st.standbyPicture;
    if (path.isNotEmpty && _standbyPoster?.$1 != path) _standbyPoster = (path, loadPoster(setup.core, path, preserveAlpha: true));
    return FieldRow(
      label: s.standbyPicture,
      maxWidth: double.infinity, minControlWidth: 336,
      child: Row(children: [
        Container(
          width: 64, height: 36, color: const Color(0xFF000000),
          child: path.isEmpty ? null : FutureBuilder(future: _standbyPoster!.$2, builder: (context, poster) => poster.data == null
              ? Center(child: MpIcon(MpIcons.image, color: t.c.text2))
              : posterImage(poster.data!, fit: BoxFit.contain, fallback: const SizedBox())),
        ),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: path.isEmpty ? Text(s.standbyBlack, style: t.body) : MpTooltip(
          message: mediaFileName(path), onlyWhenClipped: true, excludeFromSemantics: true,
          child: Text(mediaFileName(path), style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis),
        )),
        const SizedBox(width: MpSpace.s1),
        MpButton(tooltip: path.isEmpty ? s.standbyChooseTip : s.standbyReplaceTip, label: path.isEmpty ? s.outputChooseImage : s.edReplace, onPressed: () => _chooseStandby(s)),
        if (path.isNotEmpty) ...[
          const SizedBox(width: MpSpace.s1),
          MpButton(tooltip: s.standbyUseBlackTip, label: s.standbyUseBlack, kind: ButtonKind.quiet, onPressed: () => _change((x) => x.standbyPicture = '')),
        ],
      ]),
    );
  }

  (String, Future<MediaPoster?>)? _standbyPoster;

  Future<void> _chooseStandby(S s) async {
    final source = await pickPicture(s.outputChooseImage);
    if (source == null || !mounted) return;
    try {
      final path = await setup.show.importMedia(source, background: true);
      if (mounted) await _change((x) => x.standbyPicture = path);
    } on CoreError catch (e) {
      setup.show.say(StatusNote(Note.refused, arg: e.message));
    }
  }

  Widget _shortcuts(BuildContext context, Settings st, List<Widget> common) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final operator = _operator(st);
    final configurable = setup.core.protocolMinor >= 64;
    Widget binding(String label, ShortcutActivator key) => MergeSemantics(
      child: Row(children: [
        Expanded(child: Text(label, style: t.body)),
        const SizedBox(width: MpSpace.s2),
        KeyCap(keyName(key)),
      ]),
    );
    return SheetPage(title: s.setShortcutTitle, children: [
      ...common,
      binding(s.setModeToggle, Keys.mode),
      if (configurable) MpSwitch(
        value: setup.modeTab, label: s.setModeTab, labelLines: 4, minHeight: 36,
        onChanged: (v) => _preference((x) => x.ctrlTab = v),
      ) else binding(s.setModeToggle, Keys.modeTab),
      Para(s.setModeHint, hint: true),
      _withDetails(MpSwitch(
        value: operator.jumpLetters, label: s.setJumpLetters, labelLines: 4, minHeight: 36,
        onChanged: (v) => _preference((x) => x.jumpLetters = v),
      ), visible: operator.jumpLetters, details: [Para(s.setJumpHint, hint: true)]),
      if (!setup.modeTab || !operator.jumpLetters)
        MpButton(tooltip: s.setResetShortcutsTip, label: s.setReset, icon: MpIcons.reset, kind: ButtonKind.ghost, onPressed: () => _preference((x) {
          if (configurable) x.ctrlTab = true;
          x.jumpLetters = true;
        })),
      Container(height: 1, color: t.c.strokeSubtle),
      // The complete, read-only key map lives in Help.
      _withDetails(MpDisclosureRow(label: s.setOutputKeys, icon: MpIcons.lock, open: _clearKeys,
        onPressed: () => setState(() => _clearKeys = !_clearKeys)), visible: _clearKeys, details: [
        binding(s.clearAll, Keys.clear[Layer.LAYER_ALL]!),
        binding(s.clearSlideFull, Keys.clear[Layer.LAYER_SLIDE]!),
        binding(s.clearMediaFull, Keys.clear[Layer.LAYER_BACKGROUND]!),
        binding(s.clearPropsFull, Keys.clear[Layer.LAYER_PROPS]!),
        binding(s.clearAudioFull, Keys.clear[Layer.LAYER_AUDIO]!),
        binding(s.clearMsgFull, Keys.clear[Layer.LAYER_MESSAGES]!),
        binding(s.standby, Keys.standby),
      ]),
      MpDisclosureRow(label: s.setGuideKeys, icon: MpIcons.book, onPressed: widget.onKeys),
    ]);
  }

  Widget _appearance(BuildContext context, Settings st, List<Widget> common) {
    final s = S.of(context);
    final o = _operator(st);
    final percent = setup.appearance.value.percent;
    return SheetPage(title: s.setAppearance, children: [
      ...common,
      Para(s.setOperatorOnly),
      FieldRow(label: s.setText, child: Segmented<int>(
        values: [(100, s.setSystem), (115, '115%'), (130, '130%')],
        selected: percent,
        onSelect: (v) => _preference((x) => x.textPercent = v),
      )),
      MpSwitch(value: o.highContrast, label: s.setContrast, minHeight: 36, labelLines: 2,
        onChanged: (v) => _preference((x) => x.highContrast = v)),
      MpSwitch(value: o.reduceMotion, label: s.setMotion, minHeight: 36, labelLines: 2,
        onChanged: (v) => _preference((x) => x.reduceMotion = v)),
      if (o.reduceMotion || o.highContrast || percent != 100)
        MpButton(tooltip: s.setResetAppearanceTip, label: s.setReset, icon: MpIcons.reset, kind: ButtonKind.ghost, onPressed: () => _preference((x) {
          x.textPercent = 100;
          x.highContrast = false;
          x.reduceMotion = false;
        })),
      Para(macDesktop ? s.setTextSizeMac : s.setTextSize, hint: true),
    ]);
  }

  Widget _withDetails(Widget control, {required bool visible, required List<Widget> details, bool keepInView = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      control,
      MpReveal(visible: visible, keepInView: keepInView || control is MpDisclosureRow, child: SizedBox(width: double.infinity, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final child in details) ...[const SizedBox(height: MpSpace.s2), child]],
      ))),
    ],
  );

  Widget _lockedField(BuildContext context, String value, {double width = 100}) {
    final t = MpTheme.of(context);
    return Container(
      width: width,
      height: t.height(MpHeight.control),
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: t.c.bgPanel,
        border: Border.all(color: t.c.strokeSubtle),
        borderRadius: BorderRadius.circular(MpRadius.control),
      ),
      child: Text(value, style: t.body.copyWith(color: t.c.text3)),
    );
  }

  Widget _audio(BuildContext context, SetupInfo info, Settings st, List<Widget> common) {
    final s = S.of(context);
    final a = st.audio;
    final off = _locked;
    // PlayTestTone uses the booth's confirmed audio settings, not the form.
    void input(String field, bool valid) {
      if (valid ? _invalidAudio.remove(field) : _invalidAudio.add(field)) setState(() => _note = null);
    }
    Future<void> edit(void Function(AudioSettings) e) async {
      setState(() { _audioWrites++; _note = null; });
      try {
        await _change((x) => e(x.audio), guarded: true);
      } finally {
        if (mounted) {
          setState(() {
            _audioWrites--;
            if (_shown.audio.output.isEmpty) _invalidAudio.clear();
          });
        }
      }
    }
    bool canTest() => !_onAir && _draft == null && _audioWrites == 0 && _invalidAudio.isEmpty;
    final device = deviceFor(info.audioDevices, a.output);
    // An open output may not be in the last device scan.
    final current = setup.show.audio.value;
    final playing = a.output.isNotEmpty && current.device == a.output && current.deviceOk;
    final values = <(String, String)>[
      if (!macDesktop || a.output == 'default') ('default', s.setDeviceDefault),
      ...deviceChoices(info.audioDevices),
      if (a.output.isNotEmpty && a.output != 'default' && device == null) (a.output, playing ? a.output : s.setDeviceGone(a.output)),
      ('', s.setDeviceNone),
    ];
    final selectedDevice = a.output == 'default'
        ? info.audioDevices.where((d) => d.isDefault).firstOrNull
        : device;
    return SheetPage(
      title: s.audio,
      children: [
        ...common,
        _withDetails(FieldRow(
          label: s.setDevice,
          child: ChoiceMenu<String>(
            label: s.setDevice,
            values: values,
            selected: device == null ? a.output : deviceKey(device),
            onSelect: off ? null : (v) => edit((x) => chooseDevice(x, info.audioDevices, v)),
          ),
        ), visible: a.output.isNotEmpty, details: [
          audioChannelField(context, selectedDevice?.channels ?? 2, a.channels.join(','),
            onSelect: off ? null : (pair) => edit((x) => x.channels..clear()..addAll(pair))),
          FieldRow(
            label: s.setGain,
            child: off ? _lockedField(context, _num(a.gainDb), width: 100) : CommitField(
                value: _num(a.gainDb),
                name: s.setGain,
                width: 100,
                check: numberIn(context, -60, 12),
                onEditing: (_, valid) => input('gain', valid),
                onCommit: (v) => edit((x) => x.gainDb = parseNumber(v)),
            ),
          ),
          FieldRow(
            label: s.setDelay,
            child: off ? _lockedField(context, _num(a.delayMs), width: 100) : CommitField(
                value: _num(a.delayMs),
                name: s.setDelay,
                width: 100,
                check: numberIn(context, 0, 2000),
                onEditing: (_, valid) => input('delay', valid),
                onCommit: (v) => edit((x) => x.delayMs = parseNumber(v)),
            ),
          ),
          if (selectedDevice != null || playing) Row(
            children: [
              MpButton(
                tooltip: s.setTestToneTip,
                label: s.setTestTone,
                icon: MpIcons.play,
                busy: _testing,
                onPressed: !canTest() ? null : () async {
                  if (_testing || !canTest()) return;
                  setState(() { _testing = true; _note = null; });
                  final ok = await setup.testTone();
                  if (!mounted) return;
                  setState(() {
                    _testing = false;
                    if (ok && _section == 'audio' && _shown.audio == a) _note = s.setTonePlayed;
                  });
                },
              ),
              const SizedBox(width: MpSpace.s2),
              Flexible(child: Para(_onAir ? s.setAfterLive : _audioWrites > 0 ? s.frCheckSaving : s.setTestToneHint, hint: true)),
            ],
          ),
          if (_note case final n?) Semantics(liveRegion: true, child: Notice(n, icon: MpIcons.check)),
        ]),
        Container(height: 1, color: MpTheme.of(context).c.strokeSubtle),
        _withDetails(ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: MpSwitch(value: a.ndi, label: s.setNdiAudio, onChanged: off ? null : (v) => edit((x) => x.ndi = v)),
        ), visible: a.ndi, details: [Para(s.setNdiAudioHint, hint: true)]),
        const NdiNotice(),
      ],
    );
  }

  bool get _tokenPage => _section == 'remote' || _section == 'localApi';

  Widget _remote(BuildContext context, SetupInfo info, Settings st, List<Widget> common) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final listen = st.api.listen;
    final port = listen.contains(':') ? listen.substring(listen.lastIndexOf(':') + 1) : '4710';
    final network = networkListen(listen);
    final tokenAvailable = network && networkListen(setup.settings.api.listen);
    final token = st.api.token;
    return SheetPage(
      title: s.boothLocalApi,
      children: [
        ...common,
        Para(s.setRemoteBody),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Segmented<bool>(
            values: [(false, s.setThisComputer), (true, s.setNetwork)],
            selected: network,
            onSelect: _locked ? null : (v) {
              if (v == network) return;
              setState(() { _tokenShown = false; _note = null; });
              _change((x) => x.api.listen = '${v ? '0.0.0.0' : '127.0.0.1'}:$port', guarded: true);
            },
          ),
        ),
        // where it listens now (the port the core chose, when the setting says 0)
        FieldRow(label: s.setAddress, labelWidth: 128, child: Text(info.listening.isEmpty ? listen : info.listening, style: t.body.copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
        if (tokenAvailable) ...[
          ApiTokenRow(
            token: token, shown: _tokenShown,
            toggle: () => setState(() => _tokenShown = !_tokenShown),
            onCopied: () => setState(() => _note = s.setCopied),
          ),
          if (_note case final n?) Semantics(liveRegion: true, child: Notice(n, icon: MpIcons.check)),
          Container(height: 1, color: t.c.strokeSubtle),
          Row(children: [
            Expanded(child: Para(_onAir ? s.setAfterLive : s.setNewTokenHint, hint: true)),
            const SizedBox(width: MpSpace.s2),
            MpButton(
              tooltip: s.setNewTokenTip, label: s.setNewToken,
              kind: ButtonKind.quiet, destructive: true,
              onPressed: _onAir ? null : () async {
                final replace = await confirm(Overlay.of(context), title: s.setTokenTitle,
                  body: s.setNewTokenHint, keep: s.helpCancel, act: s.setNewToken, destructive: true);
                if (!mounted || !replace || _onAir || !networkListen(setup.settings.api.listen)) return;
                if (await setup.newToken(ifLive: s.setAfterLive) && mounted && _tokenPage) setState(() => _note = s.setTokenMade);
              },
            ),
          ]),
        ],
      ],
    );
  }

  Widget _studio(BuildContext context, StudioSettings studio, List<Widget> common) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    Widget field(String name, String value, String hint, String? Function(String) check,
        void Function(StudioSettings, String) save) => FieldRow(
      label: name,
      child: _locked
          ? Text(value.isEmpty ? '–' : value, style: t.body)
          : CommitField(value: value, name: name, hint: hint, check: check,
              onCommit: (v) => _change((x) => save(x.studio, v), guarded: true)),
    );
    return SheetPage(title: s.setStudio, children: [
      ...common,
      Para(s.setStudioLead),

      field(s.setStudioVmix, studio.vmixUrl, 'http://127.0.0.1:8088/api', (v) {
        if (v.isEmpty) return null;
        final url = Uri.tryParse(v);
        return url == null || !v.startsWith('http://') || url.host.isEmpty || url.userInfo.isNotEmpty ||
            url.hasQuery || url.hasFragment || RegExp(r'\s').hasMatch(v) || url.port < 1 || url.port > 65535
            ? s.setStudioVmixError : null;
      }, (x, v) => x.vmixUrl = v),

      _withDetails(field(s.setStudioObs, studio.obsHost, '127.0.0.1',
          (v) => RegExp(r'[^a-zA-Z0-9._-]').hasMatch(v) ? s.setStudioObsError : null,
          (x, v) => x.obsHost = v), visible: studio.obsHost.trim().isNotEmpty, details: [
        field(s.setStudioPort, studio.obsPort == 0 ? '4455' : '${studio.obsPort}', '4455',
            (v) => int.tryParse(v, radix: 10) == null ? s.setRange('1', '65535') : numberIn(context, 1, 65535)(v),
            (x, v) => x.obsPort = int.parse(v)),
        Para(macDesktop ? s.setStudioPasswordMac : s.setStudioPassword, hint: true),
      ]),
    ]);
  }

  Widget _auto(BuildContext context, SetupInfo info, Settings st, List<Widget> common) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final lib = setup.show.lib.value;
    final auto = st.hasAuto() ? st.auto : AutoSettings(on: true);
    String? chosen(ContentKind k, String screen) =>
        auto.choices.where((c) => c.kind == k && c.screenId == screen).firstOrNull?.name;
    String? learned(ContentKind k, String screen) =>
        info.autoLearned.where((c) => c.kind == k && c.screenId == screen).firstOrNull?.name;
    void choose(ContentKind k, String screen, String? name) => _change((x) {
      final a = x.hasAuto() ? x.auto : (x.auto = AutoSettings(on: true));
      a.choices.removeWhere((c) => c.kind == k && c.screenId == screen);
      if (name != null) a.choices.add(KindChoice(kind: k, screenId: screen, name: name));
    });
    final kinds = [
      (ContentKind.CONTENT_KIND_FULL_PICTURE, s.kindFullPicture),
      (ContentKind.CONTENT_KIND_LYRICS, s.kindLyrics),
      (ContentKind.CONTENT_KIND_SCRIPTURE, s.kindScripture),
      (ContentKind.CONTENT_KIND_PRESENTATION, s.kindPresentation),
    ];
    Widget menu(ContentKind k, String screen, List<String> names) {
      final l = learned(k, screen);
      return ChoiceMenu<String>(
        label: kinds.firstWhere((x) => x.$1 == k).$2,
        values: [('', l == null ? s.setAutoNone : s.setAutoFromLibrary(l)), for (final n in names) (n, n)],
        selected: chosen(k, screen) ?? '',
        onSelect: (v) => choose(k, screen, v.isEmpty ? null : v),
      );
    }

    return SheetPage(
      title: s.setAutoLooks,
      children: [
        ...common,
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: MpSwitch(value: auto.on, label: s.setAutoOn, onChanged: (v) => _change((x) => (x.hasAuto() ? x.auto : (x.auto = AutoSettings())).on = v)),
        ),
        _withDetails(Para(s.setAutoBody, hint: true), visible: auto.on, details: [
          const SizedBox(height: MpSpace.s1),
          Text(s.look, style: t.label),
          for (final (k, name) in kinds) FieldRow(label: name, child: menu(k, '', lib.looks)),
          for (final screen in lib.screens.where((x) => x.stage)) ...[
            const SizedBox(height: MpSpace.s2),
            Text(screenLabel(s, screen.name), style: t.label),
            // the stage layout for pictures is the owner's open choice (Full or Slide at the church): a
            // segmented control puts every layout side by side
            Text(s.setAutoPictures(screenLabel(s, screen.name)), style: t.bodyStrong),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: lib.stageLayouts.length <= 5
                  ? Segmented<String>(
                      values: [for (final n in lib.stageLayouts) (n, n)],
                      selected: chosen(ContentKind.CONTENT_KIND_FULL_PICTURE, screen.id) ?? learned(ContentKind.CONTENT_KIND_FULL_PICTURE, screen.id),
                      onSelect: (v) => choose(ContentKind.CONTENT_KIND_FULL_PICTURE, screen.id, v),
                    )
                  : menu(ContentKind.CONTENT_KIND_FULL_PICTURE, screen.id, lib.stageLayouts),
            ),
            Para(s.setAutoPicturesHint(screenLabel(s, screen.name)), hint: true),
            for (final (k, name) in kinds.skip(1)) FieldRow(label: name, child: menu(k, screen.id, lib.stageLayouts)),
          ],
        ]),
      ],
    );
  }

  Widget _updates(BuildContext context, SetupInfo info, Settings st, List<Widget> common) {
    final s = S.of(context);
    final version = textAt(info, updateTag, 1), err = textAt(info, updateTag, 4);
    final t = MpTheme.of(context);
    final checking = setup.show.updateChecking.value ?? info.update.checking;
    final ready = setup.show.updateChecking.value == null ? textAt(info, updateTag, 2) : setup.show.updateReady.value;
    return SheetPage(
      title: s.setUpdates,
      children: [
        ...common,
        if (ready.isNotEmpty || checking || err.isNotEmpty || info.update.checkedMs > 0)
          Semantics(liveRegion: true, child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: ready.isNotEmpty
                  ? MpIcon(MpIcons.download, color: t.c.text1)
                  : checking ? MpIcon(MpIcons.clock, color: t.c.text2)
                  : err.isNotEmpty ? MpIcon(MpIcons.warn, color: t.c.warn)
                  : MpIcon(MpIcons.check, color: t.c.text2)),
              const SizedBox(width: MpSpace.s1),
              Expanded(child: checking && ready.isEmpty
                  ? Watch([setup.show.updatePercent], (_) => Text(updateStatus(s, setup.show.updatePercent.value),
                      style: t.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()])))
                  : Text(ready.isNotEmpty ? s.setUpdateReady(ready) : err.isNotEmpty ? s.setUpdateError(err) : s.setUpToDate,
                      style: t.bodyStrong)),
            ],
          )),
        Wrap(spacing: MpSpace.s3, runSpacing: MpSpace.s0, children: [
          if (version.isNotEmpty) Text(s.setVersion(version), style: t.body),
          if (!checking && info.update.checkedMs > 0)
            Text(s.setCheckedAt(_whenMs(info.update.checkedMs.toInt())), style: t.body.copyWith(color: t.c.text3)),
        ]),
        SiteLine(text: s.setLicense, link: 'github.com/blackshrub/myPresenter', label: s.setSourceCode,
          address: 'https://github.com/blackshrub/myPresenter', style: t.body),
        if (ready.isNotEmpty)
          MpButton(tooltip: s.restartToUpdateTip, label: s.restartToUpdate, wrapLabel: true,
            kind: _onAir ? ButtonKind.standard : ButtonKind.primary, onPressed: () => restartToUpdate(context, setup.show))
        else
          MpButton(tooltip: s.setCheckUpdatesTip, label: s.setCheckUpdates, busy: checking,
            onPressed: checking ? null : setup.checkUpdates),
        if (version.isNotEmpty) Para(s.setAutoUpdate, hint: true),
        // Public releases are stable only. Older installations can still
        // leave a test channel without editing the settings file.
        if (version.isNotEmpty && st.hasUpdate() && st.update.channel != 'stable' &&
            (st.update.channel.isNotEmpty || version.contains('-')))
          FieldRow(label: s.setUpdateChannel, child: ChoiceMenu<String>(
            label: s.setUpdateChannel,
            values: [('', s.setInstalledChannel), ('stable', s.setStable)],
            selected: st.update.channel.isEmpty ? '' : null,
            placeholder: st.update.channel,
            onSelect: checking ? null : (v) {
              if (v != st.update.channel) _change((x) => x.update.channel = v);
            },
          )),
      ],
    );
  }
}

/// A backup's time, day first as in Indonesia, the time as the church writes it (copy.md: 09.41).
String _when(BackupFile backup) => _whenMs(backup.timeMs.toInt());

String _whenMs(int ms) {
  final when = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${operatorDate(when)} · ${DateFormat('HH.mm.ss').format(when)}';
}

class _MacStartup extends StatefulWidget {
  const _MacStartup();

  @override
  State<_MacStartup> createState() => _MacStartupState();
}

class _MacStartupState extends State<_MacStartup> with WidgetsBindingObserver {
  String? _status;
  bool _busy = false, _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh([bool? enabled]) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      _status = await loginStatus(enabled);
      _failed = false;
    } on MissingPluginException {
      _status = null;
    } on PlatformException {
      _failed = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_failed || _status == 'approval') {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Notice(_failed ? s.setStartupError : s.setStartupApprove),
        MpButton(tooltip: s.moveLoginTip, label: s.moveLoginItems, onPressed: openLoginItems),
      ]);
    }
    if (_status == null) return const SizedBox.shrink();
    return MpSwitch(value: _status == 'enabled', label: s.setStartup, minHeight: 36, labelLines: 3,
      onChanged: _busy ? null : _refresh);
  }
}

bool networkListen(String listen) {
  final host = Uri.tryParse('ws://$listen')?.host.toLowerCase() ?? '';
  return host.isNotEmpty && host != 'localhost' && host != '::1' &&
      !host.startsWith('127.') && !host.startsWith('::ffff:127.');
}

String _num(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);


String deviceKey(AudioDeviceInfo device) => device.id.isEmpty ? device.name : device.id;

/// Store the device ID. If two interfaces have the same name, show their
/// distinguishing ID suffix as well. The list order can change at hot plug.
Iterable<(String, String)> deviceChoices(List<AudioDeviceInfo> devices) sync* {
  for (final d in devices) {
    final others = devices.where((other) => other.name == d.name && other.id != d.id);
    var length = 6;
    while (length < d.id.length && others.any((other) => other.id.endsWith(d.id.substring(d.id.length - length)))) {
      length++;
    }
    final short = d.id.length <= length ? d.id : d.id.substring(d.id.length - length);
    yield (deviceKey(d), others.isEmpty ? d.name : '${d.name} · $short');
  }
}

/// Older settings can contain a name instead of a unique device ID.
AudioDeviceInfo? deviceFor(List<AudioDeviceInfo> devices, String output) {
  if (output.isEmpty || output == 'default') return null;
  final exact = devices.where((d) => d.id == output).firstOrNull;
  if (exact != null) return exact;
  // Do not substitute an unrelated display name for a disconnected ID.
  if (output.startsWith('{') || macDesktop && output.contains(':')) return null;
  final o = output.toLowerCase();
  final matches = devices.where((d) => macDesktop ? d.name.toLowerCase() == o : d.name.toLowerCase().contains(o));
  return matches.length == 1 ? matches.single : null;
}

/// Keep a saved route even when the last device scan did not report it.
Widget audioChannelField(BuildContext context, int channels, String selected, {required ValueChanged<List<int>>? onSelect}) {
  final label = S.of(context).setChannels;
  final pairs = {
    if (channels == 1) '1',
    for (var c = 1; c + 1 <= channels.clamp(1, 64); c += 2) '$c,${c + 1}',
    if (selected.isNotEmpty) selected,
  };
  if (pairs.length == 1 && pairs.single == selected) {
    final t = MpTheme.of(context);
    return MergeSemantics(child: FieldRow(label: label, child: Container(
      height: t.height(MpHeight.control), alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1),
      child: Text(selected.replaceAll(',', '–'), style: t.body),
    )));
  }
  return FieldRow(label: label, child: ChoiceMenu<String>(
    label: label, selected: selected, width: 120,
    values: [for (final p in pairs) (p, p.replaceAll(',', '–'))],
    onSelect: onSelect == null ? null : (v) => onSelect(v.split(',').map(int.parse).toList()),
  ));
}

void chooseDevice(AudioSettings audio, List<AudioDeviceInfo> devices, String output) {
  final changed = output != audio.output;
  audio.output = output;
  if (output.isEmpty) return;
  final device = output == 'default' ? devices.where((d) => d.isDefault).firstOrNull : deviceFor(devices, output);
  final count = device?.channels ?? 2;
  if (audio.channels.isEmpty || audio.channels.any((c) => c < 1 || c > count) ||
      changed && count > 1 && audio.channels.length == 1) {
    audio.channels
      ..clear()
      ..addAll(count == 1 ? [1] : [1, 2]);
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.name, required this.icon, required this.current, this.external = false, this.open, required this.onPressed});
  final String name;
  final MpIcons icon;
  final bool current, external;
  /// Whether this row shows the rows after it. Null: it is a page.
  final bool? open;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    // Below the sheet's normal height, fit all ten pages, including Updates.
    final short = MediaQuery.sizeOf(context).height < 616;
    return Semantics(expanded: open, child: Pressable(
      onPressed: onPressed,
      selected: current,
      semanticLabel: name,
      builder: (context, st) => FocusRing(
        show: st.focused,
        child: AnimatedContainer(
          duration: st.pressed ? Duration.zero : t.dur(MpMotion.durPress),
          constraints: BoxConstraints(minHeight: t.height(short ? MpHeight.control : MpHeight.row)),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
          margin: const EdgeInsets.only(bottom: MpSpace.sMinus1),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: st.pressed ? t.c.bgControlPress : current ? t.c.select : st.hovered ? t.c.bgRaised : null,
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          child: Row(children: [
            MpIcon(icon, color: current ? t.c.text1 : t.c.text3),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(name, semanticsLabel: '', style: current ? t.bodyStrong : t.body)),
            if (external) MpIcon(MpIcons.arrowRight, color: t.c.text2),
            if (open case final open?) MpDisclosureIcon(open: open, vertical: true, color: t.c.text2),
          ]),
        ),
      ),
    ));
  }
}
