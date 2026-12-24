import 'dart:async';

import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../edit/lyric_languages.dart' show lyricLanguageName;
import '../l10n/strings.dart';
import '../platform/backup.dart';
import '../platform/windows.dart' show pickAnyFiles;
import '../state/show.dart' show Note, StatusNote;
import 'fields.dart';
import 'setup.dart';

/// The file window of this computer. Tests choose without it.
Future<List<String>> Function(String title) chooseFiles = pickAnyFiles;

/// Songs of other programs, added to the library. A church does this once, so the workspace has no button for it:
/// the first start, the empty library, Settings and the search open this window.
void openSongImport(BuildContext context, SetupController setup) {
  var open = true;
  final s = S.of(context);
  if (setup.songImport.value?.busy != true) setup.songImport.value = null;
  void ended() {
    final now = setup.songImport.value;
    if (now?.busy == true) return;
    setup.songImport.removeListener(ended);
    if (open || now == null) return;
    setup.show.say(now.error != null ? StatusNote(Note.refused, arg: s.songImportStopped)
        : StatusNote(Note.editor, arg: s.songImportDone(now.report!.presentations)));
  }
  openReview(context, s.songImport, (close) => _SongImport(setup: setup, close: close),
      width: 560, onClose: () {
        open = false;
        if (setup.songImport.value?.busy == true) setup.songImport.addListener(ended);
      });
}

class _SongImport extends StatefulWidget {
  const _SongImport({required this.setup, required this.close});
  final SetupController setup;
  final VoidCallback close;
  @override
  State<_SongImport> createState() => _SongImportState();
}

class _SongImportState extends State<_SongImport> {
  late final Future<List<SongSource>> _sources = widget.setup.songSources()
      .catchError((Object _) => const <SongSource>[], test: (e) => e is CoreError);

  Future<void> _files(S s) async {
    final paths = await chooseFiles(s.songImport);
    if (mounted) unawaited(widget.setup.importSongs(paths));
  }

  Future<void> _folder(S s) async {
    final path = await backupPort?.folder(s.songImport);
    if (mounted && path != null && path.isNotEmpty) unawaited(widget.setup.importSongs([path]));
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final setup = widget.setup;
    return ListenableBuilder(
      listenable: Listenable.merge([setup.songImport, setup.show.lib, setup.core.link]),
      builder: (context, _) {
        final job = setup.songImport.value;
        final report = job?.report;
        return _Window(title: s.songImport, icon: MpIcons.song, actions: [
          if (report != null || job?.error != null)
            MpButton(tooltip: s.songImportMoreTip, label: s.songImportMore, kind: ButtonKind.quiet,
              onPressed: () => setup.songImport.value = null),
          MpButton(tooltip: s.closeTip, label: s.close, onPressed: widget.close,
            kind: report != null && report.presentations > 0 ? ButtonKind.primary : ButtonKind.standard),
        ], child: job == null ? _choose(t, s)
            : job.busy ? _Working(s.songImporting((setup.show.lib.value.presentations.length - job.before).clamp(0, 1 << 30)), hint: s.songImportCanClose)
            : report == null ? MpBanner(text: s.songImportStopped) : _result(t, s, report));
      },
    );
  }

