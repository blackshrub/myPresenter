import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../l10n/strings.dart';
import '../plan/import.dart' show DeckProgressBar;
import '../state/show.dart';

/// Keep the card in its place until the verified local deck is available.
/// Only this preview listens to byte progress, never the whole storyboard.
class CanvaTransfer extends StatelessWidget {
  const CanvaTransfer({super.key, required this.show, required this.id, this.title});

  final ShowController show;
  final String id;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return ValueListenableBuilder(
      valueListenable: show.canvaChecks,
      builder: (context, checks, _) {
        final sync = checks[id];
        final waiting = sync != null && sync.error.isNotEmpty && !sync.busy;
        final percent = sync?.hasTransferPercent() == true && !waiting ? sync!.transferPercent.clamp(0, 99) : 0;
        final label = waiting ? s.canvaWaiting : [s.canvaSyncing, if (percent > 0) '$percent%'].join(' · ');
        final preview = ClipRRect(
          borderRadius: BorderRadius.circular(MpRadius.control),
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: t.c.bgRaised, child: CustomPaint(painter: SlideOutline(t.c.text3))),
            if (percent > 0) Positioned(left: 0, right: 0, bottom: 0, child: DeckProgressBar(percent / 100)),
          ]),
        );
        if (title == null) return Semantics(label: label, child: preview);
        return Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 356),
          child: Padding(padding: const EdgeInsets.all(MpSpace.s3), child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: AspectRatio(aspectRatio: 16 / 9, child: preview)),
            const SizedBox(height: MpSpace.s2),
            Text(title!, style: t.bodyStrong, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
            const SizedBox(height: MpSpace.s0),
            Text(label, style: t.body.copyWith(color: waiting ? t.c.text2 : t.c.accent), textAlign: TextAlign.center),
          ])),
        ));
      },
    );
  }
}

class SlideOutline extends CustomPainter {
  const SlideOutline(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    void block(double x, double y, double width, double height, double opacity) {
      final rect = Rect.fromLTWH(x * size.width, y * size.height, width * size.width, height * size.height);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(size.height * .025)), paint..color = color.withValues(alpha: opacity));
    }

    block(.08, .29, .36, .09, .29);
    block(.08, .49, .4, .045, .17);
    block(.08, .6, .29, .045, .17);
    block(.556, .16, .365, .68, .13);
  }

  @override
  bool shouldRepaint(SlideOutline oldDelegate) => oldDelegate.color != color;
}
