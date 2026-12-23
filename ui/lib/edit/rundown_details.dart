import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError, Link;
import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../settings/fields.dart' show ChoiceMenu;
import '../show/keys.dart';
import '../state/show.dart';
import 'lyrics.dart' show newId;
import 'service_starters.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _day(DateTime day) => '${_two(day.day)}/${_two(day.month)}/${day.year}';
String _clock(int minutes) => '${_two(minutes ~/ 60)}:${_two(minutes % 60)}';

/// The next Sunday (today when it is Sunday), as a rundown's date.
String nextSunday([DateTime? now]) {
  final d = now ?? DateTime.now();
  final n = DateTime(d.year, d.month, d.day + DateTime.sunday - d.weekday);
  return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
}

/// The same sheet creates or edits a dated service and names or copies a template.
/// Saving never selects the service on the Live command channel.
class RundownDetailsButton extends StatefulWidget {
  const RundownDetailsButton({
    super.key, required this.show, this.onSaved, this.template = false, this.id, this.suggestedDate, this.prominent = false,
    this.onVisibilityChanged, this.timingTrigger,
  });

  final ShowController show;
  final ValueChanged<String>? onSaved;
  final ValueChanged<bool>? onVisibilityChanged;
  final bool template, prominent;
  /// A shortcut from Live into the same editor for planned card durations.
  final Widget Function(VoidCallback open)? timingTrigger;
  final String? id, suggestedDate;

  @override
  State<RundownDetailsButton> createState() => _RundownDetailsButtonState();
}

class _RundownDetailsButtonState extends State<RundownDetailsButton> {
  final _portal = OverlayPortalController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _open() {
    _portal.show();
    widget.onVisibilityChanged?.call(true);
  }

  void _close([String? id]) {
    _portal.hide();
    widget.onVisibilityChanged?.call(false);
    if (_focus.canRequestFocus && _focus.context != null) _focus.requestFocus();
    if (id != null) widget.onSaved?.call(id);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final creating = widget.id == null;
    final primary = creating && !widget.template;
    final rail = primary && !widget.prominent;
    final showTitle = !creating && MediaQuery.sizeOf(context).width >= 1300 * MpTheme.of(context).textScale;
    final title = widget.template
        ? (creating ? s.newTemplateTip : s.rdTemplateEdit)
        : (creating ? s.newRundown : s.rdDetails);
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (_) => _Details(button: widget, close: _close,
          title: widget.timingTrigger == null ? title : s.runCardTimes),
      child: widget.timingTrigger?.call(_open) ?? MpButton(
        focusNode: _focus, label: primary || showTitle ? title : null, tooltip: widget.template ? (creating ? s.addTemplateTip : s.templateDetailsTip) : creating ? s.addRundownTip : s.serviceDetailsTip,
        icon: creating ? MpIcons.plus : MpIcons.gear, large: primary,
        expand: rail && MpTheme.of(context).textScale > 1, wrapLabel: rail,
        kind: widget.prominent ? ButtonKind.primary : primary ? ButtonKind.quiet : ButtonKind.ghost,
        onPressed: widget.show.remoteReadOnly ? null : _open,
      ),
    );
  }
}

class _Details extends StatefulWidget {
  const _Details({required this.button, required this.close, required this.title});
  final RundownDetailsButton button;
  final void Function([String? id]) close;
  final String title;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  final _name = TextEditingController();
  final _date = TextEditingController();
  final _first = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _nodes = <TextEditingController, FocusNode>{};
  final _durations = <String, TextEditingController>{};
  final _removedDurations = <String, TextEditingController>{};
  bool _expandedTimes = false;
  bool get _timesOnly => widget.button.timingTrigger != null;
  List<Segment> get _groups => _original?.segments ?? _template?.segments ?? const [];
  bool _canTime(Item card) => _templateMode || card.level != ItemLevel.ITEM_LEVEL_TEMPLATE;
  bool _times = false, _saving = false, _dateEdited = false;
  String _source = '';
  ServiceStarter? _starter;
  String? _error;
  // Keep one ID even if the server saves a new document but its reply is lost.
  late final _id = widget.button.id ?? newId();
  bool Function(Lib)? _pending;
  late Rundown? _original;
  late Template? _template;
  final _baseline = <TextEditingController, String>{};
  final _conflicts = <TextEditingController, ({String label, String? saved})>{};

