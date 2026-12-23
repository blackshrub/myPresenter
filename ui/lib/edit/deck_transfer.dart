part of 'storyboard.dart';

/// One transfer belongs to the editor, not its current selection. A switch to
/// Live or another segment must not cancel the import or redirect the file.
class DeckTransfer extends ChangeNotifier {
  DeckTransfer(this.view);

  final EditView view;
  ShowController get _show => view.show;
  bool busy = false;
  String? progress, error;
  DeckProgress? _preparing;
  String? _file, _itemId;
  PasteLocation? _destination;

  bool get available => !view._disposed && view.liveDestinationValid?.call() != false && _show.core.protocolMinor >= 18 &&
      _show.liveControlsAvailable && (_show.core.link.value == Link.ok || _show.core.link.value == Link.slow);

  void _report(String text) {
    if (view._disposed || progress == text) return;
    progress = text;
    notifyListeners();
  }

  void _refuse(String text) {
    if (view._disposed) return;
    error = text;
    notifyListeners();
  }

  /// Server-side scanning requires a real saved card, including in a brand
  /// new segment. Remove the empty reservation only on a definite rejection,
  /// and only if nobody changed the card or added a reference to it.
  Future<void> _reserve(PasteLocation at, Item card, S s, {bool remove = false}) async {
    if (!available) throw CoreError(ErrorCode.ERROR_CODE_UNAUTHORIZED, s.webControlUnavailable);
    final lib = _show.lib.value;
    final rundown = lib.rundown(at.planId)?.deepCopy();
    final template = lib.template(at.planId)?.deepCopy();
    final groups = rundown?.segments ?? template?.segments ?? const <Segment>[];
    final group = groups.where((g) => g.id == at.segmentId).firstOrNull;
    if (group == null || rundown?.archived == true) throw CoreError(ErrorCode.ERROR_CODE_NOT_FOUND, s.editPasteMissingSegment);
    if (remove) {
      if (groups.expand((g) => g.items).any((i) => i.placement.anchorItemId == card.id)) return;
      final index = group.items.indexWhere((i) => i.id == card.id);
      if (index < 0 || group.items[index].level == ItemLevel.ITEM_LEVEL_TEMPLATE ||
          (group.items[index].deepCopy()..clearLevel()) != card) {
        return;
      }
      group.items.removeAt(index);
    } else {
      group.items.add(card.deepCopy());
    }
    await view._storeEdit(rundown, template, s, (saved) {
      if (remove) return !saved.expand((g) => g.items).any((item) => item.id == card.id);
      final target = saved.where((g) => g.id == at.segmentId).firstOrNull;
      return target?.items.any((item) => item.id == card.id && sameSavedValue(card, item)) == true;
    });
  }