  Widget _choose(MpTheme t, S s) => FutureBuilder(future: _sources, builder: (context, found) {
    final ready = widget.setup.core.link.value == Link.ok;
    final sources = found.data ?? const <SongSource>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(s.songImportHint, style: t.body.copyWith(color: t.c.text2)),
      const SizedBox(height: MpSpace.s3),
      if (!found.hasData) _Working(s.songImportLooking)
      else ...[
        if (sources.isNotEmpty) ...[
          Text(s.songImportHere, style: t.label),
          for (final source in sources) Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: MpButton(
            label: s.songImportFrom(source.program), icon: MpIcons.arrowDown, tooltip: s.songImportFromTip(source.program),
            kind: sources.length == 1 ? ButtonKind.primary : ButtonKind.standard, large: true, expand: true,
            onPressed: ready ? () => widget.setup.importSongs([source.path]) : null)),
          const SizedBox(height: MpSpace.s3),
          Text(s.songImportElsewhere, style: t.label),
          const SizedBox(height: MpSpace.s1),
        ],
        _Places(files: s.importFiles, filesTip: s.songImportFilesTip, folderTip: s.songImportFolderTip,
          primary: sources.isEmpty, onFiles: ready ? () => _files(s) : null, onFolder: ready ? () => _folder(s) : null),
      ],
      if (!ready) ...[const SizedBox(height: MpSpace.s2), MpBanner(text: s.setCoreLost)],
    ]);
  });

  Widget _result(MpTheme t, S s, ImportReport r) {
    final already = r.already, unread = r.skipped;
    return Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MpIcon(r.presentations + already > 0 ? MpIcons.check : MpIcons.warn, color: r.presentations + already > 0 ? t.c.ok : t.c.warn),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(r.presentations > 0 ? s.songImportDone(r.presentations)
            : already > 0 ? s.songImportAll(already) : s.songImportNothing, style: t.bodyStrong)),
      ]),
      if (r.presentations > 0 && already > 0) ...[
        const SizedBox(height: MpSpace.s1), Text(s.songImportAlready(already), style: t.body)],
      if (r.presentations + already == 0) ...[
        const SizedBox(height: MpSpace.s1), Text(s.songImportNothingHint, style: t.body)],
      if (unread > 0) ...[
        const SizedBox(height: MpSpace.s2),
        Text(s.songImportUnread(unread), style: t.body),
        for (final name in r.unread) Padding(padding: const EdgeInsets.only(top: MpSpace.s0), child:
          MpTooltip(message: name, onlyWhenClipped: true, child: Text(name, style: t.caption, maxLines: 1, overflow: TextOverflow.ellipsis))),
        if (unread > r.unread.length) Padding(padding: const EdgeInsets.only(top: MpSpace.s0), child: Text('…', style: t.caption)),
      ],
      if (r.presentations > 0) ...[
        const SizedBox(height: MpSpace.s2), Text(s.songImportBackup, style: t.caption)],
    ]));
  }
}

/// A Bible from a file: choose it, check its names, save. Settings and the search open this window.
void openBibleImport(BuildContext context, SetupController setup) =>
    openReview(context, S.of(context).bibleAdd, (close) => _BibleImport(setup: setup, close: close), width: 560);

class _BibleImport extends StatefulWidget {
  const _BibleImport({required this.setup, required this.close});
  final SetupController setup;
  final VoidCallback close;
  @override
  State<_BibleImport> createState() => _BibleImportState();
}

class _BibleImportState extends State<_BibleImport> {
  final _name = TextEditingController(), _short = TextEditingController(), _copyright = TextEditingController();
  final _nameFocus = FocusNode(), _shortFocus = FocusNode(), _copyrightFocus = FocusNode();
  String _path = '', _language = '';
  BibleInfo? _read;
  String? _working, _error;

  @override
  void initState() {
    super.initState();
    unawaited(widget.setup.show.loadBibles());
  }

  @override
  void dispose() {
    for (final c in [_name, _short, _copyright]) { c.dispose(); }
    for (final f in [_nameFocus, _shortFocus, _copyrightFocus]) { f.dispose(); }
    super.dispose();
  }

