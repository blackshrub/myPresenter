import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable, kIsWeb, listEquals;
import 'package:flutter/widgets.dart';

import '../api/client.dart' show CoreError, Link;
import '../api/pb/api.pb.dart' show Empty, Item, ItemLevel, PlanAttachment, PlanAttachmentCard, PlanSync, PlanTransfer, Request, Rundown;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';

typedef _Handoff = ({String note, String reading, String sung, String song, String? revision});

/// One receipt list for Live and Edit. Review is local to this operator session,
/// separate from the booth's download receipt and from placing a file on a card.
class PlanMaterials extends ChangeNotifier {
  PlanMaterials(this.show, this.editing, this.selection) {
    _inputs.addListener(_refresh);
    selection.addListener(_selectionChanged);
    show.core.link.addListener(_syncLink);
    _syncLink();
    _refresh();
  }

  final ShowController show;
  final ValueListenable<String?> editing;
  final ValueListenable<int?> selection;
  late final _inputs = Listenable.merge([show.lib, show.playlistId, editing, show.core.link]);
  final _files = <(String, String), List<PlanAttachment>>{};
  final _reviewed = <(String, String), (_Handoff, List<PlanAttachment>)>{};
  (String, String)? _uploading;
  Timer? _timer;
  bool _disposed = false, _reading = false, _again = false;

  static String source(Rundown doc, Item card) =>
      card.level == ItemLevel.ITEM_LEVEL_TEMPLATE && doc.templateId.isNotEmpty ? doc.templateId : doc.id;

  List<PlanAttachment> files(Rundown doc, Item card) => _files[(source(doc, card), card.id)] ?? const [];

  // Byte updates only rebuild the transfer widgets. A reservation appearing
  // or leaving changes which actions are safe on this particular card.
  final activity = ValueNotifier(PlanSync());
  final _byCard = <(String, String), PlanTransfer>{};
  Timer? _syncTimer;
  int _generation = 0;

  PlanTransfer? transfer(Rundown doc, Item card) => _byCard[(source(doc, card), card.id)];
  bool reserved(Rundown doc, Item card) => card.hasPlaceholder() && transfer(doc, card)?.selected == true;
  bool busyAt(String doc, String item) => _byCard[(doc, item)]?.selected == true;

  void _syncLink() {
    _syncTimer?.cancel();
    final generation = ++_generation;
    if (show.core.link.value != Link.ok || show.core.protocolMinor < 68) {
      if (activity.value.files.isNotEmpty) _updateSync(PlanSync());
      return;
    }
    _syncTimer = Timer(Duration.zero, () => _readSync(generation));
  }

  void _updateSync(PlanSync next) {
    if (next == activity.value) return;
    final updated = {for (final f in next.files) if (!f.outgoing) (f.documentId, f.itemId): f};
    final changed = updated.length != _byCard.length || updated.entries.any((entry) {
      final old = _byCard[entry.key];
      final f = entry.value;
      return old == null || old.selected != f.selected || old.version != f.version ||
          old.received != f.received || old.retrying != f.retrying || old.name != f.name;
    });
    _byCard..clear()..addAll(updated);
    activity.value = next;
    if (changed) {
      notifyListeners();
      _refresh();
    }
  }

  Future<void> _readSync(int generation) async {
    try {
      final response = await show.core.request(Request(getPlanSync: Empty()));
      if (!_disposed && generation == _generation && response.hasPlanSync()) _updateSync(response.planSync);
    } on CoreError {
      // A missing poll is not a receipt. Keep the last reservation until reconnected.
      if (!_disposed && generation == _generation && activity.value.connected) {
        _updateSync(PlanSync(files: activity.value.files));
      }
    } finally {
      if (!_disposed && generation == _generation) {
        final active = activity.value.files.isNotEmpty && activity.value.connected && !activity.value.paused;
        _syncTimer = Timer(Duration(milliseconds: active ? 500 : 2200), () => _readSync(generation));
      }
    }
  }

  // A local upload is handled by the transfer panel until it either fills
  // the reserved card or leaves the operator a recoverable file problem.
  bool uploading(Rundown doc, Item card) => _uploading == (source(doc, card), card.id);

  void setUpload((String, String)? card) {
    if (_disposed || _uploading == card) return;
    _uploading = card;
    notifyListeners();
  }

  static String _placedPrefix(PlanAttachment file) => 'myplan-${file.id}-';
  static String placedId(PlanAttachment file) => '${_placedPrefix(file)}${file.version}';

