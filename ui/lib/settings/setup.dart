import 'dart:async';
import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:protobuf/protobuf.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../state/show.dart';
import '../state/slides.dart' as slides;

bool legacyBroadcastPreset(String name) => name == 'Tanpa Siaran' || name == 'Not Show Broadcast';

/// The booth keeps working if the operator closes Settings to run a cue.
class LibraryChange {
  const LibraryChange(this.backup, {this.count, this.error});
  final String? backup;
  final int? count;
  final CoreError? error;
  bool get busy => count == null && error == null;
}

/// Songs from other programs, on their way into the library.
class SongImport {
  const SongImport(this.before, {this.all = 0, this.report, this.error});
  /// How many the library had. The booth adds the songs in parts, so the difference is the progress.
  final int before;
  /// How many songs the other program has; 0 when the files were chosen by hand.
  final int all;
  final ImportReport? report;
  final CoreError? error;
  bool get busy => report == null && error == null;
}

/// This computer as the core reports it (GetSetup) and the requests that change it: Settings, the
/// first run and Screens share one copy. Only clients on the core's own computer may change it.
class SetupController {
  SetupController(this.show) {
    show.ready.addListener(load);
    show.updateReady.addListener(_updateChanged);
    show.updateChecking.addListener(_checkChanged);
    show.librarySession.addListener(_restarted);
    show.core.link.addListener(_relinked);
    show.displayVersion.addListener(_refreshPresets);
    load(); // the snapshot may have come before this controller
  }

  final ShowController show;
  Core get core => show.core;

  // Browser operators can edit layouts and monitor outputs, but the booth
  // alone receives GetSetup and can change physical destinations.
  bool get canConfigureDevices => !kIsWeb;

  /// Null until the core answered GetSetup (also in tests with a fake core).
  final info = ValueNotifier<SetupInfo?>(null);
  final looks = ValueNotifier<LookList?>(null);
  final presetsUnavailable = ValueNotifier<bool>(false);
  int _presetRequest = 0;
  Future<void>? _loadingLooks;
  int _usageRequest = 0;
  int _displayRequest = 0;
  int _setupRead = 0;
  String? _presetError;

  // Display choices come from the booth, including learned rules and settings
  // overrides. Older native booths expose these separately through GetSetup.
  AutoSettings? get displayRules {
    final list = looks.value;
    return list != null && list.hasEffectiveAuto() ? list.effectiveAuto : null;
  }

  bool get automaticDisplay => displayRules?.on ??
      (info.value?.settings.hasAuto() != true || info.value!.settings.auto.on);

  String? displayFor(ContentKind kind, {String screen = ''}) {
    if (!automaticDisplay) return null;
    String? match(Iterable<KindChoice>? choices, ContentKind type) =>
        choices?.where((v) => v.kind == type && v.screenId == screen).firstOrNull?.name;
    final effective = displayRules;
    String? choice(ContentKind type) => effective != null ? match(effective.choices, type)
        : match(info.value?.settings.auto.choices, type) ?? match(info.value?.autoLearned, type);
    // AutoRules.look uses the full-picture preset for decks without a rule.
    return choice(kind) ?? (screen.isEmpty && kind == ContentKind.CONTENT_KIND_PRESENTATION
        ? choice(ContentKind.CONTENT_KIND_FULL_PICTURE) : null);
  }

  /// Live's display cards, palette, and keyboard share this order. The active legacy look is
  /// reported by telemetry and does not take a shortcut away from a display preset.
  List<String> get livePresets {
    final available = looks.value?.looks.where((look) => !look.archived).map((look) => look.name).toSet();
    return [
      for (final name in show.lib.value.looks)
        if ((available == null || available.contains(name)) &&
            (core.protocolMinor < 14 || !legacyBroadcastPreset(name))) name,
    ];
  }

  /// What the last request said when the core refused it or did not answer; cleared by the next one.
  final error = ValueNotifier<String?>(null);

  /// The first-run setup is open (a new computer, or "Set up this computer again").
  final firstRun = ValueNotifier<bool>(false);

  /// Opens a page of Settings, for a window that lies over the workspace. Set by the workspace.
  void Function(String page)? openSettings;

  var _offered = false;
  Timer? _updatePoll;
  int _pollSeconds = 2;
  String? _coreLanguage;

  /// The operator's language, once the core reported it: the app follows it.
  final language = ValueNotifier<String?>(null);
  final appearance = ValueNotifier((percent: 100, contrast: false, reduce: false));

  void _relinked() {
    if (core.link.value == Link.ok && show.ready.value) load();
  }

