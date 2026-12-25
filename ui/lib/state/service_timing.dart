part of 'show.dart';

/// The estimate follows the confirmed card at the booth. Previewing a
/// different item or choosing a different time zone cannot move this clock.
class ServiceTiming {
  ServiceTiming._(this.rundown, this.live, this.card, this.segmentIndex, this.run, this.now,
      this.elapsed, this.remaining, this.laterSegments, this._unknown, this.target, this.timed);

  final Rundown rundown;
  final SegmentState live;
  final Item card;
  final int segmentIndex, run, now, elapsed, remaining, laterSegments;

  /// The cards that still need a planned time.
  final Set<String> _unknown;
  int get missing => _unknown.length;
  final int? target;

  /// The card whose time runs. During a verse from beside a sermon that is still the sermon.
  final ({String id, int? length, int elapsed}) timed;

  int? get planned => card.hasDurationSeconds() ? card.durationSeconds : null;
  int? get estimate => live.hasEstimatedSeconds() ? live.estimatedSeconds : planned;
  int? get finish => missing == 0 ? now + remaining : null;
  // Called for an upcoming, unskipped card. Simulating never writes the run.
  int? finishWithout(Item clip) {
    if (clip.id == card.id || _unknown.any((id) => id != clip.id)) return null;
    return now + remaining - (clip.hasDurationSeconds() ? clip.durationSeconds : 0);
  }
  int? get difference => finish == null || target == null ? null : finish! - target!;

  bool sameVisit(ServiceTiming? other) => other != null && run == other.run &&
      rundown.id == other.rundown.id && rundown.revision == other.rundown.revision &&
      live.segmentId == other.live.segmentId && live.started == other.live.started &&
      card.id == other.card.id && live.itemStarted == other.live.itemStarted;

  /// The planned time of a card. Stage reminders take no time unless the planner assigned some, and a
  /// Bible reading that was added after a presentation takes the time of that presentation.
  static int? length(ShowController c, Segment group, Item it) {
    if (it.hasDurationSeconds()) return it.durationSeconds;
    if (it.hasStageNote()) return 0;
    if (!it.hasPresentation() || c.lib.value.presentations[it.presentation.presentationId]?.library != 'Ayat') return null;
    return group.items.takeWhile((v) => v.id != it.id).any((v) => v.hasDurationSeconds() && v.hasPresentation() &&
        c.isPresentationDeck(v.presentation.presentationId)) ? 0 : null;
  }

  static ServiceTiming? from(ShowController c) {
    final clock = c.serviceClock.value;
    final live = c.liveSegment.value;
    if (clock == null || live == null || !c.boothConnected || c.core.protocolMinor < 45 ||
        live.rundownId != c.playlistId.value || c.air.value.playlist != live.rundownId) {
      return null;
    }
    final plan = c.lib.value.rundown(live.rundownId);
    final revision = c.air.value.preview?.revision;
    if (plan == null || plan.archived || revision != null && revision != plan.revision ||
        c.skipped.value.contains(live.itemId)) {
      return null;
    }
    final at = plan.segments.indexWhere((g) => g.id == live.segmentId);
    if (at < 0) return null;
    final card = plan.segments[at].items.where((it) => it.id == live.itemId).firstOrNull;
    if (card == null) return null;
    final own = live.hasEstimatedSeconds() ? live.estimatedSeconds : length(c, plan.segments[at], card);
    final back = c._readingReturn?.item, host = back == null ? null : c._flatShown?.ids.elementAtOrNull(back);
    final hosting = card.hasDurationSeconds() || live.hasEstimatedSeconds() ? null
        : plan.segments[at].items.where((it) => it.id == host).firstOrNull;
    final kept = hosting == null ? null : c._cardTime[(live.segmentId, hosting.id)] ?? (live.started, null);
    final timed = hosting == null ? (id: card.id, length: own, elapsed: clock.elapsed)
        : (id: hosting.id, length: kept!.$2 ?? length(c, plan.segments[at], hosting),
            elapsed: clock.elapsed + (live.itemStarted - kept.$1).floor());
    Item? current;
    int remaining = 0, total = 0, later = 0;
    final unknown = <String>{};
    var complete = true;
    for (final (i, group) in plan.segments.indexed) {
      var upcoming = false;
      for (final it in group.items) {
        final duration = length(c, group, it);
        total += duration ?? 0;
        complete &= duration != null;
        final active = i == at && it.id == timed.id;
        if (active) current = it;
        if (current == null || c.skipped.value.contains(it.id)) continue;
        upcoming |= !it.hasStageNote() || duration != 0;
        final seconds = active ? timed.length : hosting != null && it.id == card.id ? 0 : duration;
        if (seconds == null) {
          unknown.add(it.id);
        } else {
          remaining += active ? (seconds - timed.elapsed).clamp(0, seconds) : seconds;
        }
      }
      if (i > at && upcoming) later++;
    }
    if (current == null) return null;
    // Place the schedule on the day nearest the booth's local clock. A
    // 23:30–00:30 service still has the same deadline after midnight.
    final start = plan.hasStartMinute() ? plan.startMinute * 60 : null;
    int? end = plan.hasTargetEndMinute() ? plan.targetEndMinute * 60 : null;
    if (start != null) {
      if (end != null && end <= start) end += 86400;
      if (complete) end ??= start + total;
    }
    if (end != null) {
      final origin = start ?? end;
      end += ((clock.second - origin) / 86400).round() * 86400;
    }
    return ServiceTiming._(plan, live, card, at, c.run.value, clock.second, clock.elapsed, remaining, later, unknown, end, timed);
  }
}

