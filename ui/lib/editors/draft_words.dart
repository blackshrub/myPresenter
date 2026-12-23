import '../l10n/strings.dart';
import '../api/pb/api.pbenum.dart' show Entrance, VAlign, RevealDirection, AfterMotion, MotionAmount;
import '../backgrounds/catalog.dart' show backgroundLabel;
import 'entrance.dart';
import 'look_editor.dart' show layerName;
import '../show/output_status.dart' show screenLabel;

/// The words for one waiting change (Drafts.lookChanges, Drafts.stageChanges): a key and up to two
/// values.
String draftWord(S s, String k, [String a = '', String b = '']) => switch (k) {
  'screen' => screenLabel(s, a),
  'rename' => '${s.scrRename}: $a → $b',
  'off' => s.edOff,
  'slides' || 'background' || 'props' || 'messages' || 'announcements' || 'liveVideo' => layerName(s, k),
  'oneStyle' => s.edOneStyle,
  'asDesigned' => s.edAsDesigned,
  'size' => s.edSize,
  'font' => s.edFont,
  'caps' => s.edCaps,
  'colour' => s.edColour,
  'outline' => s.edOutline,
  'position' => s.edPosition,
  _ when k == 'vertical${VAlign.V_ALIGN_TOP.value}' => s.edTop,
  _ when k == 'vertical${VAlign.V_ALIGN_MIDDLE.value}' => s.edPCentre,
  _ when k == 'vertical${VAlign.V_ALIGN_BOTTOM.value}' => s.edBottom,
  'bandPicture' => s.edElBand,
  'none' => s.edBandNone,
  'band' => s.edBand,
  'band0' => s.edBandNone,
  'band1' => s.edBandSoft,
  'band2' => s.edBandSolid,
  'behind' => '${s.scrTextBehind}: ${a == '1' ? s.scrBackdropSoften : s.scrBackdropSlide}',
  'posterDissolve' => '${s.posterTransition} · ${a == '1' ? s.posterFade : s.posterCut}',
  'lyricDefault' => '${s.scrEntranceDefault}: ${a == '1' ? s.segActive : s.edOff}',
  'songProfile' => s.songProfile,
  'motionShared' => s.motionShared,
  'entranceTime' => '${s.scrEntranceDuration}: ${a == '0' ? s.layoutUseDefault : entranceSeconds(s, int.parse(a))}',
  'entranceAround' => '${s.motionAround}: ${a.isEmpty ? s.layoutUseDefault : '$a%'}',
  'entranceOrder' => '${s.scrEntranceOrder}: ${orderName(s, RevealDirection.values[int.parse(a)])}',
  'entranceAfter' => [
    '${s.scrEntranceAfter}: ${motionName(s, AfterMotion.values[int.parse(a)])}',
    if (a != '0') amountName(s, MotionAmount.values[int.parse(b)]),
  ].join(' · '),
  'entrance' => '${s.scrEntrance}: ${entranceName(s, Entrance.valueOf(int.tryParse(a) ?? 0))}',
  'lookBg' => '${s.scrLookBackground}: ${a.isEmpty ? s.scrNone : b.isNotEmpty ? b : backgroundLabel(s, a, const [])}',
  'elements' => '${s.edElements}: $a → $b',
  'element' => '#${(int.tryParse(a) ?? 0) + 1}',
  _ => k,
};