  // A current booth reports check transitions. Do not scan devices and
  // backups on every transfer step. Older booths still use the timer below.
  void _checkChanged() {
    if (show.updateChecking.value == null) return;
    _updatePoll?.cancel();
    if (show.updateChecking.value == false && info.value != null) unawaited(load());
  }

  void _updateChanged() {
    if (show.updateChecking.value == true) return;
    final current = info.value?.update;
    if (current == null || current.ready == show.updateReady.value) return;
    _updatePoll?.cancel();
    unawaited(load());
  }

  void _restarted() {
    _updatePoll?.cancel();
    _pollSeconds = 2;
    // A new process can reuse device and preset IDs with different files.
    // Drop the previous choices before waiting for the new booth's reply.
    _setupRead++;
    _displayRequest++;
    if (_presetRequest != 0) _presetRequest++;
    _loadingLooks = null;
    if (_usageRequest != 0) _usageRequest++;
    info.value = null;
    looks.value = null;
    usage.value = null;
    presetsUnavailable.value = false;
    _presetError = null;
    error.value = null;
    if (firstRun.value) {
      firstRun.value = false;
      _offered = false;
    }
  }

  void _refreshPresets() {
    if (core.protocolMinor >= 14 && (_presetRequest != 0 || looks.value != null)) unawaited(loadLooks());
    // A restored library can change fonts, masks and slide counts in the
    // same process. Only request the scan after an editor has used it.
    if (_usageRequest != 0) unawaited(loadUsage());
  }

  Settings get settings => info.value?.settings ?? Settings();
  bool get jumpLetters => !(info.value?.settings.hasOperator() ?? false) || settings.operator.jumpLetters;
  bool get modeTab => !kIsWeb && (!settings.operator.hasCtrlTab() || settings.operator.ctrlTab);

  Future<void> load() async {
    if (!canConfigureDevices || !show.ready.value) return;
    final read = ++_setupRead;
    try {
      final r = await core.request(Request(getSetup: GetSetup()));
      if (read != _setupRead || !r.hasSetup()) return;
      acceptSettings(r.setup);
      // offered once per run: an operator who closed it is not asked again at every reconnect
      if (r.setup.settings.firstRun && !_offered) {
        _offered = true;
        firstRun.value = true;
      }
    } on CoreError catch (e) {
      if (read == _setupRead) error.value = e.message;
    }
  }

  /// A projector came back or disappeared. Refresh the list on the booth
  /// only. A late read must never replace an operator's newer settings.
  Future<void> refreshDisplays() async {
    if (!canConfigureDevices || !show.ready.value || info.value == null) return;
    final request = ++_displayRequest;
    try {
      final r = await core.request(Request(getSetup: GetSetup()));
      final current = info.value;
      if (request != _displayRequest || !r.hasSetup() || current == null ||
          listEquals(current.displays, r.setup.displays) && listEquals(current.sdiCards, r.setup.sdiCards)) {
        return;
      }
      final updated = current.deepCopy();
      updated.displays
        ..clear()
        ..addAll(r.setup.displays);
      updated.sdiCards
        ..clear()
        ..addAll(r.setup.sdiCards);
      info.value = updated;
    } on CoreError {
      // The next local setup read can recover. The renderer remains authoritative.
    }
  }

  /// Settings and approved Help changes share the core's confirmed state.
  /// GetSetup can return later because it enumerates devices on a worker.
  void acceptSettings(SetupInfo i) {
    _setupRead++;
    _displayRequest++;
    // Telemetry signals a ready download. Back off on slower checks because
    // GetSetup also scans the booth's devices. Refresh a failed check after
    // the worker's next scheduled attempt so the warning can clear.
    _updatePoll?.cancel();
    final update = i.update;
    if (!update.checking) _pollSeconds = 2;
    if (show.updateChecking.value == null &&
        (update.checking || (update.version.isNotEmpty && update.error.isNotEmpty))) {
      final delay = update.checking ? Duration(seconds: _pollSeconds) : const Duration(minutes: 10);
      _updatePoll = Timer(delay, () {
        if (core.link.value == Link.ok) unawaited(load());
      });
      if (update.checking && _pollSeconds < 16) _pollSeconds *= 2;
    }
    info.value = i;
    error.value = null;
    if (i.settings.hasOperator()) {
      final o = i.settings.operator;
      show.clickCues = o.clickCues;
      slides.jumpLettersOn = o.jumpLetters;
      appearance.value = (
        percent: switch (o.textPercent) { 115 || 130 => o.textPercent, _ => 100 },
        contrast: o.highContrast,
        reduce: o.reduceMotion,
      );
      // only a change on the core moves the app: a late answer must not undo the wizard's pick
      if (o.language.isNotEmpty && o.language != _coreLanguage) language.value = _coreLanguage = o.language;
    }
  }

