import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter/widgets.dart';

import 'tokens.g.dart';

export 'tokens.g.dart';

// Flutter Web paints operator text on a canvas. The booth can have working
// Han fonts while the operator has no access to the external fallback CDN.
const _hanFamily = 'Noto Sans CJK SC';
const displayFontFallback = [...MpFont.display, if (kIsWeb) _hanFamily];
final _hanText = RegExp(r'[\u3000-\u303f\u3400-\u9fff\uf900-\ufaff\uff01-\uffef]+');
bool _hanReady = false;
Future<void>? _pendingHan;

Future<void>? _fontFor(String text, {bool mandarin = false}) {
  if (!kIsWeb || _hanReady || !mandarin && !_hanText.hasMatch(text)) return null;
  return _pendingHan ??= _loadHan();
}

void ensureEditorFont(String text, {bool mandarin = false}) =>
    unawaited(_fontFor(text, mandarin: mandarin));

/// Show the other languages immediately. Painting unavailable glyphs, even
/// for one frame, makes the Web renderer query external fallback fonts.
/// Only the preview waits. Its action, accessible name and cue stay intact.
Widget previewText(String text, Widget Function(String) render) {
  final pending = _fontFor(text);
  if (pending == null) return render(text);
  return FutureBuilder<void>(future: pending, builder: (_, state) =>
    render(state.connectionState == ConnectionState.done ? text : text.replaceAll(_hanText, '…')));
}

Future<void> _loadHan() async {
  try {
    final loader = FontLoader(_hanFamily)
      ..addFont(rootBundle.load('assets/fonts/NotoSansSC-Han.woff2'));
    await loader.load();
    _hanReady = true;
  } catch (_) {
    // Leave system fallback available, and retry on the next edit after a network failure.
  } finally {
    _pendingHan = null;
  }
}

// The fonts myPresenter brings (assets/fonts/curated) are not installed on the operator's computer.
// Flutter loads a family's files when an editor first draws it; the text lays out again then.
Future<Map<String, List<String>>>? _curatedFiles;
final _curatedLoads = <String>{};

void ensureCuratedFont(String family) {
  if (family.isEmpty || !_curatedLoads.add(family)) return;
  unawaited((_curatedFiles ??= _readCurated()).then((files) async {
    final names = files[family];
    if (names == null) return;
    final loader = FontLoader(family);
    for (final name in names) {
      loader.addFont(rootBundle.load('assets/fonts/curated/$name'));
    }
    await loader.load();
  }).catchError((Object _) {
    _curatedLoads.remove(family);
  }));
}

Future<Map<String, List<String>>> _readCurated() async {
  final json = jsonDecode(await rootBundle.loadString('assets/fonts/curated/fonts.json')) as Map<String, dynamic>;
  return {
    for (final f in json['families'] as List)
      (f as Map<String, dynamic>)['family'] as String: [for (final n in f['files'] as List) n as String],
  };
}

/// The design tokens for one window: colours (High Contrast swaps them), heights that grow with the
/// Windows text size, durations that drop to zero when Windows animation effects are off, and the type
/// ramp. Components read only this; nothing hard-codes a colour, size or duration.
class MpTheme extends InheritedWidget {
  const MpTheme({
    super.key,
    required this.textScale,
    required this.reducedMotion,
    required this.highContrast,
    required super.child,
  });

  /// Windows text size, 1 to 2.25 (MediaQuery.textScaler). Text widgets apply it themselves.
  final double textScale;
  final bool reducedMotion;
  final bool highContrast;

  static MpTheme of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MpTheme>()!;

  MpPalette get c => highContrast ? _highContrast : MpPalette.dark;

  /// On flat lists, the normal button hover is almost identical to selection.
  Color get rowHover => highContrast ? c.bgControlHover : c.bgControl;

  Color get destructiveForeground => Color.lerp(c.err, const Color(0xFFFFFFFF), .15)!;
  Color destructiveSurface({required bool pressed, bool selected = false}) =>
      Color.alphaBlend(c.err.withValues(alpha: pressed ? .20 : selected ? .15 : .11), c.bgPanel);