  // Remember only the exact file version that the importer could not read.
  // A network interruption or a missing PDF engine is retriable as-is.
  late final _unreadable = <String, String>{
    for (final entry in show.recovery?.read('unreadableDecks')?.entries ?? const <MapEntry<String, dynamic>>[])
      if (entry.value is String) entry.key: entry.value as String,
  };

  bool unreadable(PlanAttachment file) => file.version.isNotEmpty && _unreadable[file.id] == file.version;

  void markUnreadable(PlanAttachment file) {
    if (_disposed || file.id.isEmpty || file.version.isEmpty || unreadable(file)) return;
    if (_unreadable.length >= 48) _unreadable.remove(_unreadable.keys.first);
    _unreadable[file.id] = file.version;
    show.recovery?.set('unreadableDecks', _unreadable);
    notifyListeners();
  }

  // A song replacement or lyric revision can change what the congregation
  // sees while the service's requested language remains unchanged.
  _Handoff _content(Item card) {
    final song = card.sungLanguage.isEmpty ? '' : card.presentation.presentationId;
    return (note: card.operatorNote.trim(), reading: card.liturgyText.trim(), sung: card.sungLanguage,
        song: song, revision: song.isEmpty ? null : show.lib.value.presentations[song]?.revision.toString());
  }

  // A booth edit updates the attachment without replacing the library deck.
  static bool onCard(Item card, PlanAttachment file) => card.hasPresentation() &&
      card.presentation.presentationId == (file.presentationId.isNotEmpty
          ? file.presentationId : 'plan-deck-${file.id}-${file.version}');

  /// Null means this card has no independent handoff to review.
  bool? pending(Rundown doc, Item card) {
    if (uploading(doc, card)) return null;
    final received = files(doc, card);
    final note = card.operatorNote.trim();
    final reading = card.liturgyText.trim();
    final instruction = reading.isNotEmpty || card.sungLanguage.isNotEmpty;
    if (received.isEmpty && note.isEmpty && !instruction) return null;
    // An operator's own Web upload is already acknowledged when its exact
    // version fills the card. A new file or a PIC note still needs review.
    if (card.id.startsWith('upload-') && note.isEmpty && !instruction && received.every((file) =>
        unreadable(file) || onCard(card, file))) {
      return null;
    }
    // An inserted clip carries the PIC's instruction into Live. Review it
    // once, on the original card with the file. A distinct note or file on
    // the clip itself still needs its own review.
    if (received.isEmpty && !instruction && card.id.startsWith('myplan-')) {
      for (final group in doc.segments) {
        for (final owner in group.items) {
          if (owner.operatorNote.trim() == note &&
              files(doc, owner).any((file) => card.id.startsWith(_placedPrefix(file)))) {
            return null;
          }
        }
      }
    }
    final seen = _reviewed[(doc.id, card.id)];
    return seen == null || seen.$1 != _content(card) || !listEquals(seen.$2, received);
  }

  void toggle(Rundown doc, Item card) {
    final key = (doc.id, card.id);
    if (pending(doc, card) == true) {
      _reviewed[key] = (_content(card), files(doc, card));
    } else {
      _reviewed.remove(key);
    }
    notifyListeners();
  }

  List<Item> outstanding(Rundown doc) => [
    for (final group in doc.segments)
      for (final card in group.items)
        if (pending(doc, card) == true) card,
  ];

  void _selectionChanged() {
    // The document list already covers each selection on newer booths.
    if (show.core.protocolMinor < 29) _refresh();
  }

  void _refresh() {
    _timer?.cancel();
    if (_disposed || show.core.protocolMinor < (kIsWeb ? 18 : 15) || show.core.link.value != Link.ok) return;
    if (_reading) {
      _again = true;
    } else {
      _timer = Timer(Duration.zero, _read);
    }
  }