  /// Apply the requested fields to the last confirmed settings, including
  /// fields this copy of the app does not know. An idle-only edit can wait
  /// behind another save, so check Live again just before sending it.
  Future<bool> save(void Function(Settings) edit, {String? ifLive}) => _setup(() {
    final next = settings.deepCopy();
    edit(next);
    return Request(setSettings: SetSettings(settings: next));
  }, ifLive: ifLive);

  Future<bool> newToken({required String ifLive}) => _setup(() => Request(newToken: NewToken()), ifLive: ifLive);

  Future<bool> _setup(Request Function() build, {required String? ifLive}) async {
    final session = show.librarySession.value;
    try {
      return await show.writeSettings(() async {
        if (info.value == null) return false;
        if (ifLive != null && serviceOn(show.air.value)) {
          throw CoreError(ErrorCode.ERROR_CODE_REJECTED, ifLive);
        }
        final a = await core.request(build());
        if (session != show.librarySession.value || !a.hasSetup()) return false;
        acceptSettings(a.setup);
        return true;
      });
    } on CoreError catch (e) {
      if (session != show.librarySession.value) return false;
      error.value = e.message;
      return false;
    }
  }

  /// A request answered with Done; false (and [error] set) when refused or not answered.
  Future<bool> done(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    try {
      await core.request(r, timeout: timeout);
      error.value = null;
      return true;
    } on CoreError catch (e) {
      error.value = e.message;
      return false;
    }
  }

  Future<bool> testTone() => done(Request(playTestTone: PlayTestTone()));

  /// "Check for updates": the core looks now, on any day; GetSetup shows the check until it ends.
  Future<void> checkUpdates() async {
    if (!await done(Request(checkForUpdates: CheckForUpdates()))) return;
    await load();
  }

  /// Never run by itself: only the operator's click (it would cover an output).
  Future<bool> identify() => done(Request(identifyDisplays: IdentifyDisplays()));

  final libraryChange = ValueNotifier<LibraryChange?>(null);

  Future<ImportReport> importProPresenter([String folder = '']) =>
      _replaceLibrary(Request(importPropresenter: ImportProPresenter(folder: folder)));

  Future<ImportReport> restoreBackup(String path) =>
      _replaceLibrary(Request(restoreBackup: RestoreBackup(path: path)));

  /// The church library copy for testers from the update feed, as this computer's library.
  Future<ImportReport> openTestLibrary() =>
      _replaceLibrary(Request(restoreBackup: RestoreBackup(testLibrary: true)));

