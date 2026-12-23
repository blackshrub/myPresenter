// The editors' test data (test/fixtures/editors.json, a church's looks and layouts with invented texts), as the
// core would answer GetLooks, GetUsage and FitText.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:fixnum/fixnum.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';

import 'settings_test.dart' show SetupCore;

final edata = jsonDecode(File('test/fixtures/editors.json').readAsStringSync()) as Map<String, dynamic>;

/// The fixture's screen ids as the settings fixture names them.
String screenId(String uuid) {
  final name = (edata['screens'] as List).firstWhere((s) => s['id'] == uuid)['name'] as String;
  return {'Screen': 'scr', 'Broadcast': 'bc', 'BG Only': 'bg', 'Stage Screen': 'st', 'Multiview': 'mv'}[name] ?? uuid;
}

List<double> hex(String h, [double a = 1]) {
  final v = int.parse(h.substring(1), radix: 16);
  return [(v >> 16 & 255) / 255, (v >> 8 & 255) / 255, (v & 255) / 255, a];
}

List<double> nums(dynamic l) => [for (final v in l as List) (v as num).toDouble()];

/// Pictures the fixture has as files.
String picture(String name) {
  final f = {'banner.png': 'banner.png', 'night.png': 'night.jpg', 'card.png': 'card.jpg'}[name];
  return f == null ? name : File('test/fixtures/editors-$f').absolute.path;
}

Element element(Map<String, dynamic> e) => switch (e['type']) {
  'text' => Element(
    text: TextBox(
      rect: nums(e['rect']),
      font: e['font'] as String,
      size: (e['size'] as num).toDouble(),
      bold: e['bold'] as bool? ?? false,
      allCaps: e['caps'] as bool? ?? false,
      color: hex(e['color'] as String),
      align: {'left': Align.ALIGN_LEFT, 'right': Align.ALIGN_RIGHT, 'justified': Align.ALIGN_JUSTIFIED}[e['align']] ?? Align.ALIGN_CENTER,
      valign: {'top': VAlign.V_ALIGN_TOP, 'bottom': VAlign.V_ALIGN_BOTTOM}[e['valign']] ?? VAlign.V_ALIGN_MIDDLE,
      text: e['text'] as String? ?? '',
      stroke: e['stroke'] == null ? null : Stroke(width: ((e['stroke'] as List)[0] as num).toDouble(), color: hex((e['stroke'] as List)[1] as String)),
    ),
  ),
  'image' => Element(image: Image(rect: nums(e['rect']), path: picture(e['path'] as String), opacity: 1)),
  _ => Element(shape: Shape(rect: nums(e['rect']), color: hex(e['color'] as String, (e['alpha'] as num?)?.toDouble() ?? 1))),
};