  void _check(PasteLocation at, Item original, S s) {
    if (!available) throw CoreError(ErrorCode.ERROR_CODE_UNAUTHORIZED, s.webControlUnavailable);
    final lib = _show.lib.value;
    final doc = lib.rundown(at.planId);
    final group = (doc?.segments ?? lib.template(at.planId)?.segments)?.where((g) => g.id == at.segmentId).firstOrNull;
    final current = group?.items.where((item) => item.id == original.id).firstOrNull;
    if (original.hasPresentation()) {
      if (doc?.archived == true || current == null || !sameSavedValue(original, current)) {
        throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planAttachmentCardChanged);
      }
      return;
    }
    if (doc?.archived == true || current == null || current.placeholder != original.placeholder ||
        current.libraryCategory != original.libraryCategory || current.hasPlacement() || current.level == ItemLevel.ITEM_LEVEL_TEMPLATE) {
      throw CoreError(ErrorCode.ERROR_CODE_STALE_REVISION, s.planAttachmentCardChanged);
    }
  }

  static bool canRetry(Item card) => card.id.startsWith('upload-') && card.hasPlaceholder() &&
      card.libraryCategory == 'PPT' && !card.hasPlacement() && card.level != ItemLevel.ITEM_LEVEL_TEMPLATE;

  bool _stillAdding(PasteLocation at) => view.plan.id == at.planId && view.target.value == at.segmentId &&
      view.library.value && view.mediaTarget.value == null && view.plan.library.value == 'PPT' && !view.selectingCards;

  /// With [media], a picture or MP4 video for a new Media card instead of a presentation.
  Future<void> upload(PasteLocation at, DeckFile? file, S s, {Item? retry, Item? review, ValueChanged<DeckImported>? onPreview,
      ValueChanged<DeckProgress>? onProgress, bool media = false}) async {
    if (view._disposed || busy) return;
    _destination = at;
    _itemId = review?.id ?? retry?.id;
    if (retry != null && !canRetry(retry)) return _refuse(s.planAttachmentCardChanged);
    final problem = webUploadProblem(file, s, media: media);
    if (file == null || problem != null) return _refuse(problem ?? s.deckInvalid);
    if (!available) return _refuse(s.webControlUnavailable);
    final title = retry?.placeholder ?? file.name.substring(0, file.name.lastIndexOf('.')).trim();
    if (title.isEmpty) return _refuse(s.deckInvalid);
    _file = file.name;
    busy = true;
    error = null;
    final card = (review ?? retry)?.deepCopy() ?? Item(id: 'upload-${newId()}', placeholder: title,
        libraryCategory: media ? 'Media' : 'PPT');
    _itemId = card.id;
    _report(s.deckSending(0));
    final owner = PlanAttachmentCard(documentId: at.planId, itemId: card.id);
    PlanAttachment? arrived;
    try {
      view.materials.setUpload((at.planId, card.id));
      if (retry == null && review == null) await _reserve(at, card, s);
      _check(at, card, s);
      final receipt = await file.send(at.planId, card.id, (percent) =>
          _report(percent >= 100 ? s.deckScanning : s.deckSending(percent)));
      if (view._disposed) return;
      if (receipt.id == null || receipt.version == null) {
        // A dropped response cannot prove the gateway did not save the file.
        // Keep its card if we cannot safely tell whether it was accepted.
        final rejected = receipt.status >= 400 && receipt.status < 500 && receipt.status != 408 ||
            receipt.status == 503;
        if (retry == null && review == null && rejected && available) {
          await _reserve(at, card, s, remove: true);
        }
        _refuse(switch (receipt.status) {
          401 || 403 => s.webControlUnavailable,
          409 => s.planAttachmentCardChanged,
          413 => media ? s.driveMediaLimit : s.deckTooLarge,
          415 => media ? s.driveMediaLimit : s.deckInvalid,
          404 || 429 || 503 => s.deckUnavailable,
          _ => rejected ? s.deckRejected : s.deckDelayed,
        });
        return;
      }
      _report(s.deckArriving);
      // A gateway receipt means stored and scanned, not received by the
      // booth. Only its own list can confirm the digest and version.
      final timer = Stopwatch()..start();
      var wait = 250;
      while (timer.elapsed < const Duration(minutes: 2)) {
        _check(at, card, s);
        final reply = await _show.core.request(Request(listPlanAttachments: owner));
        if (view._disposed) return;
        final match = reply.planAttachments.files.where((f) => f.id == receipt.id).firstOrNull;
        if (match != null) {
          if (match.version != receipt.version || match.itemId.isNotEmpty && match.itemId != card.id) {
            return _refuse(s.planAttachmentCardChanged);
          }
          _check(at, card, s);
          arrived = match;
          _report(media ? s.deckArriving : s.deckPreparing);
          final import = Request(importPlanAttachment: ImportPlanAttachment(
            card: owner, attachmentId: match.id, version: match.version,
          ));
          // The booth copies a picture or video to its media folder: up to 512 MB.
          final result = media ? await _show.core.request(import, timeout: const Duration(minutes: 2))
              : await _show.core.requestDeck(import, (p) {
            if (view._disposed) return;
            if (onProgress != null) return onProgress(p);
            _preparing = p;
            notifyListeners();
          });
          _check(at, card, s);
          if (media ? result.done.id.isEmpty : !result.hasDeckImported() || result.deckImported.slides == 0) {
            return _refuse(s.deckNotImported);
          }
          if (review != null) {
            onPreview?.call(result.deckImported);
            return;
          }
          await view.placePlanAttachment((planId: at.planId, itemId: card.id, name: title), match, result, true, s);
          if (view._disposed) return;
          if (!media && retry == null && _stillAdding(at)) {
            final current = view.activePlan;
            final index = current == null ? -1 : flat(current).ids.indexOf(card.id);
            if (index >= 0) {
              view._lastAdded = (plan: at.planId, segment: at.segmentId, category: 'PPT');
              view.review(card.id);
            }
          }
          _show.say(StatusNote(Note.editor, arg: media ? s.planAdded(title)
              : s.deckReady(title, result.deckImported.pptxPages > 0 ? result.deckImported.pptxPages : result.deckImported.slides)));
          return;
        }
        await Future<void>.delayed(Duration(milliseconds: wait));
        if (wait < 4000) wait *= 2;
      }
      _refuse(s.deckDelayed);
    } on CoreError catch (e) {
      if (arrived != null && unreadableDeck(e.message)) view.materials.markUnreadable(arrived);
      _refuse(!available ? s.webControlUnavailable : e.code == ErrorCode.ERROR_CODE_STALE_REVISION
          ? s.planAttachmentCardChanged : pdfImportProblem(s, e.message) ?? (arrived != null ? s.deckNotImported : e.message));
    } catch (_) {
      _refuse(arrived != null ? s.deckNotImported : s.deckDelayed);
    } finally {
      progress = null;
      _preparing = null;
      busy = false;
      view.materials.setUpload(null);
      if (!view._disposed) {
        // The file may be safely stored yet unreadable. Keep the operator on
        // this reservation so a replacement cannot create a second card.
        final failed = view.activePlan?.segments.where((g) => g.id == at.segmentId)
            .expand((g) => g.items).where((i) => i.id == card.id && canRetry(i)).firstOrNull;
        if (review == null && error != null && failed != null && retry == null && _stillAdding(at)) {
          view.review(failed.id);
        } else if (review == null && error != null && (media || !hasListeners || !_stillAdding(at)) &&
            (retry == null || view.plan.id != at.planId || view.library.value ||
                view.locationFor(view.plan.selectedItem.value ?? -1, '')?.itemId != retry.id)) {
          _show.say(StatusNote(Note.refused, arg: error!));
        }
        notifyListeners();
      }
    }
  }
}

