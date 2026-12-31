import 'package:flutter/widgets.dart' hide Element;
import 'package:intl/intl.dart';

import '../api/pb/api.pb.dart' hide Align;
import '../design/icons.dart';
import '../l10n/strings.dart';
import '../settings/setup.dart' show SetupController;
import '../show/chrome.dart' show clockReading;
import '../show/output_status.dart' show liveOutputs, preferredAudience, screenLabel;
import 'canvas.dart';
import 'draw.dart';

/// The sample stage message (an Indonesian preset, as the stage team reads them: docs/ui/copy.md).
const sampleMessage = 'Ulangi chorus';

/// A preview-only screen has no output for Stage to mirror.
Iterable<ScreenInfo> stageSources(SetupController setup) =>
    liveOutputs(setup.show.lib.value, setup.info.value).where((o) => !o.stage);

String? stageSourceWarning(S s, SetupController setup, String? stage, StageLink link) {
  if (!link.hasOutputScreen()) return null;
  final info = setup.info.value;
  final active = liveOutputs(setup.show.lib.value, info);
  // An imported layout can also refer to another active Stage monitor.
  if (link.outputScreen != stage && active.any((o) => o.id == link.outputScreen)) return null;
  final sources = active.where((o) => !o.stage);
  final fallback = info != null && info.hasStageFallbackScreen()
      ? sources.where((o) => o.id == info.stageFallbackScreen).firstOrNull
      : preferredAudience(sources);
  return fallback == null ? s.segOutputMissing : s.edFallback(screenLabel(s, fallback.name));
}

/// A stage element's name in lists: "Next slide text", "Timer: Khotbah", "Label: Next Slide".
String stageElementName(S s, StageElementInfo e, {required String? Function(String id) screen}) {
  final l = e.link;
  return switch (l.whichKind()) {
    StageLink_Kind.slideText when l.slideText.notes => l.slideText.next ? s.layoutNotesNext : s.layoutNotesNow,
    StageLink_Kind.slideText => l.slideText.next ? s.edANext : s.edACur,
    StageLink_Kind.slideImage => l.slideImage ? s.edANextPic : s.edACurPic,
    StageLink_Kind.timer => s.edATimer(l.timer),
    StageLink_Kind.clock => s.edAClock,
    StageLink_Kind.message => s.edAMsg,
    StageLink_Kind.outputScreen => switch (screen(l.outputScreen)) {
      final name? => s.edAOut(screenLabel(s, name)),
      null => s.healthDisplayFailed,
    },
    StageLink_Kind.title => s.outputStageTitle,
    StageLink_Kind.nextTitle => s.confidenceNext,
    StageLink_Kind.section => l.section ? s.outputStageNextSection : s.outputStageSection,
    StageLink_Kind.videoRemaining => s.outputStageVideoLeft,
    StageLink_Kind.countdown => s.outputStageCountdown,
    StageLink_Kind.other => s.edAOther(l.other),
    _ when e.hasElement() && e.element.hasShape() => s.shapeRectangle,
    _ when e.hasElement() && e.element.hasImage() => s.edPicture,
    _ when e.hasElement() && e.element.hasText() && e.element.text.text.trim().isNotEmpty => s.edALabelText(e.element.text.text.trim()),
    _ => s.edALabel,
  };
}

MpIcons stageElementIcon(StageElementInfo e) => switch (e.link.whichKind()) {
  StageLink_Kind.slideText => MpIcons.text,
  StageLink_Kind.slideImage => MpIcons.image,
  StageLink_Kind.section || StageLink_Kind.title || StageLink_Kind.nextTitle => MpIcons.header,
  StageLink_Kind.timer || StageLink_Kind.videoRemaining || StageLink_Kind.countdown => MpIcons.timer,
  StageLink_Kind.clock => MpIcons.clock,
  StageLink_Kind.message => MpIcons.chat,
  StageLink_Kind.outputScreen => MpIcons.monitor,
  _ => e.hasElement() && e.element.hasText() ? MpIcons.text : MpIcons.layers,
};

/// Live samples for a stage layout: the slides' current and next text, timers, the stage message.
class StageSamples {
  const StageSamples({this.current, this.next, this.title = '', this.nextTitle = '',
    this.section = '', this.nextSection = '', this.timers = const {}, this.message = true, this.boothSecond});
  final Slide? current, next;
  final String title, nextTitle, section, nextSection;
  final int? boothSecond;
  final Map<String, int> timers; // seconds left
  final bool message;