LookList editorLooks() => LookList(
  looks: [
    for (final l in edata['looks'] as List)
      LookInfo(
        id: l['name'] == 'Khotbah' ? 'khotbah' : l['id'] as String,
        name: l['name'] as String,
        archived: l['archived'] as bool,
        textBackdrop: l['backdrop'] == 'soften' ? TextBackdrop.TEXT_BACKDROP_SOFTEN : TextBackdrop.TEXT_BACKDROP_SLIDE,
        screens: [
          for (final r in l['rows'] as List)
            ScreenLookInfo(
              screenId: screenId(r['screen_id'] as String),
              foreground: r['foreground'] as bool,
              background: r['background'] as bool,
              props: r['props'] as bool,
              messages: r['messages'] as bool,
              announcements: r['announcements'] as bool,
              liveVideo: r['live_video'] as bool,
              themed: r['template'] != null,
              template: r['template'] == null
                  ? null
                  : Slide(id: '${l['name']}-theme', size: [1920, 1080], elements: [for (final e in r['template'] as List) element(e as Map<String, dynamic>)]),
              band: Band(),
            ),
        ],
      ),
  ],
  backgrounds: [
    BackgroundChoice(path: 'latar:malam-natal', name: 'Malam Natal kita'),
    BackgroundChoice(path: 'latar:biru-tenang', name: 'Calm Blue'),
    BackgroundChoice(path: 'latar:fajar-hangat', name: 'Warm Dawn'),
  ],
  stageLayouts: [
    for (final st in edata['stages'] as List)
      StageLayoutInfo(
        id: st['id'] as String,
        name: st['name'] as String,
        size: nums(st['size']),
        elements: [
          for (final e in st['elements'] as List)
            StageElementInfo(
              rect: nums(e['rect']),
              link: switch (e['link']['kind']) {
                'slide_text' => StageLink(slideText: SlideTextLink(next: e['link']['next'] as bool)),
                'slide_image' => StageLink(slideImage: e['link']['next'] as bool),
                'timer' => StageLink(timer: e['link']['name'] as String),
                'clock' => StageLink(clock: Empty()),
                'message' => StageLink(message: Empty()),
                'output_screen' => StageLink(outputScreen: (e['link']['fallback'] ?? false) == true ? 'deleted' : screenId(e['link']['screen_id'] as String)),
                _ => StageLink(none: Empty()),
              },
              element: e['font'] != null
                  ? Element(
                      text: TextBox(
                        rect: nums(e['rect']),
                        font: e['font'] as String,
                        size: (e['size'] as num).toDouble(),
                        color: hex(e['color'] as String),
                        allCaps: e['caps'] as bool? ?? false,
                        align: {'left': Align.ALIGN_LEFT, 'right': Align.ALIGN_RIGHT}[e['align']] ?? Align.ALIGN_CENTER,
                        valign: {'top': VAlign.V_ALIGN_TOP, 'bottom': VAlign.V_ALIGN_BOTTOM}[e['valign']] ?? VAlign.V_ALIGN_MIDDLE,
                        text: e['text'] as String? ?? '',
                        scale: {'grow_and_shrink': TextScale.TEXT_SCALE_GROW_AND_SHRINK, 'fixed': TextScale.TEXT_SCALE_FIXED}[e['scale']] ?? TextScale.TEXT_SCALE_SHRINK_TO_FIT,
                      ),
                    )
                  : (e['fill'] != null ? Element(shape: Shape(rect: nums(e['rect']), color: hex(e['fill'] as String))) : null),
            ),
        ],
      ),
  ],
);

Presentation samplePresentation(String key, String id) {
  final p = edata['samples'][key] as Map<String, dynamic>;
  return Presentation(
    id: id,
    name: p['name'] as String,
    library: p['library'] as String,
    groups: [
      Group(
        id: '$id-g',
        name: 'Group',
        slides: [
          for (final (i, s) in (p['slides'] as List).indexed)
            Slide(
              id: '$id-$i',
              enabled: true,
              size: [1920, 1080],
              elements: [for (final e in s['elements'] as List) element(e as Map<String, dynamic>)],
              actions: [if (s['look'] != null) Action(audienceLook: s['look'] as String)],
            ),
        ],
      ),
    ],
  );
}

const kinds = {
  'lyrics': ContentKind.CONTENT_KIND_LYRICS,
  'scripture': ContentKind.CONTENT_KIND_SCRIPTURE,
  'announcement': ContentKind.CONTENT_KIND_FULL_PICTURE,
  'sermon': ContentKind.CONTENT_KIND_PRESENTATION,
};
const autoKind = {'Lirik': 'lyrics', 'Ayat': 'scripture', 'Pengumuman': 'announcement', 'Khotbah': 'sermon'};

Usage editorUsage() => Usage(
  looks: [
    for (final l in edata['looks'] as List)
      LookUsage(
        name: l['name'] as String,
        own: l['own'] as int,
        auto: l['auto'] as int,
        presentations: l['presentations'] as int,
        autoKind: kinds[autoKind[l['name']]] ?? ContentKind.CONTENT_KIND_UNSPECIFIED,
        styles: l['styles'] as int,
        places: l['positions'] as int,
        longest: (l['longest'] as List).isEmpty
            ? null
            : SampleText(presentation: l['longest'][1] as String, text: l['longest'][2] as String, count: l['longest'][0] as int),
        mostLines: (l['most'] as List).isEmpty ? null : SampleText(presentation: l['most'][1] as String, text: l['most'][2] as String, count: l['most'][0] as int),
        typical: autoKind[l['name']] == 'lyrics' ? 'song' : '',
      ),
  ],
  kinds: [for (final e in (edata['kinds'] as Map).entries) KindCount(kind: kinds[e.key], slides: e.value as int)],
  fonts: [
    for (final (f, ok) in [
      ('GillSansMT-Bold', true),
      ('OpenSans-Bold', true),
      ('OpenSans-Regular', true),
      ('Calibri-Bold', true),
      ('RocGrotesk-Bold', true),
      ('HelveticaNeue', false),
      ('Segoe UI Variable Display', true),
    ])
      FontInfo(name: f, installed: ok),
  ],
  masks: [
    for (final m in edata['masks'] as List) MaskInfo(name: m['name'] as String, path: m['file'] as String, half: nums(m['half'])),
  ],
);