/// Why the gateway would refuse [file], or null: a PDF or PPTX up to 64 MB, or with [media] a PNG, JPG or
/// WebP picture up to 24 MB or an MP4 video up to 512 MB. These are the gateway's limits.
String? webUploadProblem(DeckFile? file, S s, {required bool media}) {
  final kinds = media ? r'png|jpe?g|webp|mp4' : r'pdf|pptx';
  if (file == null || file.size < 1 || !RegExp('^.+\\.($kinds)\$', caseSensitive: false).hasMatch(file.name)) {
    return media ? s.driveMediaLimit : s.deckInvalid;
  }
  final megabytes = !media ? 64 : file.name.toLowerCase().endsWith('.mp4') ? 512 : 24;
  return file.size <= megabytes * 1024 * 1024 ? null : media ? s.driveMediaLimit : s.deckTooLarge;
}

/// Whether a file dragged at ([x], [y]) is over [area] and not over something drawn above it.
bool dropInside(BuildContext context, GlobalKey area, double x, double y) {
  final target = area.currentContext?.findRenderObject();
  if (!context.mounted || target is! RenderBox || !target.attached || !target.hasSize) return false;
  final point = Offset(x, y);
  if (!target.size.contains(target.globalToLocal(point))) return false;
  final hit = HitTestResult();
  WidgetsBinding.instance.hitTestInView(hit, point, View.of(context).viewId);
  return hit.path.any((entry) => entry.target == target);
}