  ShowController get _show => widget.button.show;
  bool get _creating => widget.button.id == null;
  bool get _needsFirstSegment => _creating && _from == null && _starter == null;
  bool get _templateMode => widget.button.template;
  Template? get _from => _show.lib.value.template(_source);
  bool get _usesSchedule => !_templateMode &&
      (_original?.segments ?? _from?.segments ?? const <Segment>[]).any((s) => s.media.countdown.followServiceStart);

  // A weekly template can already have several scheduled services. Only
  // suggest a date. Never move a day that the operator chose explicitly.
  void _suggestDay() {
    if (_dateEdited || _templateMode) return;
    var day = DateTime.tryParse(_original?.date ?? widget.button.suggestedDate ?? '');
    if (day == null) return;
    if (_creating && (_from != null || _starter != null)) {
      final name = _name.text.trim().toLowerCase();
      final occupied = {for (final r in _show.lib.value.rundowns)
        if (!r.archived && r.name.trim().toLowerCase() == name) r.date};
      while (occupied.contains(day!.toIso8601String().split('T').first)) {
        day = DateTime(day.year, day.month, day.day + 7);
      }
    }
    _date.text = _day(day);
  }

  @override
  void initState() {
    super.initState();
    final lib = _show.lib.value;
    final id = widget.button.id;
    _original = id == null ? null : lib.rundown(id);
    _template = id == null ? null : lib.template(id);
    if (_creating && !_templateMode) _source = lib.templates.firstOrNull?.id ?? '';
    _name.text = _original?.name ?? _template?.name ?? _from?.name ?? '';
    _suggestDay();
    if (_original?.hasStartMinute() == true) _start.text = _clock(_original!.startMinute);
    if (_original?.hasTargetEndMinute() == true) _end.text = _clock(_original!.targetEndMinute);
    _times = _usesSchedule || _start.text.isNotEmpty || _end.text.isNotEmpty;
    _expandedTimes = _timesOnly;
    for (final card in _groups.expand((s) => s.items)) {
      if (!_canTime(card) || card.hasStageNote() && !card.hasDurationSeconds()) continue;
      _durations[card.id] = TextEditingController(
          text: card.hasDurationSeconds() ? serviceDuration(card.durationSeconds) : '');
    }
    for (final field in [_name, _date, _first, _start, _end, ..._durations.values]) {
      _watch(field);
    }
    _show.lib.addListener(_merge);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_timesOnly) {
        final fields = _durations.values;
        final field = fields.where((e) => e.text.isEmpty).firstOrNull ?? fields.firstOrNull;
        if (field != null) _nodes[field]?.requestFocus();
        return;
      }
      _name.selection = TextSelection(baseOffset: 0, extentOffset: _name.text.length);
      _nodes[_name]!.requestFocus();
    });
  }

  void _watch(TextEditingController field) {
    _nodes[field] = FocusNode();
    var last = field.text;
    _baseline[field] = _value(field);
    field.addListener(() {
      if (last == field.text) return;
      last = field.text;
      if (!mounted) return;
      setState(() {
        _error = null;
        _pending = null;
        final latest = _conflicts[field]?.saved;
        if (latest != null && latest == _value(field)) {
          _baseline[field] = latest;
          _conflicts.remove(field);
        }
      });
    });
  }

  // Compare values in the same format as the booth. 3 and 3:00 are the
  // same planned duration. A cursor move or equivalent spelling is not an edit.
  String _value(TextEditingController field) {
    final raw = field.text.trim();
    if (field == _name || field == _first) return raw;
    if (field == _date) return _dayValue == null ? raw : _day(_dayValue!);
    if (field == _start || field == _end) return _minute(field) == null ? raw : _clock(_minute(field)!);
    final duration = plannedSeconds(raw);
    return duration == null ? raw : serviceDuration(duration);
  }

  bool _changed(TextEditingController field) => _value(field) != _baseline[field];

  /// Preserve typed values and update untouched fields in place. Keep a
  /// conflict only if two editors chose different values for the same field.
  void _merge() {
    if (!mounted || _creating || _saving) return;
    final lib = _show.lib.value;
    final rd = _templateMode ? null : lib.rundown(_id);
    final tp = _templateMode ? lib.template(_id) : null;
    if (rd == null && tp == null || rd?.archived == true || _pending?.call(lib) == true) return;
    if (identical(rd, _original) && identical(tp, _template)) return;
    final s = S.of(context);
    void merge(TextEditingController field, String label, String? saved) {
      if (_changed(field) && saved != _baseline[field] && saved != _value(field)) {
        _conflicts[field] = (label: label, saved: saved);
        return;
      }
      _conflicts.remove(field);
      if (saved == null || saved == _baseline[field]) return;
      _baseline[field] = saved;
      if (_value(field) != saved) field.text = saved;
    }
    final previous = _groups;
    _original = rd;
    _template = tp;
    merge(_name, _templateMode ? s.rdTemplateName : s.rdName, rd?.name ?? tp!.name);
    if (rd != null) {
      final day = DateTime.tryParse(rd.date);
      if (day != null) merge(_date, s.rdDate, _day(day));
      merge(_start, s.rdStarts, rd.hasStartMinute() ? _clock(rd.startMinute) : '');
      merge(_end, s.rdEnds, rd.hasTargetEndMinute() ? _clock(rd.targetEndMinute) : '');
    }
    final cards = {for (final g in _groups) for (final it in g.items) it.id: it};
    for (final it in cards.values) {
      if (!_canTime(it) || it.hasStageNote() && !it.hasDurationSeconds()) continue;
      final value = it.hasDurationSeconds() ? serviceDuration(it.durationSeconds) : '';
      final field = _durations[it.id] ?? _removedDurations.remove(it.id);
      if (field == null) {
        _watch(_durations[it.id] = TextEditingController(text: value));
      } else {
        // A card can return (undo, unlock) while the operator is reviewing
        // a conflict. Restore its own draft, never the next card's duration.
        _durations[it.id] = field;
        merge(field, itemLabel(playlistItemOf(it), lib.presentations), value);
      }
    }
    _durations.removeWhere((id, field) {
      final card = cards[id];
      if (card != null && _canTime(card) && (!card.hasStageNote() || card.hasDurationSeconds())) return false;
      if (_changed(field)) {
        _removedDurations[id] = field;
        final before = card ?? previous.expand((g) => g.items).where((it) => it.id == id).firstOrNull;
        merge(field, before == null ? s.runCardTimes : itemLabel(playlistItemOf(before), lib.presentations), null);
      }
      return true;
    });
  }

  @override
  void dispose() {
    _show.lib.removeListener(_merge);
    for (final e in _nodes.entries) {
      e.key.dispose();
      e.value.dispose();
    }
    super.dispose();
  }

  DateTime? get _dayValue {
    final m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{4})$').firstMatch(_date.text.trim());
    if (m == null) return null;
    final day = int.parse(m[1]!), month = int.parse(m[2]!), year = int.parse(m[3]!);
    final d = DateTime(year, month, day);
    return d.month == month && d.day == day && year >= 1000 ? d : null;
  }

  int? _minute(TextEditingController field) {
    final m = RegExp(r'^(\d{1,2})[:.](\d{2})$').firstMatch(field.text.trim());
    if (m == null) return null;
    final h = int.parse(m[1]!), minute = int.parse(m[2]!);
    return h < 24 && minute < 60 ? h * 60 + minute : null;
  }

  TextEditingController? get _invalidTime =>
      [_start, _end].where((f) => f.text.trim().isNotEmpty && _minute(f) == null).firstOrNull;

  void _toggleTimes() {
    final invalid = _invalidTime;
    if (_times && invalid != null) {
      _nodes[invalid]!.requestFocus();
      return;
    }
    setState(() => _times = !_times);
  }

  Widget _outline(MpTheme t, S s, ServiceStarter starter) {
    final groups = starter.segments(s);
    return Padding(padding: const EdgeInsets.only(top: MpSpace.s2), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: MpSpace.s0, runSpacing: MpSpace.s0, children: [
          for (final (i, group) in groups.indexed)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: Text(group.name, style: t.body)),
              if (i < groups.length - 1) MpIcon(MpIcons.right, size: 14, color: t.c.text3),
            ]),
        ]),
        const SizedBox(height: MpSpace.s1),
        Text([_templateMode ? s.rdStarterHintTemplate : s.rdStarterHint,
          if (groups.first.media.advance) s.rdAutoHint].join(' '), style: t.caption),
      ]));
  }

  Widget _scheduleSummary(S s, MpTheme t) {
    final start = _minute(_start), end = _minute(_end);
    if (start == null || end == null) return Text(s.rdStartTip, style: t.caption);
    final overnight = end <= start;
    final minutes = end - start + (overnight ? 1440 : 0);
    final length = [
      if (minutes >= 60) s.rdHours('${minutes ~/ 60}'),
      if (minutes % 60 > 0) s.rdMinutes('${minutes % 60}'),
    ].join(' ');
    return Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(s.rdDuration(length), style: t.caption),
      if (overnight) Text(s.rdNextDay, style: t.caption.copyWith(color: t.c.warn)),
    ]));
  }

  String? get _iso => _dayValue?.toIso8601String().split('T').first;

  TextEditingController? get _invalidDuration => _durations.values.where(
      (f) => f.text.trim().isNotEmpty && plannedSeconds(f.text) == null).firstOrNull;

  Map<String, int?> _writeDurations(Iterable<Segment> groups, S s) {
    final changes = <String, int?>{};
    final fresh = {for (final card in groups.expand((g) => g.items)) card.id: card};
    for (final original in _groups.expand((g) => g.items)) {
      final field = _durations[original.id];
      if (field == null) continue;
      final seconds = plannedSeconds(field.text);
      if (!_changed(field)) continue;
      final current = fresh[original.id];
      if (current == null || !_canTime(current)) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.rdStale);
      }
      changes[current.id] = seconds;
      if (seconds == null) {
        current.clearDurationSeconds();
      } else {
        current.durationSeconds = seconds;
      }
    }
    return changes;
  }

  Widget _timesEditor(MpTheme t, S s) {
    final library = _show.lib.value.presentations;
    final groups = _groups.where((g) => g.items.any((i) => !i.hasStageNote() || i.hasDurationSeconds()));
    final locked = groups.expand((g) => g.items).where((it) =>
        !_canTime(it) && (!it.hasStageNote() || it.hasDurationSeconds()));
    final missing = _durations.values.where((e) => e.text.trim().isEmpty).length +
        locked.where((it) => !it.hasDurationSeconds()).length;
    final seconds = _durations.values.fold(0, (sum, e) => sum + (plannedSeconds(e.text) ?? 0)) +
        locked.fold<int>(0, (sum, it) => sum + it.durationSeconds);
    Widget row(Item it) {
      final field = _durations[it.id];
      final label = itemLabel(playlistItemOf(it), library);
      return Padding(padding: const EdgeInsets.only(top: MpSpace.s1), child: Row(children: [
        Expanded(child: MpTooltip(message: label, onlyWhenClipped: true, child: Text(label,
          style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis))),
        const SizedBox(width: MpSpace.s2),
        if (field == null)
          MpTooltip(message: s.fromTemplateTip, child: Text(
              it.hasDurationSeconds() ? serviceDuration(it.durationSeconds) : s.fromTemplate, style: t.caption))
        else SizedBox(width: t.height(86), child: MpTextField(
            name: '${s.runCardTimes} · $label', controller: field, focusNode: _nodes[field]!,
            hint: '—', readOnly: _saving, keyboardType: TextInputType.datetime, onSubmitted: (_) => _save(), onEscape: _cancel)),
      ]));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!_timesOnly) MpDisclosureRow(label: s.runCardTimes, icon: MpIcons.timer,
        summary: _expandedTimes ? null : missing > 0 ? s.runMissingShort(missing) : serviceDuration(seconds),
        open: _expandedTimes, onPressed: () {
          if (_expandedTimes && _invalidDuration != null) {
            _nodes[_invalidDuration]!.requestFocus();
          } else {
            setState(() => _expandedTimes = !_expandedTimes);
          }
        }),
      MpReveal(visible: _expandedTimes, keepInView: true, child: Builder(builder: (_) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(s.runTimingTip, style: t.caption),
          for (final group in groups) ...[
            const SizedBox(height: MpSpace.s3),
            Text(group.name.isEmpty ? s.segmentUntitled : group.name, style: t.bodyStrong),
            for (final item in group.items)
              if (!item.hasStageNote() || item.hasDurationSeconds()) row(item),
          ],
        ]),
      )),
    ]);
  }

  String? _problem(S s) {
    if (_invalidDuration != null) return s.runDurationError;
    if (_timesOnly) return null;
    final title = _name.text.trim();
    if (title.runes.length > 160 && title != (_original?.name ?? _template?.name) ||
        _needsFirstSegment && _first.text.trim().runes.length > 160) {
      return s.rdTitleLimit;
    }
    final lib = _show.lib.value;
    if (_creating && _source.isNotEmpty && _from == null) return s.rdStale;
    if (_templateMode) {
      if (lib.templates.any((v) => v.id != widget.button.id && v.name.toLowerCase() == _name.text.trim().toLowerCase())) {
        return s.rdSameTemplate;
      }
      return null;
    }
    if (_dayValue == null && (_creating || _date.text.trim().isNotEmpty || (_original?.date.isNotEmpty ?? false))) {
      return s.rdDateError;
    }
    if (_invalidTime != null) return s.segClockError;
    return null;
  }

  void _cancel() {
    if (!_saving) widget.close();
  }

  void _finish(String id, S s) {
    if (!mounted) return;
    _pending = null;
    final lib = _show.lib.value;
    final name = lib.rundown(id)?.name ?? lib.template(id)?.name ?? _name.text.trim();
    _show.say(StatusNote(Note.editor, arg: s.rdSaved(name)));
    widget.close(id);
  }

  Future<void> _save() async {
    final s = S.of(context);
    final name = _name.text.trim();
    if (_saving || !_show.boothConnected || _show.remoteReadOnly || _conflicts.isNotEmpty) return;
    final lib = _show.lib.value;
    if (_pending?.call(lib) == true) return _finish(_id, s);
    if (_problem(s) != null || name.isEmpty) {
      final field = _invalidDuration ?? (_dayValue == null && !_templateMode ? _date : _invalidTime) ??
          (_needsFirstSegment && _first.text.trim().runes.length > 160 ? _first : _name);
      _nodes[field]?.requestFocus();
      return;
    }
    final from = _from;
    final current = lib.rundown(_id);
    final template = lib.template(_id);
    final rename = _creating || !_timesOnly && _changed(_name);
    final date = _iso;
    final updateDate = _creating || !_timesOnly && _changed(_date);
    final start = _minute(_start), end = _minute(_end);
    final updateStart = _creating || !_timesOnly && _changed(_start);
    final updateEnd = _creating || !_timesOnly && _changed(_end);
    if (_creating ? current != null || template != null : _templateMode
        ? template == null || template.revision != _template?.revision
        : current == null || current.archived || current.revision != _original?.revision) {
      setState(() => _error = s.rdStale);
      return;
    }
    setState(() { _saving = true; _error = null; });
    final outline = _starter?.segments(s) ?? [Segment(name: _first.text.trim().isEmpty ? s.newSegmentName : _first.text.trim())];
    final isTemplate = _templateMode;
    final version = current?.revision ?? template?.revision;
    var durations = const <String, int?>{};
    bool confirmed(Lib lib) {
      final rd = isTemplate ? null : lib.rundown(_id);
      final tp = isTemplate ? lib.template(_id) : null;
      final revision = rd?.revision ?? tp?.revision;
      if (revision == null || version != null && revision <= version || rd?.archived == true) return false;
      if (rename && (rd?.name ?? tp?.name) != name) return false;
      if (rd != null && (updateDate && rd.date != date ||
          updateStart && (rd.hasStartMinute() ? rd.startMinute : null) != start ||
          updateEnd && (rd.hasTargetEndMinute() ? rd.targetEndMinute : null) != end)) {
        return false;
      }
      if (durations.isEmpty) return true;
      final items = {for (final group in rd?.segments ?? tp!.segments) for (final item in group.items) item.id: item};
      return durations.entries.every((entry) {
        final item = items[entry.key];
        return item != null && (item.hasDurationSeconds() ? item.durationSeconds : null) == entry.value;
      });
    }
    try {
      final String saved;
      if (isTemplate) {
        final draft = template?.deepCopy() ?? Template(id: _id, segments: from?.segments.map((v) => v.deepCopy()) ?? outline);
        durations = _writeDurations(draft.segments, s);
        if (rename) draft.name = name;
        saved = await _show.editTemplate(draft);
      } else if (_creating && from != null) {
        saved = await _show.editRundown(Rundown(id: _id), create: NewRundown(
          templateId: from.id, name: name, date: date, startMinute: start, targetEndMinute: end,
        ));
      } else {
        final draft = current?.deepCopy() ?? Rundown(id: _id, segments: outline);
        if (rename) draft.name = name;
        if (updateDate) draft.date = date!;
        if (updateStart) {
          draft.clearStartMinute();
          if (start != null) draft.startMinute = start;
        }
        if (updateEnd) {
          draft.clearTargetEndMinute();
          if (end != null) draft.targetEndMinute = end;
        }
        durations = _writeDurations(draft.segments, s);
        saved = await _show.editRundown(draft);
      }
      _finish(saved, s);
    } on CoreError catch (e) {
      if (!mounted) return;
      if (e.code == ErrorCode.ERROR_CODE_CORE_UNAVAILABLE) {
        _pending = confirmed;
        if (await _show.editConfirmed(e, confirmed)) {
          return _finish(_id, s);
        }
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _merge();
        _error = switch (e.code) {
          ErrorCode.ERROR_CODE_CORE_UNAVAILABLE => s.editSaveUnconfirmed,
          ErrorCode.ERROR_CODE_STALE_REVISION => s.rdStale,
          _ => e.message,
        };
      });
    }
  }

  Widget _compareChanges(S s, MpTheme t) {
    final entry = _conflicts.entries.first;
    final field = entry.key;
    final saved = entry.value.saved;
    void choose(bool draft) {
      if (_conflicts[field] != entry.value) return;
      setState(() {
        _error = null;
        _conflicts.remove(field);
        if (saved != null) {
          _baseline[field] = saved;
          if (!draft) field.text = saved;
        } else {
          _removedDurations.removeWhere((_, controller) => controller == field);
        }
      });
    }
    if (saved == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(liveRegion: true, child: Text(
          s.rdDurationGone(entry.value.label, _value(field).isEmpty ? '—' : _value(field)), style: t.body)),
        MpButton(tooltip: s.skipDurationTip, label: s.rdSkipDuration, destructive: true, onPressed: () => choose(false)),
      ]);
    }
    Widget option(String label, String value, bool draft) => Expanded(child: MpButton(
      label: label, semanticLabel: '$label · $value', tooltip: value.isEmpty ? null : value,
      expand: true, wrapLabel: true, onPressed: () => choose(draft),
    ));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(liveRegion: true, child: Text(s.rdBothChanged(entry.value.label), style: t.bodyStrong)),
      const SizedBox(height: MpSpace.s1),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, value) in [saved, field.text].indexed) ...[
          Expanded(child: Text(value.isEmpty ? '—' : value, style: t.body, maxLines: 2, overflow: TextOverflow.ellipsis)),
          if (i == 0) const SizedBox(width: MpSpace.s2),
        ],
      ]),
      const SizedBox(height: MpSpace.s1),
      Row(children: [
        option(s.rdUseLatest, saved, false),
        const SizedBox(width: MpSpace.s2),
        option(s.rdUseDraft, field.text, true),
      ]),
    ]);
  }

  Widget _field(MpTheme t, String label, TextEditingController field, {String? hint, TextInputType? type, Widget? after}) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: t.label),
        const SizedBox(height: MpSpace.s0),
        Row(children: [
          Expanded(child: MpTextField(
            name: label, controller: field, focusNode: _nodes[field]!, hint: hint,
            readOnly: _saving, onChanged: field == _date ? (_) => _dateEdited = true : null,
            keyboardType: type ?? TextInputType.text, onSubmitted: (_) => _save(), onEscape: _cancel,
          )),
          ?after,
        ]),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = MpTheme.of(context);
    final save = _timesOnly ? s.runSaveDurations : !_creating ? s.rdSave : _templateMode ? s.rdTemplateCreate : s.rdCreate;
    final day = _dayValue;
    final weekday = day == null ? '' : [s.dayMon, s.dayTue, s.dayWed, s.dayThu, s.dayFri, s.daySat, s.daySun][day.weekday - 1];
    void shift(int n) {
      if (day == null) return;
      _dateEdited = true;
      _date.text = _day(DateTime(day.year, day.month, day.day + n));
    }
    const space = SizedBox(height: MpSpace.s3);
    return EditorWindow(
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
        child: FocusScope(autofocus: true, child: Semantics(
          scopesRoute: true, namesRoute: true, explicitChildNodes: true, label: widget.title,
          child: ColoredBox(color: const Color(0x99000000), child: SafeArea(
            minimum: const EdgeInsets.all(MpSpace.s3),
            child: Center(child: MpArrive(panel: true, origin: Alignment.center, child: Container(
              width: 456 * t.textScale.clamp(1, 1.6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(MpRadius.overlay),
                border: Border.all(color: t.c.strokeStrong), color: t.c.bgPanel, boxShadow: MpShadow.dialog,
              ),
              child: ListenableBuilder(listenable: Listenable.merge([_show.lib, _show.core.link]), builder: (_, _) {
                final lib = _show.lib.value;
                final link = _show.core.link.value;
                final ok = link == Link.ok || link == Link.slow;
                // A long outage may outlast the request. Do not require a second
                // click or close over newer typing when the snapshot arrives.
                if (ok && !_saving && _pending?.call(lib) == true) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_saving && _show.boothConnected && _pending?.call(_show.lib.value) == true) _finish(_id, s);
                  });
                }
                // The new name can appear in the library before our save is acknowledged.
                final warning = !ok ? s.rdOffline : _error ?? (_saving ? null : _problem(s));
                final minute = _minute(_start);
                final same = !_saving && !_templateMode && _creating && lib.rundowns.any((v) =>
                    !v.archived && v.name.trim().toLowerCase() == _name.text.trim().toLowerCase() && v.date == _iso &&
                    (minute == null || v.hasStartMinute() && v.startMinute == minute));
                final from = _from;
                final start = _field(t, s.rdStarts, _start, hint: s.rdClockFormat, type: TextInputType.datetime);
                final end = _field(t, s.rdEnds, _end, hint: s.rdClockFormat, type: TextInputType.datetime);
                return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(padding: const EdgeInsets.fromLTRB(MpSpace.s4, MpSpace.s3, MpSpace.s2, MpSpace.s1),
                    child: Row(children: [
                      Expanded(child: Text(widget.title, style: t.subtitle)),
                      MpButton(
                        icon: MpIcons.x, kind: ButtonKind.ghost,
                        tooltip: s.closeTip, semanticLabel: s.close,
                        onPressed: _saving ? null : _cancel,
                      ),
                    ])),
                  Flexible(child: ExcludeFocus(excluding: _saving, child: AbsorbPointer(absorbing: _saving, child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(MpSpace.s4, MpSpace.s2, MpSpace.s4, MpSpace.s3),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (_creating) ...[
                        Text(_templateMode ? s.rdTemplateSource : s.rdSource, style: t.label),
                        const SizedBox(height: MpSpace.s0),
                        ChoiceMenu<(String, ServiceStarter?)>(
                          label: _templateMode ? s.rdTemplateSource : s.rdSource, selected: (_source, _starter),
                          values: [
                            (('', null), s.rdBlank),
                            for (final tpl in lib.templates) ((tpl.id, null), tpl.name),
                            for (final kind in ServiceStarter.values) (('', kind), s.rdStarterLabel(kind.name(s))),
                          ],
                          onSelect: (choice) => setState(() {
                            final previous = from?.name ?? _starter?.name(s);
                            final suggest = _name.text.isEmpty || _name.text == previous;
                            _source = choice.$1;
                            _starter = choice.$2;
                            _pending = null;
                            if (_usesSchedule) _times = true;
                            _error = null;
                            if (suggest) _name.text = _starter?.name(s) ?? (_templateMode ? '' : _from?.name ?? '');
                            if (suggest && !_templateMode && !_dateEdited) _suggestDay();
                          }),
                        ),
                        if (_starter case final starter?) _outline(t, s, starter),
                        if (from != null) ...[
                          const SizedBox(height: MpSpace.s0),
                          Text(_templateMode ? s.rdTemplateTip :
                            s.templateMeta(from.segments.length, from.segments.fold(0, (n, g) => n + g.items.length)), style: t.caption),
                        ],
                        space,
                      ],
                      if (!_timesOnly) _field(t, _templateMode ? s.rdTemplateName : s.rdName, _name, hint: s.rdNameHint),
                      if (!_templateMode && !_timesOnly) ...[
                        space,
                        _field(t, s.rdDate, _date, type: TextInputType.datetime, after: Row(children: [
                          if (weekday.isNotEmpty && t.textScale <= 1.5) ...[
                            const SizedBox(width: MpSpace.s2), Text(weekday, style: t.caption),
                          ],
                          const SizedBox(width: MpSpace.s1),
                          MpButton(icon: MpIcons.left, kind: ButtonKind.ghost, tooltip: s.dayBackTip, onPressed: day == null ? null : () => shift(-1)),
                          MpButton(icon: MpIcons.right, kind: ButtonKind.ghost, tooltip: s.dayNextTip, onPressed: day == null ? null : () => shift(1)),
                        ])),
                      ],
                      if (_needsFirstSegment) ...[
                        space, _field(t, s.rdFirst, _first, hint: s.newSegmentName),
                      ],
                      if (!_templateMode && !_timesOnly) ...[
                        space,
                        MpDisclosureRow(label: s.rdSchedule, open: _times, icon: MpIcons.clock,
                          summary: _times ? null : [
                            if (minute != null) _clock(minute),
                            if (_minute(_end) case final end?) minute == null ? '${s.rdEnds} · ${_clock(end)}' : _clock(end),
                          ].join('–'),
                          onPressed: _toggleTimes),
                        MpReveal(visible: _times, keepInView: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          const SizedBox(height: MpSpace.s1),
                          LayoutBuilder(builder: (_, box) => box.maxWidth > 300 * t.textScale
                              ? Row(children: [Expanded(child: start), const SizedBox(width: MpSpace.s2), Expanded(child: end)])
                              : Column(children: [start, const SizedBox(height: MpSpace.s2), end])),
                          const SizedBox(height: MpSpace.s1),
                          if (!_usesSchedule || _start.text.trim().isNotEmpty) _scheduleSummary(s, t),
                        ])),
                        if (_usesSchedule && _start.text.trim().isEmpty)
                          Semantics(liveRegion: true, child: Text(s.rdUnscheduled, style: t.caption.copyWith(color: t.c.warn))),
                      ],
                      if (!_creating && _durations.isNotEmpty) ...[
                        if (!_timesOnly) const SizedBox(height: MpSpace.s1),
                        _timesEditor(t, s),
                      ],
                    ]),
                  )))),
                  Container(
                    decoration: BoxDecoration(border: Border(top: BorderSide(color: t.c.stroke))),
                    padding: const EdgeInsets.symmetric(horizontal: MpSpace.s4, vertical: MpSpace.s2),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      if (ok && _conflicts.isNotEmpty) ...[
                        _compareChanges(s, t),
                        const SizedBox(height: MpSpace.s2),
                      ] else if (warning != null || same) ...[
                        Semantics(liveRegion: true, child: Text(warning ?? s.rdSame, style: t.caption.copyWith(color: t.c.warn))),
                        const SizedBox(height: MpSpace.s1),
                      ],
                      Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, alignment: WrapAlignment.end, children: [
                        MpButton(tooltip: s.cancelTip, label: s.editCancel, kind: ButtonKind.quiet, onPressed: _saving ? null : _cancel),
                        MpButton(tooltip: _timesOnly ? s.saveDurationsTip : !_creating ? s.saveDetailsTip : _templateMode ? s.createTemplateTip : s.createRundownTip, label: save, strong: true, kind: ButtonKind.primary, busy: _saving,
                          onPressed: _saving || _conflicts.isNotEmpty || !ok || _show.remoteReadOnly || _name.text.trim().isEmpty || _problem(s) != null ? null : _save),
                      ]),
                    ]),
                  ),
                ]);
              }),
            ))),
          )),
        )),
      ),
    );
  }
}