  Future<void> _read() async {
    final lib = show.lib.value;
    final requests = <(String, String)>{};
    final aggregate = show.core.protocolMinor >= 29;
    for (final id in {editing.value ?? show.playlistId.value, if (aggregate) show.playlistId.value}) {
      final template = lib.template(id);
      final doc = lib.rundown(id) ?? (template == null ? null : templateRundown(template));
      if (doc == null) continue;
      if (aggregate) {
        for (final group in doc.segments) {
          for (final card in group.items) {
            requests.add((source(doc, card), ''));
          }
        }
      } else if (selection.value case final int index) {
        // Older booths can only list one selected card at a time.
        final item = flat(doc).ids.elementAtOrNull(index);
        for (final card in doc.segments.expand((g) => g.items)) {
          if (card.id == item) requests.add((source(doc, card), card.id));
        }
      }
    }
    if (requests.isEmpty) return;
    _reading = true;
    var changed = false;
    try {
      for (final (document, item) in requests) {
        try {
          final result = await show.core.request(Request(listPlanAttachments:
              PlanAttachmentCard(documentId: document, itemId: item)));
          if (_disposed) return;
          if (!result.hasPlanAttachments()) continue;
          final received = <String, List<PlanAttachment>>{};
          for (final file in result.planAttachments.files) {
            final owner = aggregate ? file.itemId : item;
            if (owner.isNotEmpty) (received[owner] ??= []).add(file);
          }
          final removed = _files.keys.where((k) => k.$1 == document && (aggregate || k.$2 == item) &&
              !received.containsKey(k.$2)).toList();
          for (final key in removed) {
            _files.remove(key);
            changed = true;
          }
          for (final entry in received.entries) {
            final key = (document, entry.key);
            if (listEquals(_files[key], entry.value)) continue;
            _files[key] = entry.value;
            changed = true;
          }
        } on CoreError {
          // A failed request is not evidence that the PIC removed a file.
          if (_disposed) return;
        }
      }
      if (changed) notifyListeners();
    } finally {
      _reading = false;
      if (!_disposed && show.core.link.value == Link.ok) {
        _timer = Timer(_again ? Duration.zero : const Duration(seconds: 4), _read);
        _again = false;
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    show.core.link.removeListener(_syncLink);
    _syncTimer?.cancel();
    activity.dispose();
    _inputs.removeListener(_refresh);
    selection.removeListener(_selectionChanged);
    _timer?.cancel();
    super.dispose();
  }
}

/// A single entry point stays in view even when the item is below the fold.
class ReviewMaterials extends StatelessWidget {
  const ReviewMaterials({super.key, required this.materials, required this.document, required this.open, this.compact = false});
  final bool compact;
  final PlanMaterials materials;
  final Rundown document;
  final ValueChanged<String> open;

  @override
  Widget build(BuildContext context) {
    final pending = materials.outstanding(document);
    if (pending.isEmpty) return const SizedBox.shrink();
    final t = MpTheme.of(context);
    final label = S.of(context).planReview(pending.length);
    if (compact) {
      return Semantics(liveRegion: true, child: Padding(
        padding: const EdgeInsets.fromLTRB(MpSpace.s1, MpSpace.s0, MpSpace.s1, MpSpace.s1),
        child: MpButton(icon: MpIcons.chat, iconColor: t.c.accent, label: label, wrapLabel: true,
          trailingIcon: MpIcons.right, large: true, expand: true, kind: ButtonKind.quiet, semanticLabel: label,
          tooltip: label, onPressed: () => open(pending.first.id)),
      ));
    }
    return Semantics(liveRegion: true, child: Padding(
      padding: const EdgeInsets.fromLTRB(MpSpace.s3, MpSpace.s0, MpSpace.s3, MpSpace.s1),
      child: Pressable(
        onPressed: () => open(pending.first.id), semanticLabel: label,
        builder: (_, state) => FocusRing(show: state.focused, child: Container(
          constraints: BoxConstraints(minHeight: t.height(40)),
          decoration: BoxDecoration(
            color: state.pressed ? t.c.bgControlPress : state.hovered ? t.c.bgControlHover : t.c.accentTint,
            borderRadius: BorderRadius.circular(MpRadius.control),
          ),
          padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s0),
          child: Row(children: [
            MpIcon(MpIcons.chat, color: t.c.accent),
            const SizedBox(width: MpSpace.s1),
            Expanded(child: Text(label, style: t.bodyStrong)),
            MpIcon(MpIcons.right, color: t.c.accent),
          ]),
        )),
      ),
    ));
  }
}

class PlanMark extends StatelessWidget {
  const PlanMark({super.key, required this.pending, this.overPicture = false});
  final bool pending, overPicture;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return MpTooltip(message: pending ? s.inspectorFromPlan : s.planReviewed,
      child: Container(
        padding: const EdgeInsets.all(MpSpace.s0),
        decoration: BoxDecoration(color: overPicture ? t.c.bgBase : null,
          borderRadius: BorderRadius.circular(MpRadius.control)),
        child: MpIcon(MpIcons.chat, color: pending ? t.c.accent : t.c.text3, size: 16),
      ));
  }
}