  Future<void> _open(S s, Future<String?> choice) async {
    final path = await choice;
    if (!mounted || path == null || path.isEmpty) return;
    setState(() { _working = s.bibleReading; _error = null; });
    try {
      final info = await widget.setup.readBible(path);
      if (!mounted) return;
      _path = path;
      _name.text = info.name;
      _short.text = info.abbreviation;
      _copyright.text = info.copyright;
      _language = info.language;
      setState(() { _read = info; _working = null; });
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) (_same == null ? _nameFocus : _shortFocus).requestFocus(); });
    } on CoreError {
      if (mounted) setState(() { _working = null; _error = s.bibleUnreadable; });
    }
  }

  bool get _named => _name.text.trim().isNotEmpty &&
      RegExp(r'^[\p{L}\p{N}]{1,12}$', unicode: true).hasMatch(_short.text.trim());

  /// The translation that has this short name now.
  BibleInfo? get _same => widget.setup.show.bibles.value
      .where((b) => b.abbreviation.toLowerCase() == _short.text.trim().toLowerCase()).firstOrNull;

  Future<void> _save(S s) async {
    if (!_named || _working != null || _same?.added == false) return;
    setState(() { _working = s.bibleSaving; _error = null; });
    try {
      await widget.setup.addBible(_path, BibleInfo(name: _name.text.trim(), abbreviation: _short.text.trim(),
        language: _language, copyright: _copyright.text.trim()));
      widget.close();
    } on CoreError catch (e) {
      if (mounted) setState(() { _working = null; _error = e.message == 'BIBLE_EXISTS' ? s.bibleExists(_short.text.trim()) : s.bibleNotSaved; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    final read = _read, same = _same;
    final pick = _Places(files: s.bibleFile, filesTip: s.bibleFileTip, folderTip: s.bibleFolderTip, primary: read == null,
      onFiles: () => _open(s, chooseFiles(s.bibleAdd).then((paths) => paths.firstOrNull)),
      onFolder: () => _open(s, Future.value(backupPort?.folder(s.bibleAdd))));
    return _Window(title: s.bibleAdd, icon: MpIcons.book, actions: [
      MpButton(tooltip: s.cancelTip, label: s.editCancel, onPressed: widget.close),
      if (read != null) MpButton(tooltip: s.bibleSaveTip, label: s.bibleAdd, kind: ButtonKind.primary, strong: true,
        onPressed: _named && _working == null && same?.added != false ? () => _save(s) : null),
    ], child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (_error case final e?) ...[MpBanner(text: e), const SizedBox(height: MpSpace.s2)],
      if (_working case final w?) _Working(w)
      else if (read == null) ...[
        Text(s.bibleAddHint, style: t.body.copyWith(color: t.c.text2)),
        const SizedBox(height: MpSpace.s3),
        pick,
      ] else ...[
        Row(children: [
          Expanded(child: MpTooltip(message: _path, child: Text(_path.split(RegExp(r'[/\\]')).last, style: t.bodyStrong, maxLines: 1, overflow: TextOverflow.ellipsis))),
          const SizedBox(width: MpSpace.s2),
          Text(s.bibleBooks(read.books), style: t.caption),
        ]),
        const SizedBox(height: MpSpace.s3),
        for (final (label, field, note) in [
          (s.bibleName, MpTextField(controller: _name, focusNode: _nameFocus, name: s.bibleName,
            onChanged: (_) => setState(() {}), onSubmitted: (_) => _save(s)), null),
          (s.bibleShort, MpTextField(controller: _short, focusNode: _shortFocus, name: s.bibleShort,
            onChanged: (_) => setState(() {}), onSubmitted: (_) => _save(s)),
            same?.added == false ? MpBanner(text: s.bibleExists(_short.text.trim()))
                : Text(same != null ? s.bibleReplaces(same.abbreviation) : s.bibleShortHint, style: t.caption)),
          (s.bibleLanguage, ChoiceMenu<String>(label: s.bibleLanguage, searchable: false, selected: _language,
            values: [
              for (final code in const ['id', 'en', 'zh']) (code, lyricLanguageName(code)),
              (const {'id', 'en', 'zh'}.contains(read.language) ? '' : read.language, s.bibleOtherLanguage),
            ], onSelect: (v) => setState(() => _language = v)), null),
          (s.bibleCopyright, MpTextField(controller: _copyright, focusNode: _copyrightFocus, name: s.bibleCopyright,
            onSubmitted: (_) => _save(s)), null),
        ]) ...[
          FieldRow(label: label, labelWidth: 120, child: field),
          if (note != null) Padding(padding: const EdgeInsets.only(left: 120 + MpSpace.s2, top: MpSpace.s0), child: note),
          const SizedBox(height: MpSpace.s2),
        ],
      ],
    ]));
  }
}

/// The translations of this library. The ones added here can be removed.
class BibleShelf extends StatefulWidget {
  const BibleShelf(this.setup, {super.key});
  final SetupController setup;
  @override
  State<BibleShelf> createState() => _BibleShelfState();
}

class _BibleShelfState extends State<BibleShelf> {
  String? _removing, _error;

  @override
  void initState() {
    super.initState();
    unawaited(widget.setup.show.loadBibles());
  }