/// What the strip writes under a segment, in seconds: how long it took, how long it has left (below zero:
/// too long), or the booth clock when it starts.
typedef SegmentTime = ({int? spent, int? left, int? start});

/// The times of the [groups] of rows in the open rundown. Before the service these are the planned times.
List<SegmentTime> segmentTimes(ShowController c, List<List<int>> groups) {
  const nothing = (spent: null, left: null, start: null);
  final plan = c.lib.value.rundown(c.playlistId.value);
  if (plan == null) return [for (final _ in groups) nothing];
  final cards = {for (final g in plan.segments) for (final it in g.items) it.id: (g, it)}, ids = flat(plan).ids;
  int? length(int index) {
    final card = cards[ids.elementAtOrNull(index)];
    return c.isSkipped(index) ? 0 : card == null ? null : ServiceTiming.length(c, card.$1, card.$2);
  }
  int? sum(Iterable<int?> parts) => parts.fold(0, (a, b) => a == null || b == null ? null : a + b);

  final visit = ServiceTiming.from(c), live = c.liveSegment.value;
  if (visit == null) {
    if (live != null && !live.runEnded) return [for (final _ in groups) nothing];
    int? at = plan.hasStartMinute() ? plan.startMinute * 60 : null;
    return [for (final g in groups) () {
      final start = at;
      at = sum([at, ...g.map(length)]);
      return (spent: null, left: null, start: start);
    }()];
  }
  final row = ids.indexOf(visit.timed.id), current = groups.indexWhere((g) => g.contains(row));
  int? at;
  return [for (final (i, g) in groups.indexed) () {
    if (i == current) {
      final own = visit.timed.length, spent = visit.timed.elapsed;
      final later = sum(g.where((r) => r > row && ids[r] != visit.card.id).map(length));
      final rest = own == null ? null : sum([(own - spent).clamp(0, own), later]);
      at = sum([visit.now, rest]);
      return (spent: c.segmentSpent(visit.live.segmentId), left: rest == 0 && own != null ? own - spent : rest, start: null);
    }
    if (i < current || current < 0) {
      // A segment without cards has no row to find it by, and took no time.
      final first = g.isEmpty ? null : ids.elementAtOrNull(g.first);
      final past = first == null ? null : plan.segments.where((v) => v.items.any((it) => it.id == first)).firstOrNull;
      return (spent: past == null ? null : c.segmentSpent(past.id), left: null, start: null);
    }
    final start = at;
    at = sum([at, ...g.map(length)]);
    return (spent: null, left: null, start: start);
  }()];
}

/// When each segment starts by the plan, and how long it takes, in seconds.
List<({int? start, int? length})> plannedSegments(ShowController c, Rundown plan) {
  int? at = plan.hasStartMinute() ? plan.startMinute * 60 : null;
  return [for (final g in plan.segments) () {
    final start = at;
    final length = g.items.fold<int?>(0, (sum, it) {
      final own = ServiceTiming.length(c, g, it);
      return sum == null || own == null ? null : sum + own;
    });
    at = at == null || length == null ? null : at! + length;
    return (start: start, length: g.items.isEmpty ? null : length);
  }()];
}

extension ServiceChanges on ShowController {
  bool isSkipped(int? index) => index != null && skipped.value.isNotEmpty &&
      skipped.value.contains(_flatShown?.ids.elementAtOrNull(index));

  Future<bool> changeRun(ServiceTiming visit, SegmentControl_Action action,
      {List<String> cards = const [], int? seconds, Int64? fromPosition}) {
    if (!liveControlsAvailable || pending.value != null || !visit.sameVisit(ServiceTiming.from(this))) {
      return Future.value(false);
    }
    final state = visit.live;
    final edit = RunChange(run: visit.run, itemId: visit.card.id, itemStarted: state.itemStarted, itemIds: cards);
    if (action == SegmentControl_Action.END_LIVE) {
      if (core.protocolMinor < 69 || state.runEnded || fromPosition == null ||
          fromPosition != air.value.preview?.position) {
        return Future.value(false);
      }
      edit.fromPosition = fromPosition;
    }
    if (action == SegmentControl_Action.CHANGE_ESTIMATE) {
      if (state.hasEstimatedSeconds()) edit.expectedSeconds = state.estimatedSeconds;
      if (seconds != null) edit.estimatedSeconds = seconds;
    }
    return _send([LiveCommand(segmentControl: SegmentControl(
      rundownId: state.rundownId, segmentId: state.segmentId, started: state.started, action: action,
      rundownRevision: visit.rundown.revision, runChange: edit,
    ))]);
  }
}

/// The schedule uses minutes by default. 2:05 means two minutes and five seconds.
int? plannedSeconds(String raw) {
  final match = RegExp(r'^(\d{1,4})(?::([0-5]\d))?$').firstMatch(raw.trim());
  if (match == null) return null;
  final seconds = int.parse(match[1]!) * 60 + int.parse(match[2] ?? '0');
  return seconds <= 86400 ? seconds : null;
}

String serviceDuration(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
