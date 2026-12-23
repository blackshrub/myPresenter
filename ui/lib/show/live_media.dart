import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../api/client.dart';
import '../api/pb/api.pb.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../platform/windows.dart' show pickMediaDuringShow;
import '../plan/plan.dart' show itemLabel, isVideo;
import '../state/show.dart';
import 'playlist_pane.dart' show Watch;

/// Prepares a file and applies one rundown edit. Playback keeps its own controls.
class LiveMediaPrep extends StatefulWidget {
  const LiveMediaPrep({super.key, required this.show});
  final ShowController show;

  @override
  State<LiveMediaPrep> createState() => _LiveMediaPrepState();
}

class _LiveMediaPrepState extends State<LiveMediaPrep> {
  MediaItem? _draft;
  bool _busy = false;
  String? _problem;

  Future<void> _prepare(S s, {bool paste = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      final selected = paste
          ? (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim()
          : await pickMediaDuringShow(s.addMediaTitle);
      if (!mounted) return;
      if (selected == null && !paste) return;
      final path = (selected ?? '').replaceFirst(RegExp(r'^"'), '').replaceFirst(RegExp(r'"$'), '');
      if (!isVideo(path) && !RegExp(r'\.(png|jpe?g|bmp|gif)$', caseSensitive: false).hasMatch(path)) {
        setState(() => _problem = s.liveMediaPathError);
        return;
      }
      final managed = await widget.show.importMedia(path);
      if (mounted) {
        if (managed.isEmpty) {
          setState(() => _problem = s.liveMediaPathError);
        } else {
          setState(() => _draft = MediaItem(name: managed.split(RegExp(r'[\\/]')).last, path: managed, standalone: true));
        }
      }
    } on CoreError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(Rundown rundown, int index, MediaItem draft, S s) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.show.editRundown(rundownAfter(flat(rundown), [
        PlaylistOp(insert: ItemInsert(index: index, item: PlaylistItem(media: draft))),
      ]));
      widget.show.say(StatusNote(Note.planAdded, arg: draft.name));
      if (mounted) setState(() => _draft = null);
    } on CoreError catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    final c = widget.show;
    return Watch([c.lib, c.playlistId, c.air, c.core.link], (context) {
      final rundown = c.lib.value.rundown(c.playlistId.value);
      final items = c.playlist?.items ?? const <PlaylistItem>[];
      final place = c.place;
      final anchor = place == null ? null : items.elementAtOrNull(place);
      final draft = _draft;
      final enabled = rundown != null && c.core.link.value == Link.ok && !_busy;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (rundown == null)
            Text(s.liveMediaNeedsRundown, style: t.body)
          else ...[
            if (draft != null) Padding(
              padding: const EdgeInsets.only(bottom: MpSpace.s1),
              child: Text(draft.name, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            Wrap(spacing: MpSpace.s1, runSpacing: MpSpace.s1, children: [
              if (draft != null) MpButton(
                label: anchor == null ? s.liveMediaAddAtEnd : s.liveMediaAddAfter(itemLabel(anchor, c.lib.value.presentations)),
                icon: MpIcons.plus, strong: true, large: true, busy: _busy,
                tooltip: anchor == null ? s.liveMediaAddEndTip : s.liveMediaAddAfterTip(itemLabel(anchor, c.lib.value.presentations)),
                onPressed: enabled ? () => _add(rundown, place == null ? items.length : place + 1, draft, s) : null,
              ),
              MpButton(
                label: draft == null ? s.liveMediaChoose : null,
                icon: MpIcons.image, tooltip: s.liveMediaChooseTip, semanticLabel: s.liveMediaChoose,
                kind: draft == null ? ButtonKind.standard : ButtonKind.quiet,
                onPressed: enabled ? () => _prepare(s) : null,
              ),
              MpButton(icon: MpIcons.doc, tooltip: s.liveMediaPasteTip, semanticLabel: s.liveMediaPaste, kind: ButtonKind.quiet,
                onPressed: enabled ? () => _prepare(s, paste: true) : null),
            ]),
            if (_busy && draft == null)
              Semantics(liveRegion: true, child: Text(s.liveMediaPreparing, style: t.caption)),
          ],
          if (_problem case final problem?) Padding(
            padding: const EdgeInsets.only(top: MpSpace.s1),
            child: Semantics(liveRegion: true, child: Text(problem, style: t.body)),
          ),
        ],
      );
    });
  }
}