  String text(Slide? s) => [for (final e in s?.elements ?? const <Element>[]) if (e.hasText() && e.text.text.trim().isNotEmpty) e.text.text].join('\n');
}

String mmss(int s) => '${s < 0 ? '-' : ''}${(s.abs() ~/ 60).toString().padLeft(2, '0')}:${(s.abs() % 60).toString().padLeft(2, '0')}';

/// One stage element as the stage screen shows it, in the screen's pixels: [ts] scales text from
/// layout pixels (the smaller of the two stretch factors, as core::show::stage_layout draws it).
Widget stageElementView(StageElementInfo e, double ts, StageSamples x, {Rect? rect}) {
  final l = e.link;
  final style = e.hasElement() && e.element.hasText() ? e.element.text.deepCopy() : TextBox(size: 50, color: [1, 1, 1, 1], font: 'Noto Sans');
  final r = rect ?? rectOf(e.rect);
  style
    ..size = style.size * ts
    ..rect.clear()
    ..rect.addAll([0, 0, r.width, r.height]);
  if (style.hasStroke()) style.stroke.width *= ts;
  Widget text(String body) => DrawText(style, text: body);
  Widget mini(Slide? s) => ColoredBox(
    color: const Color(0xFF000000),
    child: FittedBox(
      child: SizedBox(width: 1920, height: 1080, child: Stack(children: [for (final el in s?.elements ?? const <Element>[]) positioned(el)])),
    ),
  );
  return switch (l.whichKind()) {
    StageLink_Kind.title => text(x.title),
    StageLink_Kind.nextTitle => text(x.nextTitle),
    StageLink_Kind.section => text(l.section ? x.nextSection : x.section),
    StageLink_Kind.slideText when l.slideText.notes => text((l.slideText.next ? x.next : x.current)?.notes ?? ''),
    StageLink_Kind.slideText => text(x.text(l.slideText.next ? x.next : x.current)),
    StageLink_Kind.timer => text(mmss(x.timers[l.timer] ?? 0)),
    StageLink_Kind.clock => text(DateFormat('HH:mm').format(clockReading(x.boothSecond))),
    StageLink_Kind.message => x.message ? text(sampleMessage) : const SizedBox.shrink(),
    StageLink_Kind.slideImage => Center(child: AspectRatio(aspectRatio: 16 / 9, child: mini(l.slideImage ? x.next : x.current))),
    StageLink_Kind.outputScreen => Center(child: AspectRatio(aspectRatio: 16 / 9, child: mini(x.current))),
    _ when e.hasElement() && e.element.hasShape() => ColoredBox(color: modelColor(e.element.shape.color, const Color(0x00000000))),
    _ when e.hasElement() && e.element.hasImage() => DrawPicture(e.element.image.path, opacity: e.element.image.hasOpacity() ? e.element.image.opacity : 1),
    _ when e.hasElement() && e.element.hasText() => text(e.element.text.text),
    _ => const SizedBox.shrink(),
  };
}

/// A stage layout as [screen] shows it (or at its own size when [screen] is null).
class StagePicture extends StatelessWidget {
  const StagePicture({super.key, required this.layout, this.screen, this.sample, this.thumb = false, this.samples, this.boothSecond});
  final int? boothSecond;
  final StageLayoutInfo layout;
  final OutputScreen? screen;
  final Slide? sample;
  final bool thumb;
  final StageSamples? samples;

  @override
  Widget build(BuildContext context) {
    final lw = layout.size.length == 2 && layout.size[0] > 0 ? layout.size[0] : 1920.0;
    final lh = layout.size.length == 2 && layout.size[1] > 0 ? layout.size[1] : 1080.0;
    final w = (screen?.width ?? 0) > 0 ? screen!.width.toDouble() : lw;
    final h = (screen?.height ?? 0) > 0 ? screen!.height.toDouble() : lh;
    final (sx, sy) = (w / lw, h / lh);
    final x = samples ?? StageSamples(current: sample, next: sample, boothSecond: boothSecond);
    return CanvasFrame(
      size: Size(w, h),
      child: ColoredBox(
        color: layout.background.length == 4 ? modelColor(layout.background) : const Color(0xFF000000),
        child: Stack(
          children: [
            for (final e in layout.elements)
              Positioned.fromRect(
                rect: Rect.fromLTWH(e.rect[0] * sx, e.rect[1] * sy, e.rect[2] * sx, e.rect[3] * sy),
                child: stageElementView(e, sx < sy ? sx : sy, x, rect: Rect.fromLTWH(0, 0, e.rect[2] * sx, e.rect[3] * sy)),
              ),
          ],
        ),
      ),
    );
  }
}