/// The prototype's line-fit estimate (0.62 em per bold capital), as the core's FitText answers.
TextFit fit(String look, TextBox box) {
  final l = (edata['looks'] as List).firstWhere((x) => x['name'] == look, orElse: () => null);
  final lens = (l?['lens'] as String? ?? '').split(';').where((x) => x.isNotEmpty);
  final em = box.allCaps ? 0.62 : 0.52;
  final cap = math.max(1, box.rect[2] ~/ (box.size * em)), holds = math.max(1, box.rect[3] ~/ (box.size * 1.2));
  var (cut, wrap, total) = (0, 0, 0);
  for (final s in lens) {
    total++;
    final ns = s.split(',').map(int.parse).toList();
    final lines = ns.fold<int>(0, (a, n) => a + math.max(1, (n / cap).ceil()));
    if (lines > holds) {
      cut++;
    } else if (ns.any((n) => n > cap)) {
      wrap++;
    }
  }
  return TextFit(slides: total, cut: cut, wrap: wrap, lines: holds);
}

/// The settings fixture's core with the editors' answers: looks with their themes and the stage
/// layouts, usage, line fit, stage layout edits, and slide element edits.
class EditorsCore extends SetupCore {
  EditorsCore() {
    looks = editorLooks();
    info = info.deepCopy()
      ..autoLearned.clear()
      ..autoLearned.addAll([
        for (final (k, n) in [('lyrics', 'Lirik'), ('scripture', 'Ayat'), ('announcement', 'Pengumuman'), ('sermon', 'Khotbah')]) ...[
          KindChoice(kind: kinds[k], name: n),
          KindChoice(kind: kinds[k], screenId: 'st', name: n),
        ],
      ]);
  }

  final presentations = {'song': samplePresentation('song', 'song'), 'lilin': samplePresentation('lilin', 'lilin')};
  final revisions = <String, int>{'song': 1, 'lilin': 1};

  /// Holds GetLooks back until it completes (a busy core).
  Future<void>? looksGate;

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) async {
    if (r.hasGetLooks() && looksGate != null) await looksGate;
    if (r.hasGetUsage()) {
      requests.add(r);
      return Response(usage: editorUsage());
    }
    if (r.hasFitText()) {
      requests.add(r);
      return Response(textFit: fit(r.fitText.look, r.fitText.box));
    }
    if (r.hasEditStageLayout()) {
      requests.add(r);
      looks = looks.deepCopy();
      final i = looks.stageLayouts.indexWhere((l) => l.id == r.editStageLayout.layout.id);
      looks.stageLayouts[i] = r.editStageLayout.layout;
      return Response(done: Done());
    }
    if (r.hasGetPresentation() && presentations.containsKey(r.getPresentation.id)) {
      final id = r.getPresentation.id;
      return Response(presentation: PresentationDoc(presentation: presentations[id], revision: Int64(revisions[id]!)));
    }
    if (r.hasEditPresentation() && presentations.containsKey(r.editPresentation.id)) {
      requests.add(r);
      final id = r.editPresentation.id;
      final p = presentations[id]!.deepCopy();
      for (final op in r.editPresentation.ops) {
        if (op.hasSetSlideElements()) {
          final s = p.groups.expand((g) => g.slides).firstWhere((s) => s.id == op.setSlideElements.slideId);
          s.elements
            ..clear()
            ..addAll(op.setSlideElements.elements);
        }
        if (op.hasReplace()) presentations[id] = op.replace;
      }
      if (!r.editPresentation.ops.any((o) => o.hasReplace())) presentations[id] = p;
      revisions[id] = revisions[id]! + 1;
      return Response(done: Done(revision: Int64(revisions[id]!)));
    }
    return super.request(r, timeout: timeout);
  }
}