  Future<void> _remove(BibleInfo b) async {
    final s = S.of(context);
    final yes = await confirm(Overlay.of(context), title: s.bibleRemoveTitle(b.name), body: s.bibleRemoveBody,
      keep: s.editCancel, act: s.bibleRemove, destructive: true);
    if (!yes || !mounted) return;
    setState(() { _removing = b.abbreviation; _error = null; });
    try {
      await widget.setup.removeBible(b.abbreviation);
    } on CoreError catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _removing = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context), s = S.of(context);
    return ListenableBuilder(listenable: widget.setup.show.bibles, builder: (context, _) {
      final all = widget.setup.show.bibles.value;
      final own = all.where((b) => !b.added);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Semantics(header: true, child: Text(s.bibles, style: t.subtitle))),
          MpButton(tooltip: s.bibleAddTip, label: s.bibleAdd, icon: MpIcons.plus, kind: ButtonKind.quiet,
            onPressed: () => openBibleImport(context, widget.setup)),
        ]),
        const SizedBox(height: MpSpace.s1),
        if (_error case final e?) MpBanner(text: e),
        for (final b in all.where((b) => b.added)) Padding(
          padding: const EdgeInsets.symmetric(vertical: MpSpace.sMinus1),
          child: Row(children: [
            Expanded(child: Text([b.abbreviation, b.name, if (b.books < 66) s.bibleBooks(b.books)].join(' · '),
              style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: MpSpace.s2),
            MpButton(icon: MpIcons.trash, tooltip: s.bibleRemoveTip(b.name), destructive: true, kind: ButtonKind.quiet,
              busy: _removing == b.abbreviation, onPressed: _removing != null ? null : () => _remove(b)),
          ]),
        ),
        Para(all.isEmpty ? s.biblesNone : own.isEmpty ? '' : s.biblesBuiltIn(own.length, own.map((b) => b.abbreviation).join(', ')), hint: true),
      ]);
    });
  }
}

/// Files or a folder of this computer. The folder window belongs to the installed app.
class _Places extends StatelessWidget {
  const _Places({required this.files, required this.filesTip, required this.folderTip, required this.primary, this.onFiles, this.onFolder});
  final String files, filesTip, folderTip;
  final bool primary;
  final VoidCallback? onFiles, onFolder;
  @override
  Widget build(BuildContext context) => Row(children: [
    Expanded(child: MpButton(tooltip: filesTip, label: files, icon: MpIcons.doc, large: true, expand: true,
      kind: primary ? ButtonKind.primary : ButtonKind.standard, onPressed: onFiles)),
    if (backupPort != null) ...[
      const SizedBox(width: MpSpace.s1),
      Expanded(child: MpButton(tooltip: folderTip, label: S.of(context).importFolder, icon: MpIcons.layers, large: true, expand: true, onPressed: onFolder)),
    ],
  ]);
}

class _Working extends StatelessWidget {
  const _Working(this.text, {this.hint});
  final String text;
  final String? hint;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Semantics(liveRegion: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      MpIcon(MpIcons.clock, color: t.c.text2),
      const SizedBox(width: MpSpace.s1),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text, style: t.bodyStrong.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
        if (hint case final h?) ...[const SizedBox(height: MpSpace.s0), Text(h, style: t.body.copyWith(color: t.c.text2))],
      ])),
    ]));
  }
}

class _Window extends StatelessWidget {
  const _Window({required this.title, required this.icon, required this.child, required this.actions});
  final String title;
  final MpIcons icon;
  final Widget child;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        MpIcon(icon, color: t.c.text2),
        const SizedBox(width: MpSpace.s1),
        Expanded(child: Text(title, style: t.subtitle)),
      ]),
      const SizedBox(height: MpSpace.s2),
      Flexible(child: SingleChildScrollView(child: AnimatedSize(
        duration: t.dur(MpMotion.durDialog), curve: MpMotion.easeOut, alignment: Alignment.topCenter,
        child: SizedBox(width: double.infinity, child: child)))),
      const SizedBox(height: MpSpace.s4),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        for (final (i, action) in actions.indexed) ...[if (i > 0) const SizedBox(width: MpSpace.s1), action],
      ]),
    ]);
  }
}