class _DeckUpload extends StatefulWidget {
  const _DeckUpload({required this.transfer, required this.area, required this.destination, required this.primary,
    this.retry, this.hasFiles = false, this.placing = false, this.others = const []});
  /// Other places to get a presentation from, in one grid with the upload.
  final List<Widget> others;
  final DeckTransfer transfer;
  final GlobalKey area;
  final PasteLocation destination;
  final bool primary;
  final Item? retry;
  final bool hasFiles, placing;

  @override
  State<_DeckUpload> createState() => _DeckUploadState();
}

class _DeckUploadState extends State<_DeckUpload> {
  late final VoidCallback _stop;
  bool _drag = false, _choosing = false;

  @override
  void initState() {
    super.initState();
    _stop = watchWebDeckDrop((x, y) => _enabled && dropInside(context, widget.area, x, y), (active) {
      if (mounted && _drag != active) setState(() => _drag = active);
    }, (file) {
      if (mounted && _enabled) unawaited(widget.transfer.upload(widget.destination, file, S.of(context), retry: widget.retry));
    });
  }

  bool get _enabled => !_choosing && !widget.placing && !widget.transfer.busy && widget.transfer.available;

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _pick() async {
    if (!_enabled) return;
    final at = widget.destination;
    final retry = widget.retry;
    setState(() => _choosing = true);
    try {
      final file = await pickWebDeck();
      if (file == null || !mounted || widget.destination.planId != at.planId ||
          widget.destination.segmentId != at.segmentId || retry?.id != widget.retry?.id) {
        return;
      }
      await widget.transfer.upload(at, file, S.of(context), retry: retry);
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tx = widget.transfer;
    final t = MpTheme.of(context);
    final s = S.of(context);
    return ListenableBuilder(listenable: Listenable.merge([tx, tx.view.show.core.link]), builder: (context, _) {
      final retry = widget.retry;
      final error = (retry == null || tx._itemId == retry.id) && tx._destination?.planId == widget.destination.planId &&
          tx._destination?.segmentId == widget.destination.segmentId ? tx.error : null;
      final label = retry == null ? s.deckUpload : widget.hasFiles ? s.deckPickAnother : s.deckPickRetry;
      final detail = tx.busy ? '${tx._destination!.name} · ${tx._file}'
          : error ?? (widget.primary ? s.deckDrop : null);
      final controls = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (tx._preparing != null && widget.others.isEmpty) DeckImportProgress(tx._preparing!)
        else _sourceGrid([MpButton(
          icon: MpIcons.upload, label: tx.progress ?? label,
          busy: tx.busy, selected: _drag, large: widget.primary, expand: true, wrapLabel: true,
          kind: widget.primary || _drag ? ButtonKind.primary : widget.others.isEmpty ? ButtonKind.standard : ButtonKind.quiet,
          tooltip: !tx.available ? s.webControlUnavailable : tx.busy ? null : retry == null ? s.deckUploadTip : widget.hasFiles ? s.deckPickAnotherTip : s.deckPickRetryTip,
          onPressed: _enabled ? _pick : null,
        ), ...widget.others]),
        if (tx._preparing != null && widget.others.isNotEmpty) ...[
          const SizedBox(height: MpSpace.s1), DeckImportProgress(tx._preparing!),
        ],
        MpResize(
          child: detail == null ? const SizedBox.shrink() : Padding(
            padding: EdgeInsets.only(top: widget.primary ? MpSpace.s2 : MpSpace.s1),
            child: Semantics(liveRegion: true, child: Text(detail,
              textAlign: widget.primary ? TextAlign.center : TextAlign.start,
              style: t.caption.copyWith(color: error == null ? t.c.text2 : t.c.warn))),
          )),
      ]);
      if (!widget.primary) return controls;
      return AnimatedContainer(
        duration: t.dur(MpMotion.durMenu), curve: MpMotion.easeOut,
        padding: const EdgeInsets.all(MpSpace.s3),
        decoration: BoxDecoration(
          color: _drag ? t.c.select : t.c.bgRaised,
          border: Border.all(color: _drag ? t.c.selectStroke : t.c.stroke),
          borderRadius: BorderRadius.circular(MpRadius.card),
        ),
        child: controls,
      );
    });
  }
}
