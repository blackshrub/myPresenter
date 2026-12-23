part of 'show.dart';

/// Re-evaluate the actual card, range and repetition before arming Next.
/// No call in this path takes a slide, plays audio or starts a timer.
extension SessionRecovery on ShowController {
  bool _freshCheckpoint(Rundown plan, int wallClockMs) {
    final mark = plan.progress;
    if (plan.archived || !mark.hasResume() || mark.itemId.isEmpty || mark.skipped.contains(mark.itemId)) return false;
    // Older booths could save the previous lyric against a background-only card.
    if (plan.segments.any((s) => s.items.any((i) => i.id == mark.itemId && i.hasMedia() && !i.media.standalone))) {
      return false;
    }
    final confirmed = mark.resume.confirmedMs.toInt();
    final age = wallClockMs - confirmed;
    return confirmed > 0 && age >= 0 && age <= const Duration(hours: 12).inMilliseconds;
  }

  // Progress can change through a document update or an independent Live
  // command. Only the same visit is resumable. A note edit is harmless.
  bool _sameCheckpoint(Rundown saved, RundownProgress current) =>
      current.hasResume() &&
      current.itemId == saved.progress.itemId &&
      current.run == saved.progress.run &&
      current.resume == saved.progress.resume &&
      !current.skipped.contains(current.itemId);

  void _checkRecoveryDocument() {
    final saved = resumeOffer.value;
    if (saved == null) return;
    final plan = lib.value.rundown(saved.id);
    if (plan == null || plan.archived || !_sameCheckpoint(saved, plan.progress)) resumeOffer.value = null;
  }

  void _syncRecovery(Telemetry t, {required bool attach, required bool active}) {
    if (active || t.hasSegment() || remoteReadOnly || core.protocolMinor < 49) {
      resumeOffer.value = null;
      return;
    }
    final now = t.wallClockMs.toInt();
    if (attach && !t.hasPlaylist() && !t.hasRundown()) {
      final choices = lib.value.rundowns.where((r) => _freshCheckpoint(r, now)).toList()
        ..sort((a, b) => b.progress.resume.confirmedMs.compareTo(a.progress.resume.confirmedMs));
      resumeOffer.value = choices.firstOrNull;
      return;
    }
    final saved = resumeOffer.value;
    if (saved == null) return;
    if (!_freshCheckpoint(saved, now) || (t.rundown == saved.id && !_sameCheckpoint(saved, t.progress))) {
      resumeOffer.value = null;
    }
  }

  ({int item, SlideRef ref, int count})? recoveryPosition(Rundown saved) {
    final plan = lib.value.rundown(saved.id);
    final mark = saved.progress;
    if (plan == null || plan.archived || !mark.hasResume() || !_sameCheckpoint(saved, plan.progress)) return null;
    final point = mark.resume;
    final segment = plan.segments.where((s) => s.id == point.segmentId).firstOrNull;
    final target = segment?.items.where((i) => i.id == mark.itemId).firstOrNull;
    if (target == null || !target.hasPresentation() || target.presentation.presentationId != point.presentationId) {
      return null;
    }
    final current = cachedDoc(point.presentationId);
    if (current == null ||
        current.revision != point.revision ||
        lib.value.presentations[point.presentationId]?.revision != point.revision) {
      return null;
    }
    final order = current.orderForItem(target.presentation);
    final ref = order.elementAtOrNull(point.index);
    if (ref == null ||
        !ref.enabled ||
        ref.slide.id != point.slideId ||
        order.take(point.index + 1).where((p) => p.slide.id == point.slideId).length != point.occurrence) {
      return null;
    }
    final index = flat(plan).ids.indexOf(mark.itemId);
    return index < 0 ? null : (item: index, ref: ref, count: order.length);
  }

  /// A near match may help the operator find a changed page in Edit. It
  /// never becomes a transport target without a separate user selection.
  ({SlideRef ref, int count})? recoveryCandidate(Rundown saved) {
    final mark = saved.progress, point = mark.resume;
    final item = lib.value
        .rundown(saved.id)
        ?.segments
        .expand((s) => s.items)
        .where((it) => it.id == mark.itemId)
        .firstOrNull;
    if (item == null || !item.hasPresentation()) return null;
    final doc = cachedDoc(item.presentation.presentationId);
    if (doc == null) return null;
    final order = doc.orderForItem(item.presentation);
    final exact = order.where((r) => r.enabled && r.slide.id == point.slideId).toList();
    final ref =
        (point.occurrence > 0 ? exact.elementAtOrNull(point.occurrence - 1) : null) ??
        exact.firstOrNull ??
        (doc.presentation.hasDeck() ? order.elementAtOrNull(point.index) : null);
    return ref != null && ref.enabled ? (ref: ref, count: order.length) : null;
  }

  bool canRecover(Rundown saved) =>
      resumeOffer.value == saved &&
      boothConnected &&
      liveControlsAvailable &&
      !air.value.active &&
      pending.value == null &&
      liveSegment.value == null &&
      saved.progress.resume.hidden
          .where((id) => lib.value.screens.any((s) => s.id == id))
          .every(hiddenOutputs.value.contains);

  Future<bool> prepareRecovery(Rundown saved, {bool Function()? stillOpen}) async {
    if (stillOpen?.call() == false || !canRecover(saved) || recoveryPosition(saved) == null) return false;
    final previousCue = cue.value;
    final switching = playlistId.value != saved.id;
    if (air.value.playlist != saved.id || playlistId.value != saved.id) {
      if (!await _selectPlaylist(saved.id)) return false;
    }
    if (stillOpen?.call() == false || cue.value != (switching ? null : previousCue)) return false;
    if (!canRecover(saved) || playlistId.value != saved.id || _selecting != null) return false;
    final at = recoveryPosition(saved);
    if (at == null || presentationOf(at.item) != saved.progress.resume.presentationId) return false;
    final target = slideTarget(at.item, saved.progress.resume.presentationId, at.ref.index);
    if (!canPrepare(target)) return false;
    viewed.value = at.item;
    cue.value = target;
    revealLive.value++;
    resumeOffer.value = null;
    return true;
  }
}
