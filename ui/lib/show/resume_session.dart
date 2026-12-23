import 'package:flutter/widgets.dart';

import '../api/pb/api.pb.dart' show Rundown;
import '../design/dialog.dart';
import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';
import '../state/show.dart';
import 'media_preview.dart';
import 'output_status.dart' show screenLabel;
import 'playlist_pane.dart' show Watch;
import 'slide_tile.dart';

class ResumeSession extends StatelessWidget {
  const ResumeSession({super.key, required this.show, this.onReview});
  final ShowController show;
  final void Function(String, String)? onReview;

  @override
  Widget build(BuildContext context) => Watch([show.resumeOffer, show.core.link], (context) {
    final saved = show.resumeOffer.value;
    if (saved == null || !show.boothConnected || !show.liveControlsAvailable) return const SizedBox.shrink();
    final s = S.of(context), t = MpTheme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.c.stroke)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(_summary(saved, s), maxLines: 2, overflow: TextOverflow.ellipsis, style: t.label),
          ),
          const SizedBox(width: MpSpace.s1),
          MpButton(
            label: s.recoveryOffer,
            tooltip: s.recoveryOfferTip,
            icon: MpIcons.reset,
            large: true,
            onPressed: () {
              var open = true;
              openReview(
                context,
                s.recoveryOffer,
                (close) => _Review(show: show, saved: saved, close: close, isOpen: () => open, onReview: onReview),
                width: 550,
                onClose: () => open = false,
              );
            },
          ),
          MpButton(
            icon: MpIcons.x,
            tooltip: s.recoveryDismissTip,
            large: true,
            kind: ButtonKind.ghost,
            onPressed: () => show.resumeOffer.value = null,
          ),
        ],
      ),
    );
  });
}

String _summary(Rundown saved, S s) {
  final mark = saved.progress;
  final x = mark.resume;
  final card = saved.segments.expand((g) => g.items).where((i) => i.id == mark.itemId).firstOrNull;
  return [
    rundownTitle(saved),
    if (card != null) itemLabel(playlistItemOf(card)),
    s.deckPageLabel('${x.index + 1}'),
    if (x.occurrence > 1) s.recoveryAgain('${x.occurrence}'),
  ].join(' · ');
}

class _Review extends StatefulWidget {
  const _Review({required this.show, required this.saved, required this.close, required this.isOpen, this.onReview});
  final bool Function() isOpen;
  final ShowController show;
  final Rundown saved;
  final VoidCallback close;
  final void Function(String, String)? onReview;
  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  late final _posters = LibraryPosters(widget.show.core);
  bool _loading = true, _saving = false, _failed = false;

  @override
  void initState() {
    super.initState();
    final saved = widget.saved;
    final card = widget.show.lib.value
        .rundown(saved.id)
        ?.segments
        .expand((s) => s.items)
        .where((it) => it.id == saved.progress.itemId && it.hasPresentation())
        .firstOrNull;
    widget.show.loadDoc(card?.presentation.presentationId ?? saved.progress.resume.presentationId).whenComplete(() {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _posters.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    if (_saving) return;
    setState(() => _saving = true);
    final ok = await widget.show.prepareRecovery(widget.saved, stillOpen: () => mounted && widget.isOpen());
    if (!mounted || !widget.isOpen()) return;
    if (ok) {
      widget.show.say(StatusNote(Note.editor, arg: S.of(context).recoveryReady));
      widget.close();
    } else {
      setState(() {
        _saving = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.show, saved = widget.saved;
    final s = S.of(context), t = MpTheme.of(context);
    final mark = saved.progress.resume;
    final time = DateTime.fromMillisecondsSinceEpoch(mark.confirmedMs.toInt());
    return Watch([c.resumeOffer, c.core.link, c.air, c.docsVersion, c.lib, c.hiddenOutputs, c.pending], (_) {
      final valid = c.resumeOffer.value == saved && !c.air.value.active;
      final at = valid ? c.recoveryPosition(saved) : null;
      final missing = c.lib.value.presentations[mark.presentationId] == null;
      final sample = at != null
          ? (ref: at.ref, count: at.count)
          : valid
          ? c.recoveryCandidate(saved)
          : null;
      final hide = mark.hidden.where(
        (id) => !c.hiddenOutputs.value.contains(id) && c.lib.value.screens.any((s) => s.id == id),
      );
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_summary(saved, s), style: t.subtitle),
          const SizedBox(height: MpSpace.s1),
          Text(
            [
              s.recoveryTime('${time.hour.toString().padLeft(2, '0')}.${time.minute.toString().padLeft(2, '0')}'),
              if (mark.preset.isNotEmpty) mark.preset,
            ].join(' · '),
            style: t.caption,
          ),
          const SizedBox(height: MpSpace.s2),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_loading)
                    Text(s.outputLoading, style: t.body)
                  else if (!valid)
                    Text(s.recoveryActive, style: t.body)
                  else ...[
                    if (sample != null) ...[
                      Center(
                        child: SizedBox(
                          width: 400,
                          height: 223,
                          child: SlideTile(
                            slide: sample.ref,
                            count: sample.count,
                            posters: _posters,
                            pictureHeight: 190,
                          ),
                        ),
                      ),
                      const SizedBox(height: MpSpace.s2),
                    ],
                    if (at == null)
                      Text(
                        sample != null
                            ? s.recoveryMatch('${sample.ref.index + 1}')
                            : missing
                            ? s.recoveryMissing
                            : s.recoveryChanged,
                        style: t.body.copyWith(color: t.c.warn),
                      )
                    else
                      Text(_failed ? s.recoveryRetry : s.recoveryInspect, style: t.body),
                    if (at != null && hide.isNotEmpty) ...[
                      Text(s.recoveryCheckOutputs, style: t.body.copyWith(color: t.c.warn)),
                      for (final screen in c.lib.value.screens.where((x) => hide.contains(x.id)))
                        MpButton(
                          label: screenLabel(s, screen.name),
                          tooltip: s.recoveryHideTip(screenLabel(s, screen.name)),
                          icon: MpIcons.eyeOff,
                          onPressed: () => c.setOutputVisible(screen.id, false),
                        ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: MpSpace.s3),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: MpSpace.s1,
            children: [
              MpButton(label: s.close, tooltip: s.recoveryCloseTip, onPressed: widget.close, autofocus: true),
              if (valid && at == null && !_loading && widget.onReview != null)
                MpButton(
                  label: s.rdInEdit,
                  tooltip: s.recoveryEditTip,
                  onPressed: () {
                    widget.close();
                    widget.onReview!(saved.id, saved.progress.itemId);
                  },
                )
              else
                MpButton(
                  label: s.recoveryPrep,
                  tooltip: s.recoveryPrepTip,
                  kind: ButtonKind.primary,
                  large: true,
                  onPressed: at != null && !_saving && c.canRecover(saved) ? _prepare : null,
                ),
            ],
          ),
        ],
      );
    });
  }
}
