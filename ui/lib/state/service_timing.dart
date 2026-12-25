part of 'show.dart';

/// The estimate follows the confirmed card at the booth. Previewing a
/// different item or choosing a different time zone cannot move this clock.
class ServiceTiming {
  ServiceTiming._(this.rundown, this.live, this.card, this.segmentIndex, this.run, this.now,
      this.elapsed, this.remaining, this.laterSegments, this.missing, this.target);

  final Rundown rundown;
  final SegmentState live;
  final Item card;
  final int segmentIndex, run, now, elapsed, remaining, laterSegments, missing;
  final int? target;

  int? get planned => card.hasDurationSeconds() ? card.durationSeconds : null;
  int? get estimate => live.hasEstimatedSeconds() ? live.estimatedSeconds : planned;
  int? get finish => missing == 0 ? now + remaining : null;
  // Called for an upcoming, unskipped card. Simulating never writes the run.
  int? finishWithout(Item clip) {
    if (clip.id == card.id || missing != (clip.hasDurationSeconds() ? 0 : 1)) return null;
    return now + remaining - (clip.hasDurationSeconds() ? clip.durationSeconds : 0);
  }
  int? get difference => finish == null || target == null ? null : finish! - target!;

  bool sameVisit(ServiceTiming? other) => other != null && run == other.run &&
      rundown.id == other.rundown.id && rundown.revision == other.rundown.revision &&
      live.segmentId == other.live.segmentId && live.started == other.live.started &&
      card.id == other.card.id && live.itemStarted == other.live.itemStarted;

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
    Item? current;
    int remaining = 0, missing = 0, total = 0, later = 0;
    var complete = true;
    for (final (i, group) in plan.segments.indexed) {
      var upcoming = false;
      for (final it in group.items) {
        // Stage reminders take no time unless the planner assigned some.
        final duration = it.hasDurationSeconds() ? it.durationSeconds : it.hasStageNote() ? 0 : null;
        total += duration ?? 0;
        complete &= duration != null;
        final active = i == at && it.id == live.itemId;
        if (active) current = it;
        if (current == null || c.skipped.value.contains(it.id)) continue;
        upcoming |= !it.hasStageNote() || duration != 0;
        final seconds = active && live.hasEstimatedSeconds() ? live.estimatedSeconds : duration;
        if (seconds == null) {
          missing++;
        } else {
          remaining += active ? (seconds - clock.elapsed).clamp(0, seconds) : seconds;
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
    return ServiceTiming._(plan, live, current, at, c.run.value, clock.second, clock.elapsed, remaining, later, missing, end);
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
  final cards = {for (final g in plan.segments) for (final it in g.items) it.id: it}, ids = flat(plan).ids;
  Item? card(int index) => cards[ids.elementAtOrNull(index)];
  int? length(int index) {
    final it = card(index);
    return c.isSkipped(index) ? 0 : it == null ? null : it.hasDurationSeconds() ? it.durationSeconds : it.hasStageNote() ? 0 : null;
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
  final row = ids.indexOf(visit.card.id), current = groups.indexWhere((g) => g.contains(row));
  int? at;
  return [for (final (i, g) in groups.indexed) () {
    if (i == current) {
      final own = visit.estimate, later = sum(g.where((r) => r > row).map(length));
      final rest = own == null ? null : sum([(own - visit.elapsed).clamp(0, own), later]);
      at = sum([visit.now, rest]);
      return (spent: c.segmentSpent(visit.live.segmentId), left: rest == 0 && own != null ? own - visit.elapsed : rest, start: null);
    }
    if (i < current || current < 0) return (spent: c.segmentSpent(plan.segments.where((v) => v.items.any((it) => it.id == ids.elementAtOrNull(g.firstOrNull ?? -1))).firstOrNull?.id), left: null, start: null);
    final start = at;
    at = sum([at, ...g.map(length)]);
    return (spent: null, left: null, start: start);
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