  Future<ImportReport> _replaceLibrary(Request request) async {
    if (libraryChange.value?.busy == true) {
      throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'A library change is already in progress.');
    }
    final path = request.hasRestoreBackup() ? request.restoreBackup.path : null;
    // The setup wizard has its own results page, including for the test library.
    final inWizard = firstRun.value;
    libraryChange.value = LibraryChange(path);
    try {
      final r = await core.request(request, timeout: const Duration(minutes: 10));
      if (!r.hasImportReport()) {
        throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'The booth did not confirm the library change.');
      }
      libraryChange.value = inWizard ? null : LibraryChange(path, count: r.importReport.presentations);
      unawaited(load());
      return r.importReport;
    } on CoreError catch (e) {
      libraryChange.value = inWizard ? null : LibraryChange(path, error: e);
      rethrow;
    }
  }

  /// Files of other programs are on the booth computer, so only its own app can import them.
  bool get canImport => canConfigureDevices && core.protocolMinor >= 87;

  /// The import goes on when its window closes, and the window shows it again.
  final songImport = ValueNotifier<SongImport?>(null);

  Future<List<SongSource>> songSources() async =>
      (await core.request(Request(importSongs: ImportSongs()))).importReport.sources;

  Future<void> importSongs(List<String> paths, {int all = 0}) async {
    if (paths.isEmpty || songImport.value?.busy == true) return;
    final before = show.lib.value.presentations.length;
    songImport.value = SongImport(before, all: all);
    try {
      final r = await core.request(Request(importSongs: ImportSongs(paths: paths)), timeout: const Duration(minutes: 30));
      songImport.value = SongImport(before, report: r.importReport);
      unawaited(load()); // the backup that the booth made
    } on CoreError catch (e) {
      songImport.value = SongImport(before, error: e);
    }
  }

  /// What a Bible file holds. Nothing is saved.
  Future<BibleInfo> readBible(String path) async =>
      (await core.request(Request(importBible: ImportBible(path: path)), timeout: const Duration(minutes: 2))).bibles.bibles.first;

  Future<void> addBible(String path, BibleInfo info) async {
    final r = await core.request(Request(importBible: ImportBible(path: path, info: info)), timeout: const Duration(minutes: 2));
    show.haveBibles(r.bibles.bibles);
  }

  Future<void> removeBible(String abbreviation) async {
    final r = await core.request(Request(importBible: ImportBible(remove: abbreviation)));
    show.haveBibles(r.bibles.bibles);
  }

  /// Live and Edit share the initial fetch. Leave a failed fetch visible
  /// until the operator retries or the booth reconnects.
  Future<void> ensureLooks({bool reconnect = false}) async {
    if (looks.value != null || (presetsUnavailable.value && !reconnect)) return;
    await (_loadingLooks ?? loadLooks());
  }

  Future<void> loadLooks() {
    final request = ++_presetRequest;
    return _loadingLooks = _readLooks(request).whenComplete(() {
      if (request == _presetRequest) _loadingLooks = null;
    });
  }

  Future<void> _readLooks(int request) async {
    try {
      final r = await core.request(Request(getLooks: GetLooks()));
      if (request != _presetRequest || !r.hasLooks()) return;
      looks.value = r.looks;
      if (_presetError != null && error.value == _presetError) error.value = null;
      _presetError = null;
      presetsUnavailable.value = false;
    } on CoreError catch (e) {
      if (request != _presetRequest) return;
      presetsUnavailable.value = true;
      _presetError = e.message;
      error.value = e.message;
    }
  }

  /// Where each look and stage layout applies, the fonts the library names and the LED masks
  /// (GetUsage, counted by the core on a thread of its own); null until asked.
  final usage = ValueNotifier<Usage?>(null);

  Future<void> loadUsage() async {
    final request = ++_usageRequest;
    try {
      final r = await core.request(Request(getUsage: GetUsage()), timeout: const Duration(seconds: 30));
      if (request == _usageRequest && r.hasUsage()) usage.value = r.usage;
    } on CoreError catch (e) {
      if (request == _usageRequest) error.value = e.message;
    }
  }

  void dispose() {
    _updatePoll?.cancel();
    _setupRead++;
    _displayRequest++;
    _presetRequest++;
    _usageRequest++;
    show.ready.removeListener(load);
    show.updateReady.removeListener(_updateChanged);
    show.updateChecking.removeListener(_checkChanged);
    show.librarySession.removeListener(_restarted);
    show.core.link.removeListener(_relinked);
    show.displayVersion.removeListener(_refreshPresets);
  }
}

/// Preserve service locks through Clear all, until the operator ends Live.
/// A blank standby frame before the first cue does not start a service.
bool serviceOn(Air a) => a.serviceActive;

// Parts of the setup API other branches add. Each is read by its field number, so a slot lights up as
// soon as the core sends the field, whether or not this copy of the generated code knows it yet.

/// Installer branch: SetupInfo.update (UpdateState: 1 version, 2 ready, 4 error) and
/// Settings.start_at_sign_in.
const updateTag = 20, startAtSignInTag = 21;

bool reports(GeneratedMessage m, int tag) =>
    m.info_.fieldInfo.containsKey(tag) ? m.hasField(tag) : m.unknownFields.hasField(tag);

/// A bool field by number (false when absent).
bool flagAt(GeneratedMessage m, int tag) {
  if (m.info_.fieldInfo.containsKey(tag)) return m.hasField(tag) && m.getField(tag) == true;
  final v = m.unknownFields.getField(tag)?.varints;
  return v != null && v.isNotEmpty && v.last != Int64.ZERO;
}

void setFlagAt(GeneratedMessage m, int tag, bool on) {
  if (m.info_.fieldInfo.containsKey(tag)) return m.setField(tag, on);
  m.unknownFields.clearField(tag);
  if (on) m.unknownFields.mergeVarintField(tag, Int64.ONE);
}

/// A string inside a message field, by numbers ([updateTag], 1 is the version); empty when absent.
String textAt(GeneratedMessage m, int tag, int inner) {
  if (m.info_.fieldInfo.containsKey(tag)) {
    final v = m.hasField(tag) ? m.getField(tag) : null;
    return v is GeneratedMessage && v.hasField(inner) ? '${v.getField(inner)}' : '';
  }
  final bytes = m.unknownFields.getField(tag)?.lengthDelimited;
  if (bytes == null || bytes.isEmpty) return '';
  final set = UnknownFieldSet()..mergeFromCodedBufferReader(CodedBufferReader(bytes.last));
  final s = set.getField(inner)?.lengthDelimited;
  return s == null || s.isEmpty ? '' : utf8.decode(s.last);
}
