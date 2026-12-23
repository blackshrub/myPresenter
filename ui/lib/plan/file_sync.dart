import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show PlanSync, PlanTransfer;
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../show/canva_transfer.dart' show SlideOutline;
import '../show/playlist_pane.dart' show MpActionMenu;
import '../state/show.dart' show rundownTitle;
import 'import.dart' show DeckProgressBar;
import 'materials.dart';

double? _fraction(PlanTransfer row, PlanSync sync) =>
    row.active && sync.connected && !sync.paused && row.bytes > 0 && row.transferred < row.bytes
        ? row.transferred / row.bytes : null;

String fileSyncLabel(S s, PlanSync sync, PlanTransfer row) {
  if (!sync.connected) return s.fileSyncWaiting;
  if (sync.paused) return s.fileSyncPaused;
  if (row.retrying) return s.fileSyncRetry;
  if (row.received) return s.fileSyncPlacing;
  if (!row.active) return s.fileSyncQueued;
  final value = _fraction(row, sync);
  if (value == null) return s.fileSyncChecking;
  return '${row.outgoing ? s.fileSyncUp : s.fileSyncDown} · ${(value * 100).floor()}%';
}

/// Preserve the dimensions and position of the real card. No slide, thumbnail
/// or click target is invented before the verified deck is installed.
class FilePreview extends StatelessWidget {
  const FilePreview({super.key, required this.inbox, required this.file, this.pictureOnly = false});
  final PlanMaterials inbox;
  final PlanTransfer file;
  final bool pictureOnly;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: inbox.activity,
    builder: (context, sync, _) {
      final row = sync.files.where((f) => f.documentId == file.documentId && f.itemId == file.itemId).firstOrNull;
      if (row == null) return const SizedBox.shrink();
      final s = S.of(context);
      final t = MpTheme.of(context);
      final label = fileSyncLabel(s, sync, row);
      final value = _fraction(row, sync);
      final picture = ClipRRect(
        borderRadius: BorderRadius.circular(MpRadius.control),
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: t.c.bgBase, child: CustomPaint(painter: SlideOutline(t.c.text3))),
          Center(child: DecoratedBox(
            decoration: BoxDecoration(color: t.c.bgRaised, borderRadius: BorderRadius.circular(MpRadius.control)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: MpSpace.s1, vertical: MpSpace.s0),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                MpIcon(row.active ? MpIcons.download : MpIcons.clock, size: 16, color: t.c.accent),
                if (pictureOnly && value != null) ...[
                  const SizedBox(width: MpSpace.s1),
                  Text('${(value * 100).floor()}%', style: t.bodyStrong),
                ],
              ])),
          )),
          if (value != null) Positioned(left: 0, right: 0, bottom: 0, child: DeckProgressBar(value)),
        ]),
      );
      if (pictureOnly) return Semantics(label: '${row.name} · $label', child: picture);
      return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 300),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: AspectRatio(aspectRatio: 16 / 9, child: picture)),
          const SizedBox(height: MpSpace.s2),
          Text(row.name, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
          Text(label, style: t.caption, textAlign: TextAlign.center),
          if (row.selected) Padding(padding: const EdgeInsets.only(top: MpSpace.s1),
            child: Text(s.fileSyncSelected, style: t.caption, textAlign: TextAlign.center)),
        ]),
      ));
    },
  );
}

class FileSyncMenu extends StatelessWidget {
  const FileSyncMenu({super.key, required this.inbox, required this.compact, this.open});
  final PlanMaterials inbox;
  final bool compact;
  final void Function(String, String)? open;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: inbox.activity,
    builder: (context, sync, _) {
      if (sync.files.isEmpty) return const SizedBox.shrink();
      final s = S.of(context);
      final t = MpTheme.of(context);
      final count = sync.files.fold(0, (sum, row) => sum + row.count);
      final active = sync.files.where((f) => f.active).firstOrNull ?? sync.files.first;
      final label = '${s.fileSyncQueue} · $count';
      final icon = active.outgoing ? MpIcons.upload : MpIcons.download;
      final hint = '$label\n${active.name} · ${fileSyncLabel(s, sync, active)}';
      return Padding(padding: const EdgeInsets.only(left: MpSpace.s2), child: MpActionMenu(
        alignRight: true, label: label, icon: icon,
        trigger: (focus, toggle) => MpButton(
          focusNode: focus, kind: ButtonKind.quiet, icon: icon, iconColor: t.c.accent,
          semanticLabel: label, tooltip: hint, label: compact ? null : 'myPlan · $count',
          onPressed: toggle,
        ),
        items: (close) => [
          Padding(padding: const EdgeInsets.all(MpSpace.s2), child: Text(label, style: t.bodyStrong)),
          for (final row in sync.files)
            Builder(builder: (context) {
              final doc = inbox.show.lib.value.rundown(row.documentId);
              final name = doc == null ? '' : rundownTitle(doc);
              final status = fileSyncLabel(s, sync, row);
              final caption = [if (name.isNotEmpty) name, status].join(' · ');
              final value = _fraction(row, sync);
              final canOpen = doc != null && !doc.archived && open != null && row.itemId.isNotEmpty;
              final content = Padding(padding: const EdgeInsets.all(MpSpace.s2),
                child: Row(children: [
                  MpIcon(row.outgoing ? MpIcons.upload : MpIcons.download, color: t.c.text2),
                  const SizedBox(width: MpSpace.s2),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyStrong),
                    Text(caption, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.caption),
                    if (value != null) ...[const SizedBox(height: MpSpace.s1), DeckProgressBar(value)],
                  ])),
                  if (canOpen) MpIcon(MpIcons.right, color: t.c.text2),
                ]));
              if (!canOpen) return content;
              return Pressable(semanticLabel: '${row.name} · $caption', onPressed: () {
                close();
                open!(row.documentId, row.itemId);
              }, builder: (_, state) => FocusRing(show: state.focused, child: ColoredBox(
                color: state.hovered ? t.c.bgControlHover : t.c.bgRaised, child: content)));
            }),
        ],
      ));
    },
  );
}