  /// A control or row height: the base plus the growth of one body line (docs/ui/adaptive.md rule 2).
  double height(double base) => base + 20 * (textScale - 1);

  /// A row that stacks a body line and a caption (rundown rows, strip parts, clears): both grow.
  double twoLines(double base) => base + 36 * (textScale - 1);

  Duration dur(Duration d) => reducedMotion ? Duration.zero : d;

  TextStyle _style(double size, double line, FontWeight w, Color color, {bool display = false}) => TextStyle(
    fontFamily: kIsWeb ? 'Inter' : (display ? MpFont.display : MpFont.text).first,
    fontVariations: kIsWeb ? [FontVariation('wght', w.value.toDouble())] : null,
    fontFamilyFallback: [
      ...(display ? MpFont.display : MpFont.text).skip(1),
      if (kIsWeb) _hanFamily,
    ],
    fontSize: size,
    height: line / size,
    fontWeight: w,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );

  TextStyle get caption => _style(MpFont.fsCaption, MpFont.lhCaption, MpFont.wRegular, c.text2);
  TextStyle get label => _style(MpFont.fsCaption, MpFont.lhCaption, MpFont.wStrong, c.text2);
  TextStyle get tile => _style(MpFont.fsTile, MpFont.lhTile, MpFont.wMedium, c.text2);

  /// The words of a slide in the grid, as large as its tile allows.
  TextStyle words(double size, {bool strong = true}) => _style(size, size * MpFont.lhTile / MpFont.fsTile, strong ? MpFont.wStrong : MpFont.wMedium, c.text2);
  TextStyle get body => _style(MpFont.fsBody, MpFont.lhBody, MpFont.wRegular, c.text2);
  TextStyle get bodyStrong => _style(MpFont.fsBody, MpFont.lhBody, MpFont.wStrong, c.text1);
  TextStyle get subtitle => _style(MpFont.fsSubtitle, MpFont.lhSubtitle, MpFont.wStrong, c.text1);
  TextStyle get title => _style(MpFont.fsTitle, MpFont.lhTitle, MpFont.wStrong, c.text1, display: true);

  /// Timers: tabular figures so a running readout does not shimmer.
  TextStyle get readout => _style(
    MpFont.fsReadout,
    MpFont.lhReadout,
    MpFont.wStrong,
    c.text1,
    display: true,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// LIVE and NEXT: the one exception to sentence case and the 600 cap (design-system.md, Type).
  TextStyle get tag =>
      _style(MpFont.fsCaption, MpFont.lhCaption, FontWeight.w700, c.onLive).copyWith(letterSpacing: 0.04 * 12);

  @override
  bool updateShouldNotify(MpTheme old) =>
      old.textScale != textScale || old.reducedMotion != reducedMotion || old.highContrast != highContrast;
}

/// Windows High Contrast: black surfaces, white text and edges; the tally and fault colours keep their
/// meaning. shortcut: fixed colours, not the user's High Contrast theme (Flutter passes only the flag);
/// read the system colours through GetSysColor if an operator needs a specific theme.
final _highContrast = MpPalette.dark.copyWith(
  bgMat: const Color(0xFF000000),
  bgBase: const Color(0xFF000000),
  bgPanel: const Color(0xFF000000),
  bgRaised: const Color(0xFF000000),
  bgControl: const Color(0xFF000000),
  bgControlHover: const Color(0xFF1A1A1A),
  bgControlPress: const Color(0xFF333333),
  strokeSubtle: const Color(0xFF8C8C8C),
  stroke: const Color(0xFFFFFFFF),
  strokeStrong: const Color(0xFFFFFFFF),
  strokeRegion: const Color(0xFFFFFFFF),
  select: const Color(0xFF333333),
  selectStroke: const Color(0xFFFFFFFF),
  text1: const Color(0xFFFFFFFF),
  text2: const Color(0xFFFFFFFF),
  text3: const Color(0xFFFFFFFF),
  text4: const Color(0xFFA6A6A6),
  accent: const Color(0xFF00FFFF),
  accentTint: const Color(0x4000FFFF),
);
