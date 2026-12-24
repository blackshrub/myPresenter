// This is a generated file - do not edit.
//
// Generated from mypresenter/api/v1/api.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

class LyricReferenceStatus extends $pb.ProtobufEnum {
  static const LyricReferenceStatus LYRIC_REFERENCE_STATUS_UNSPECIFIED =
      LyricReferenceStatus._(
          0, _omitEnumNames ? '' : 'LYRIC_REFERENCE_STATUS_UNSPECIFIED');
  static const LyricReferenceStatus LYRIC_REFERENCE_STATUS_MATCHED =
      LyricReferenceStatus._(
          1, _omitEnumNames ? '' : 'LYRIC_REFERENCE_STATUS_MATCHED');
  static const LyricReferenceStatus LYRIC_REFERENCE_STATUS_NO_MATCH =
      LyricReferenceStatus._(
          2, _omitEnumNames ? '' : 'LYRIC_REFERENCE_STATUS_NO_MATCH');
  static const LyricReferenceStatus LYRIC_REFERENCE_STATUS_UNAVAILABLE =
      LyricReferenceStatus._(
          3, _omitEnumNames ? '' : 'LYRIC_REFERENCE_STATUS_UNAVAILABLE');

  static const $core.List<LyricReferenceStatus> values = <LyricReferenceStatus>[
    LYRIC_REFERENCE_STATUS_UNSPECIFIED,
    LYRIC_REFERENCE_STATUS_MATCHED,
    LYRIC_REFERENCE_STATUS_NO_MATCH,
    LYRIC_REFERENCE_STATUS_UNAVAILABLE,
  ];

  static final $core.List<LyricReferenceStatus?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static LyricReferenceStatus? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const LyricReferenceStatus._(super.value, super.name);
}

class HelpProblem extends $pb.ProtobufEnum {
  static const HelpProblem HELP_PROBLEM_NONE =
      HelpProblem._(0, _omitEnumNames ? '' : 'HELP_PROBLEM_NONE');
  static const HelpProblem HELP_PROBLEM_NO_KEY =
      HelpProblem._(1, _omitEnumNames ? '' : 'HELP_PROBLEM_NO_KEY');
  static const HelpProblem HELP_PROBLEM_OFFLINE =
      HelpProblem._(2, _omitEnumNames ? '' : 'HELP_PROBLEM_OFFLINE');
  static const HelpProblem HELP_PROBLEM_RATE_LIMITED =
      HelpProblem._(3, _omitEnumNames ? '' : 'HELP_PROBLEM_RATE_LIMITED');
  static const HelpProblem HELP_PROBLEM_BUSY =
      HelpProblem._(4, _omitEnumNames ? '' : 'HELP_PROBLEM_BUSY');
  static const HelpProblem HELP_PROBLEM_KEY_REJECTED =
      HelpProblem._(5, _omitEnumNames ? '' : 'HELP_PROBLEM_KEY_REJECTED');
  static const HelpProblem HELP_PROBLEM_FAILED =
      HelpProblem._(6, _omitEnumNames ? '' : 'HELP_PROBLEM_FAILED');

  static const $core.List<HelpProblem> values = <HelpProblem>[
    HELP_PROBLEM_NONE,
    HELP_PROBLEM_NO_KEY,
    HELP_PROBLEM_OFFLINE,
    HELP_PROBLEM_RATE_LIMITED,
    HELP_PROBLEM_BUSY,
    HELP_PROBLEM_KEY_REJECTED,
    HELP_PROBLEM_FAILED,
  ];

  static final $core.List<HelpProblem?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static HelpProblem? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HelpProblem._(super.value, super.name);
}

class HelpActionKind extends $pb.ProtobufEnum {
  static const HelpActionKind HELP_ACTION_KIND_UNSPECIFIED =
      HelpActionKind._(0, _omitEnumNames ? '' : 'HELP_ACTION_KIND_UNSPECIFIED');
  static const HelpActionKind HELP_ACTION_KIND_SET_LOOK =
      HelpActionKind._(1, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SET_LOOK');
  static const HelpActionKind HELP_ACTION_KIND_SET_STAGE_LAYOUT =
      HelpActionKind._(
          2, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SET_STAGE_LAYOUT');
  static const HelpActionKind HELP_ACTION_KIND_ADD_SCRIPTURE = HelpActionKind._(
      3, _omitEnumNames ? '' : 'HELP_ACTION_KIND_ADD_SCRIPTURE');
  static const HelpActionKind HELP_ACTION_KIND_ADD_ITEM =
      HelpActionKind._(4, _omitEnumNames ? '' : 'HELP_ACTION_KIND_ADD_ITEM');
  static const HelpActionKind HELP_ACTION_KIND_MOVE_ITEM =
      HelpActionKind._(5, _omitEnumNames ? '' : 'HELP_ACTION_KIND_MOVE_ITEM');
  static const HelpActionKind HELP_ACTION_KIND_REMOVE_ITEM =
      HelpActionKind._(6, _omitEnumNames ? '' : 'HELP_ACTION_KIND_REMOVE_ITEM');
  static const HelpActionKind HELP_ACTION_KIND_ACCEPT_SPELLING =
      HelpActionKind._(
          7, _omitEnumNames ? '' : 'HELP_ACTION_KIND_ACCEPT_SPELLING');
  static const HelpActionKind HELP_ACTION_KIND_REJECT_SPELLING =
      HelpActionKind._(
          8, _omitEnumNames ? '' : 'HELP_ACTION_KIND_REJECT_SPELLING');
  static const HelpActionKind HELP_ACTION_KIND_SET_TEXT =
      HelpActionKind._(9, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SET_TEXT');
  static const HelpActionKind HELP_ACTION_KIND_SET_SETTING = HelpActionKind._(
      10, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SET_SETTING');
  static const HelpActionKind HELP_ACTION_KIND_START_TIMER = HelpActionKind._(
      11, _omitEnumNames ? '' : 'HELP_ACTION_KIND_START_TIMER');
  static const HelpActionKind HELP_ACTION_KIND_RESET_TIMER = HelpActionKind._(
      12, _omitEnumNames ? '' : 'HELP_ACTION_KIND_RESET_TIMER');
  static const HelpActionKind HELP_ACTION_KIND_STAGE_MESSAGE = HelpActionKind._(
      13, _omitEnumNames ? '' : 'HELP_ACTION_KIND_STAGE_MESSAGE');
  static const HelpActionKind HELP_ACTION_KIND_SHOW_SLIDE =
      HelpActionKind._(14, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SHOW_SLIDE');
  static const HelpActionKind HELP_ACTION_KIND_UNDO =
      HelpActionKind._(15, _omitEnumNames ? '' : 'HELP_ACTION_KIND_UNDO');
  static const HelpActionKind HELP_ACTION_KIND_PREVIOUS =
      HelpActionKind._(16, _omitEnumNames ? '' : 'HELP_ACTION_KIND_PREVIOUS');
  static const HelpActionKind HELP_ACTION_KIND_AUTO_LOOK =
      HelpActionKind._(17, _omitEnumNames ? '' : 'HELP_ACTION_KIND_AUTO_LOOK');
  static const HelpActionKind HELP_ACTION_KIND_AUTO_STAGE_LAYOUT =
      HelpActionKind._(
          18, _omitEnumNames ? '' : 'HELP_ACTION_KIND_AUTO_STAGE_LAYOUT');
  static const HelpActionKind HELP_ACTION_KIND_SET_DISPLAY_PRESET =
      HelpActionKind._(
          19, _omitEnumNames ? '' : 'HELP_ACTION_KIND_SET_DISPLAY_PRESET');
  static const HelpActionKind HELP_ACTION_KIND_AUTO_DISPLAY_PRESET =
      HelpActionKind._(
          20, _omitEnumNames ? '' : 'HELP_ACTION_KIND_AUTO_DISPLAY_PRESET');

  static const $core.List<HelpActionKind> values = <HelpActionKind>[
    HELP_ACTION_KIND_UNSPECIFIED,
    HELP_ACTION_KIND_SET_LOOK,
    HELP_ACTION_KIND_SET_STAGE_LAYOUT,
    HELP_ACTION_KIND_ADD_SCRIPTURE,
    HELP_ACTION_KIND_ADD_ITEM,
    HELP_ACTION_KIND_MOVE_ITEM,
    HELP_ACTION_KIND_REMOVE_ITEM,
    HELP_ACTION_KIND_ACCEPT_SPELLING,
    HELP_ACTION_KIND_REJECT_SPELLING,
    HELP_ACTION_KIND_SET_TEXT,
    HELP_ACTION_KIND_SET_SETTING,
    HELP_ACTION_KIND_START_TIMER,
    HELP_ACTION_KIND_RESET_TIMER,
    HELP_ACTION_KIND_STAGE_MESSAGE,
    HELP_ACTION_KIND_SHOW_SLIDE,
    HELP_ACTION_KIND_UNDO,
    HELP_ACTION_KIND_PREVIOUS,
    HELP_ACTION_KIND_AUTO_LOOK,
    HELP_ACTION_KIND_AUTO_STAGE_LAYOUT,
    HELP_ACTION_KIND_SET_DISPLAY_PRESET,
    HELP_ACTION_KIND_AUTO_DISPLAY_PRESET,
  ];

  static final $core.List<HelpActionKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 20);
  static HelpActionKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HelpActionKind._(super.value, super.name);
}

class HelpSymptom extends $pb.ProtobufEnum {
  static const HelpSymptom HELP_SYMPTOM_UNSPECIFIED =
      HelpSymptom._(0, _omitEnumNames ? '' : 'HELP_SYMPTOM_UNSPECIFIED');
  static const HelpSymptom HELP_SYMPTOM_BLACK =
      HelpSymptom._(1, _omitEnumNames ? '' : 'HELP_SYMPTOM_BLACK');
  static const HelpSymptom HELP_SYMPTOM_LYRICS =
      HelpSymptom._(2, _omitEnumNames ? '' : 'HELP_SYMPTOM_LYRICS');
  static const HelpSymptom HELP_SYMPTOM_SOUND =
      HelpSymptom._(3, _omitEnumNames ? '' : 'HELP_SYMPTOM_SOUND');
  static const HelpSymptom HELP_SYMPTOM_WRONG_SLIDE =
      HelpSymptom._(4, _omitEnumNames ? '' : 'HELP_SYMPTOM_WRONG_SLIDE');
  static const HelpSymptom HELP_SYMPTOM_STAGE =
      HelpSymptom._(5, _omitEnumNames ? '' : 'HELP_SYMPTOM_STAGE');
  static const HelpSymptom HELP_SYMPTOM_FROZEN =
      HelpSymptom._(6, _omitEnumNames ? '' : 'HELP_SYMPTOM_FROZEN');

  static const $core.List<HelpSymptom> values = <HelpSymptom>[
    HELP_SYMPTOM_UNSPECIFIED,
    HELP_SYMPTOM_BLACK,
    HELP_SYMPTOM_LYRICS,
    HELP_SYMPTOM_SOUND,
    HELP_SYMPTOM_WRONG_SLIDE,
    HELP_SYMPTOM_STAGE,
    HELP_SYMPTOM_FROZEN,
  ];

  static final $core.List<HelpSymptom?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static HelpSymptom? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HelpSymptom._(super.value, super.name);
}

class HelpCauseKind extends $pb.ProtobufEnum {
  static const HelpCauseKind HELP_CAUSE_KIND_UNSPECIFIED =
      HelpCauseKind._(0, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_UNSPECIFIED');
  static const HelpCauseKind HELP_CAUSE_KIND_SLIDE_CLEARED =
      HelpCauseKind._(1, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_SLIDE_CLEARED');
  static const HelpCauseKind HELP_CAUSE_KIND_NOTHING_ON_AIR = HelpCauseKind._(
      2, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NOTHING_ON_AIR');
  static const HelpCauseKind HELP_CAUSE_KIND_LOOK_HIDES =
      HelpCauseKind._(3, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_LOOK_HIDES');
  static const HelpCauseKind HELP_CAUSE_KIND_NO_RECEIVER =
      HelpCauseKind._(4, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NO_RECEIVER');
  static const HelpCauseKind HELP_CAUSE_KIND_NOT_ON_PROGRAM = HelpCauseKind._(
      5, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NOT_ON_PROGRAM');
  static const HelpCauseKind HELP_CAUSE_KIND_NO_DEVICE =
      HelpCauseKind._(6, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NO_DEVICE');
  static const HelpCauseKind HELP_CAUSE_KIND_DEVICE_MISSING = HelpCauseKind._(
      7, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_DEVICE_MISSING');
  static const HelpCauseKind HELP_CAUSE_KIND_GAIN_LOW =
      HelpCauseKind._(8, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_GAIN_LOW');
  static const HelpCauseKind HELP_CAUSE_KIND_AUDIO_CLEARED =
      HelpCauseKind._(9, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_AUDIO_CLEARED');
  static const HelpCauseKind HELP_CAUSE_KIND_NOTHING_SOUNDING = HelpCauseKind._(
      10, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NOTHING_SOUNDING');
  static const HelpCauseKind HELP_CAUSE_KIND_ON_AIR =
      HelpCauseKind._(11, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_ON_AIR');
  static const HelpCauseKind HELP_CAUSE_KIND_STAGE_EMPTY =
      HelpCauseKind._(12, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_STAGE_EMPTY');
  static const HelpCauseKind HELP_CAUSE_KIND_NO_STAGE =
      HelpCauseKind._(13, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_NO_STAGE');
  static const HelpCauseKind HELP_CAUSE_KIND_LAYOUT_CLEARED = HelpCauseKind._(
      14, _omitEnumNames ? '' : 'HELP_CAUSE_KIND_LAYOUT_CLEARED');

  static const $core.List<HelpCauseKind> values = <HelpCauseKind>[
    HELP_CAUSE_KIND_UNSPECIFIED,
    HELP_CAUSE_KIND_SLIDE_CLEARED,
    HELP_CAUSE_KIND_NOTHING_ON_AIR,
    HELP_CAUSE_KIND_LOOK_HIDES,
    HELP_CAUSE_KIND_NO_RECEIVER,
    HELP_CAUSE_KIND_NOT_ON_PROGRAM,
    HELP_CAUSE_KIND_NO_DEVICE,
    HELP_CAUSE_KIND_DEVICE_MISSING,
    HELP_CAUSE_KIND_GAIN_LOW,
    HELP_CAUSE_KIND_AUDIO_CLEARED,
    HELP_CAUSE_KIND_NOTHING_SOUNDING,
    HELP_CAUSE_KIND_ON_AIR,
    HELP_CAUSE_KIND_STAGE_EMPTY,
    HELP_CAUSE_KIND_NO_STAGE,
    HELP_CAUSE_KIND_LAYOUT_CLEARED,
  ];

  static final $core.List<HelpCauseKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 14);
  static HelpCauseKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HelpCauseKind._(super.value, super.name);
}

class CheckKind extends $pb.ProtobufEnum {
  static const CheckKind CHECK_KIND_UNSPECIFIED =
      CheckKind._(0, _omitEnumNames ? '' : 'CHECK_KIND_UNSPECIFIED');
  static const CheckKind CHECK_KIND_LOWER_THIRD_WRAP =
      CheckKind._(1, _omitEnumNames ? '' : 'CHECK_KIND_LOWER_THIRD_WRAP');
  static const CheckKind CHECK_KIND_OUTSIDE_SAFE_AREA =
      CheckKind._(2, _omitEnumNames ? '' : 'CHECK_KIND_OUTSIDE_SAFE_AREA');
  static const CheckKind CHECK_KIND_UNDER_LED_MASK =
      CheckKind._(3, _omitEnumNames ? '' : 'CHECK_KIND_UNDER_LED_MASK');
  static const CheckKind CHECK_KIND_LOW_CONTRAST =
      CheckKind._(4, _omitEnumNames ? '' : 'CHECK_KIND_LOW_CONTRAST');
  static const CheckKind CHECK_KIND_MEDIA_MISSING =
      CheckKind._(5, _omitEnumNames ? '' : 'CHECK_KIND_MEDIA_MISSING');
  static const CheckKind CHECK_KIND_FONT_MISSING =
      CheckKind._(6, _omitEnumNames ? '' : 'CHECK_KIND_FONT_MISSING');
  static const CheckKind CHECK_KIND_DECK_MAY_DIFFER =
      CheckKind._(7, _omitEnumNames ? '' : 'CHECK_KIND_DECK_MAY_DIFFER');
  static const CheckKind CHECK_KIND_STAGE_SCREEN_MISSING =
      CheckKind._(8, _omitEnumNames ? '' : 'CHECK_KIND_STAGE_SCREEN_MISSING');
  static const CheckKind CHECK_KIND_MEDIA_DECODE =
      CheckKind._(9, _omitEnumNames ? '' : 'CHECK_KIND_MEDIA_DECODE');
  static const CheckKind CHECK_KIND_MEDIA_RANGE =
      CheckKind._(10, _omitEnumNames ? '' : 'CHECK_KIND_MEDIA_RANGE');
  static const CheckKind CHECK_KIND_COUNTDOWN_START =
      CheckKind._(11, _omitEnumNames ? '' : 'CHECK_KIND_COUNTDOWN_START');
  static const CheckKind CHECK_KIND_TEXT_FLOOR =
      CheckKind._(12, _omitEnumNames ? '' : 'CHECK_KIND_TEXT_FLOOR');
  static const CheckKind CHECK_KIND_LYRICS_UNCHECKED =
      CheckKind._(13, _omitEnumNames ? '' : 'CHECK_KIND_LYRICS_UNCHECKED');
  static const CheckKind CHECK_KIND_MUSIC_DOWNLOADING =
      CheckKind._(14, _omitEnumNames ? '' : 'CHECK_KIND_MUSIC_DOWNLOADING');
  static const CheckKind CHECK_KIND_MUSIC_FAILED =
      CheckKind._(15, _omitEnumNames ? '' : 'CHECK_KIND_MUSIC_FAILED');
  static const CheckKind CHECK_KIND_CAMERA_SILENT =
      CheckKind._(16, _omitEnumNames ? '' : 'CHECK_KIND_CAMERA_SILENT');

  static const $core.List<CheckKind> values = <CheckKind>[
    CHECK_KIND_UNSPECIFIED,
    CHECK_KIND_LOWER_THIRD_WRAP,
    CHECK_KIND_OUTSIDE_SAFE_AREA,
    CHECK_KIND_UNDER_LED_MASK,
    CHECK_KIND_LOW_CONTRAST,
    CHECK_KIND_MEDIA_MISSING,
    CHECK_KIND_FONT_MISSING,
    CHECK_KIND_DECK_MAY_DIFFER,
    CHECK_KIND_STAGE_SCREEN_MISSING,
    CHECK_KIND_MEDIA_DECODE,
    CHECK_KIND_MEDIA_RANGE,
    CHECK_KIND_COUNTDOWN_START,
    CHECK_KIND_TEXT_FLOOR,
    CHECK_KIND_LYRICS_UNCHECKED,
    CHECK_KIND_MUSIC_DOWNLOADING,
    CHECK_KIND_MUSIC_FAILED,
    CHECK_KIND_CAMERA_SILENT,
  ];

  static final $core.List<CheckKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 16);
  static CheckKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CheckKind._(super.value, super.name);
}

class KeyColor extends $pb.ProtobufEnum {
  static const KeyColor KEY_COLOR_OFF =
      KeyColor._(0, _omitEnumNames ? '' : 'KEY_COLOR_OFF');
  static const KeyColor KEY_COLOR_BLACK =
      KeyColor._(1, _omitEnumNames ? '' : 'KEY_COLOR_BLACK');
  static const KeyColor KEY_COLOR_GREEN =
      KeyColor._(2, _omitEnumNames ? '' : 'KEY_COLOR_GREEN');

  static const $core.List<KeyColor> values = <KeyColor>[
    KEY_COLOR_OFF,
    KEY_COLOR_BLACK,
    KEY_COLOR_GREEN,
  ];

  static final $core.List<KeyColor?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static KeyColor? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const KeyColor._(super.value, super.name);
}

class ErrorCode extends $pb.ProtobufEnum {
  static const ErrorCode ERROR_CODE_UNSPECIFIED =
      ErrorCode._(0, _omitEnumNames ? '' : 'ERROR_CODE_UNSPECIFIED');
  static const ErrorCode ERROR_CODE_BAD_REQUEST =
      ErrorCode._(1, _omitEnumNames ? '' : 'ERROR_CODE_BAD_REQUEST');
  static const ErrorCode ERROR_CODE_UNSUPPORTED_PROTOCOL =
      ErrorCode._(2, _omitEnumNames ? '' : 'ERROR_CODE_UNSUPPORTED_PROTOCOL');
  static const ErrorCode ERROR_CODE_NOT_FOUND =
      ErrorCode._(3, _omitEnumNames ? '' : 'ERROR_CODE_NOT_FOUND');
  static const ErrorCode ERROR_CODE_STALE_REVISION =
      ErrorCode._(4, _omitEnumNames ? '' : 'ERROR_CODE_STALE_REVISION');
  static const ErrorCode ERROR_CODE_CORE_UNAVAILABLE =
      ErrorCode._(5, _omitEnumNames ? '' : 'ERROR_CODE_CORE_UNAVAILABLE');
  static const ErrorCode ERROR_CODE_REJECTED =
      ErrorCode._(6, _omitEnumNames ? '' : 'ERROR_CODE_REJECTED');
  static const ErrorCode ERROR_CODE_UNAUTHORIZED =
      ErrorCode._(7, _omitEnumNames ? '' : 'ERROR_CODE_UNAUTHORIZED');
  static const ErrorCode ERROR_CODE_CONFIRM_MEANING_CHANGE =
      ErrorCode._(8, _omitEnumNames ? '' : 'ERROR_CODE_CONFIRM_MEANING_CHANGE');
  static const ErrorCode ERROR_CODE_CHECK_DEFERRED =
      ErrorCode._(9, _omitEnumNames ? '' : 'ERROR_CODE_CHECK_DEFERRED');
  static const ErrorCode ERROR_CODE_SAVE_FAILED =
      ErrorCode._(10, _omitEnumNames ? '' : 'ERROR_CODE_SAVE_FAILED');

  static const $core.List<ErrorCode> values = <ErrorCode>[
    ERROR_CODE_UNSPECIFIED,
    ERROR_CODE_BAD_REQUEST,
    ERROR_CODE_UNSUPPORTED_PROTOCOL,
    ERROR_CODE_NOT_FOUND,
    ERROR_CODE_STALE_REVISION,
    ERROR_CODE_CORE_UNAVAILABLE,
    ERROR_CODE_REJECTED,
    ERROR_CODE_UNAUTHORIZED,
    ERROR_CODE_CONFIRM_MEANING_CHANGE,
    ERROR_CODE_CHECK_DEFERRED,
    ERROR_CODE_SAVE_FAILED,
  ];

  static final $core.List<ErrorCode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 10);
  static ErrorCode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ErrorCode._(super.value, super.name);
}

class BandKind extends $pb.ProtobufEnum {
  static const BandKind BAND_KIND_NONE =
      BandKind._(0, _omitEnumNames ? '' : 'BAND_KIND_NONE');
  static const BandKind BAND_KIND_SOFT =
      BandKind._(1, _omitEnumNames ? '' : 'BAND_KIND_SOFT');
  static const BandKind BAND_KIND_SOLID =
      BandKind._(2, _omitEnumNames ? '' : 'BAND_KIND_SOLID');
  static const BandKind BAND_KIND_GLASS =
      BandKind._(3, _omitEnumNames ? '' : 'BAND_KIND_GLASS');
  static const BandKind BAND_KIND_RIBBON =
      BandKind._(4, _omitEnumNames ? '' : 'BAND_KIND_RIBBON');

  static const $core.List<BandKind> values = <BandKind>[
    BAND_KIND_NONE,
    BAND_KIND_SOFT,
    BAND_KIND_SOLID,
    BAND_KIND_GLASS,
    BAND_KIND_RIBBON,
  ];

  static final $core.List<BandKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static BandKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BandKind._(super.value, super.name);
}

/// What one of myPresenter's own fonts suits (1.77). UNSPECIFIED: a font of this computer only.
class FontGroup extends $pb.ProtobufEnum {
  static const FontGroup FONT_GROUP_UNSPECIFIED =
      FontGroup._(0, _omitEnumNames ? '' : 'FONT_GROUP_UNSPECIFIED');
  static const FontGroup FONT_GROUP_LYRICS =
      FontGroup._(1, _omitEnumNames ? '' : 'FONT_GROUP_LYRICS');
  static const FontGroup FONT_GROUP_TITLES =
      FontGroup._(2, _omitEnumNames ? '' : 'FONT_GROUP_TITLES');
  static const FontGroup FONT_GROUP_VERSES =
      FontGroup._(3, _omitEnumNames ? '' : 'FONT_GROUP_VERSES');

  static const $core.List<FontGroup> values = <FontGroup>[
    FONT_GROUP_UNSPECIFIED,
    FONT_GROUP_LYRICS,
    FONT_GROUP_TITLES,
    FONT_GROUP_VERSES,
  ];

  static final $core.List<FontGroup?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static FontGroup? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FontGroup._(super.value, super.name);
}

class TextBackdrop extends $pb.ProtobufEnum {
  static const TextBackdrop TEXT_BACKDROP_SLIDE =
      TextBackdrop._(0, _omitEnumNames ? '' : 'TEXT_BACKDROP_SLIDE');
  static const TextBackdrop TEXT_BACKDROP_SOFTEN =
      TextBackdrop._(1, _omitEnumNames ? '' : 'TEXT_BACKDROP_SOFTEN');

  static const $core.List<TextBackdrop> values = <TextBackdrop>[
    TEXT_BACKDROP_SLIDE,
    TEXT_BACKDROP_SOFTEN,
  ];

  static final $core.List<TextBackdrop?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static TextBackdrop? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TextBackdrop._(super.value, super.name);
}

class Entrance extends $pb.ProtobufEnum {
  static const Entrance ENTRANCE_NONE =
      Entrance._(0, _omitEnumNames ? '' : 'ENTRANCE_NONE');
  static const Entrance ENTRANCE_FADE =
      Entrance._(1, _omitEnumNames ? '' : 'ENTRANCE_FADE');
  static const Entrance ENTRANCE_RISE =
      Entrance._(2, _omitEnumNames ? '' : 'ENTRANCE_RISE');

  /// 1.48. Stagger the audience text, keeping the total entrance time bounded.
  static const Entrance ENTRANCE_LINES =
      Entrance._(3, _omitEnumNames ? '' : 'ENTRANCE_LINES');
  static const Entrance ENTRANCE_WORDS =
      Entrance._(4, _omitEnumNames ? '' : 'ENTRANCE_WORDS');
  static const Entrance ENTRANCE_CHARACTERS =
      Entrance._(5, _omitEnumNames ? '' : 'ENTRANCE_CHARACTERS');
  static const Entrance ENTRANCE_OFF =
      Entrance._(6, _omitEnumNames ? '' : 'ENTRANCE_OFF');

  /// 1.80. Same duration, direction and optional follow-up motion as lines/words/characters.
  static const Entrance ENTRANCE_FOCUS_CHARACTERS =
      Entrance._(7, _omitEnumNames ? '' : 'ENTRANCE_FOCUS_CHARACTERS');
  static const Entrance ENTRANCE_FOCUS_WORDS =
      Entrance._(8, _omitEnumNames ? '' : 'ENTRANCE_FOCUS_WORDS');
  static const Entrance ENTRANCE_POP_WORDS =
      Entrance._(9, _omitEnumNames ? '' : 'ENTRANCE_POP_WORDS');
  static const Entrance ENTRANCE_WAVE_CHARACTERS =
      Entrance._(10, _omitEnumNames ? '' : 'ENTRANCE_WAVE_CHARACTERS');
  static const Entrance ENTRANCE_SLIDE_LINES =
      Entrance._(11, _omitEnumNames ? '' : 'ENTRANCE_SLIDE_LINES');
  static const Entrance ENTRANCE_ZOOM_LINES =
      Entrance._(12, _omitEnumNames ? '' : 'ENTRANCE_ZOOM_LINES');
  static const Entrance ENTRANCE_LIGHT_SWEEP =
      Entrance._(13, _omitEnumNames ? '' : 'ENTRANCE_LIGHT_SWEEP');
  static const Entrance ENTRANCE_UNVEIL_LINES =
      Entrance._(14, _omitEnumNames ? '' : 'ENTRANCE_UNVEIL_LINES');
  static const Entrance ENTRANCE_CURTAIN_LINES =
      Entrance._(15, _omitEnumNames ? '' : 'ENTRANCE_CURTAIN_LINES');
  static const Entrance ENTRANCE_GATHER_LINES =
      Entrance._(16, _omitEnumNames ? '' : 'ENTRANCE_GATHER_LINES');
  static const Entrance ENTRANCE_CASCADE_LETTERS =
      Entrance._(17, _omitEnumNames ? '' : 'ENTRANCE_CASCADE_LETTERS');
  static const Entrance ENTRANCE_SWING_WORDS =
      Entrance._(18, _omitEnumNames ? '' : 'ENTRANCE_SWING_WORDS');
  static const Entrance ENTRANCE_BOUNCE_WORDS =
      Entrance._(19, _omitEnumNames ? '' : 'ENTRANCE_BOUNCE_WORDS');
  static const Entrance ENTRANCE_FOLD_WORDS =
      Entrance._(20, _omitEnumNames ? '' : 'ENTRANCE_FOLD_WORDS');
  static const Entrance ENTRANCE_SCATTER_LETTERS =
      Entrance._(21, _omitEnumNames ? '' : 'ENTRANCE_SCATTER_LETTERS');
  static const Entrance ENTRANCE_ELASTIC_LINES =
      Entrance._(22, _omitEnumNames ? '' : 'ENTRANCE_ELASTIC_LINES');

  /// 1.83. The lyric before and after stay on screen, small and dim. A cue rolls the column.
  /// Uses the duration only. A broadcast output rolls the lyric without its neighbours.
  static const Entrance ENTRANCE_CAROUSEL =
      Entrance._(23, _omitEnumNames ? '' : 'ENTRANCE_CAROUSEL');

  static const $core.List<Entrance> values = <Entrance>[
    ENTRANCE_NONE,
    ENTRANCE_FADE,
    ENTRANCE_RISE,
    ENTRANCE_LINES,
    ENTRANCE_WORDS,
    ENTRANCE_CHARACTERS,
    ENTRANCE_OFF,
    ENTRANCE_FOCUS_CHARACTERS,
    ENTRANCE_FOCUS_WORDS,
    ENTRANCE_POP_WORDS,
    ENTRANCE_WAVE_CHARACTERS,
    ENTRANCE_SLIDE_LINES,
    ENTRANCE_ZOOM_LINES,
    ENTRANCE_LIGHT_SWEEP,
    ENTRANCE_UNVEIL_LINES,
    ENTRANCE_CURTAIN_LINES,
    ENTRANCE_GATHER_LINES,
    ENTRANCE_CASCADE_LETTERS,
    ENTRANCE_SWING_WORDS,
    ENTRANCE_BOUNCE_WORDS,
    ENTRANCE_FOLD_WORDS,
    ENTRANCE_SCATTER_LETTERS,
    ENTRANCE_ELASTIC_LINES,
    ENTRANCE_CAROUSEL,
  ];

  static final $core.List<Entrance?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 23);
  static Entrance? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Entrance._(super.value, super.name);
}

class RevealDirection extends $pb.ProtobufEnum {
  static const RevealDirection REVEAL_DIRECTION_START =
      RevealDirection._(0, _omitEnumNames ? '' : 'REVEAL_DIRECTION_START');
  static const RevealDirection REVEAL_DIRECTION_CENTER =
      RevealDirection._(1, _omitEnumNames ? '' : 'REVEAL_DIRECTION_CENTER');
  static const RevealDirection REVEAL_DIRECTION_END =
      RevealDirection._(2, _omitEnumNames ? '' : 'REVEAL_DIRECTION_END');

  static const $core.List<RevealDirection> values = <RevealDirection>[
    REVEAL_DIRECTION_START,
    REVEAL_DIRECTION_CENTER,
    REVEAL_DIRECTION_END,
  ];

  static final $core.List<RevealDirection?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static RevealDirection? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RevealDirection._(super.value, super.name);
}

class AfterMotion extends $pb.ProtobufEnum {
  static const AfterMotion AFTER_MOTION_NONE =
      AfterMotion._(0, _omitEnumNames ? '' : 'AFTER_MOTION_NONE');
  static const AfterMotion AFTER_MOTION_GROW =
      AfterMotion._(1, _omitEnumNames ? '' : 'AFTER_MOTION_GROW');
  static const AfterMotion AFTER_MOTION_SHRINK =
      AfterMotion._(2, _omitEnumNames ? '' : 'AFTER_MOTION_SHRINK');
  static const AfterMotion AFTER_MOTION_UP =
      AfterMotion._(3, _omitEnumNames ? '' : 'AFTER_MOTION_UP');
  static const AfterMotion AFTER_MOTION_DOWN =
      AfterMotion._(4, _omitEnumNames ? '' : 'AFTER_MOTION_DOWN');

  static const $core.List<AfterMotion> values = <AfterMotion>[
    AFTER_MOTION_NONE,
    AFTER_MOTION_GROW,
    AFTER_MOTION_SHRINK,
    AFTER_MOTION_UP,
    AFTER_MOTION_DOWN,
  ];

  static final $core.List<AfterMotion?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static AfterMotion? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AfterMotion._(super.value, super.name);
}

class MotionAmount extends $pb.ProtobufEnum {
  static const MotionAmount MOTION_AMOUNT_SUBTLE =
      MotionAmount._(0, _omitEnumNames ? '' : 'MOTION_AMOUNT_SUBTLE');
  static const MotionAmount MOTION_AMOUNT_STANDARD =
      MotionAmount._(1, _omitEnumNames ? '' : 'MOTION_AMOUNT_STANDARD');
  static const MotionAmount MOTION_AMOUNT_DRAMATIC =
      MotionAmount._(2, _omitEnumNames ? '' : 'MOTION_AMOUNT_DRAMATIC');

  static const $core.List<MotionAmount> values = <MotionAmount>[
    MOTION_AMOUNT_SUBTLE,
    MOTION_AMOUNT_STANDARD,
    MOTION_AMOUNT_DRAMATIC,
  ];

  static final $core.List<MotionAmount?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MotionAmount? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MotionAmount._(super.value, super.name);
}

class LaptopState extends $pb.ProtobufEnum {
  static const LaptopState LAPTOP_STATE_WAITING =
      LaptopState._(0, _omitEnumNames ? '' : 'LAPTOP_STATE_WAITING');
  static const LaptopState LAPTOP_STATE_CONNECTING =
      LaptopState._(1, _omitEnumNames ? '' : 'LAPTOP_STATE_CONNECTING');
  static const LaptopState LAPTOP_STATE_CONNECTED =
      LaptopState._(2, _omitEnumNames ? '' : 'LAPTOP_STATE_CONNECTED');

  static const $core.List<LaptopState> values = <LaptopState>[
    LAPTOP_STATE_WAITING,
    LAPTOP_STATE_CONNECTING,
    LAPTOP_STATE_CONNECTED,
  ];

  static final $core.List<LaptopState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static LaptopState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const LaptopState._(super.value, super.name);
}

/// What a slide shows, for the automatic look and stage layouts (app terms, not look names).
class ContentKind extends $pb.ProtobufEnum {
  static const ContentKind CONTENT_KIND_UNSPECIFIED =
      ContentKind._(0, _omitEnumNames ? '' : 'CONTENT_KIND_UNSPECIFIED');
  static const ContentKind CONTENT_KIND_FULL_PICTURE =
      ContentKind._(1, _omitEnumNames ? '' : 'CONTENT_KIND_FULL_PICTURE');
  static const ContentKind CONTENT_KIND_LYRICS =
      ContentKind._(2, _omitEnumNames ? '' : 'CONTENT_KIND_LYRICS');
  static const ContentKind CONTENT_KIND_SCRIPTURE =
      ContentKind._(3, _omitEnumNames ? '' : 'CONTENT_KIND_SCRIPTURE');
  static const ContentKind CONTENT_KIND_PRESENTATION =
      ContentKind._(4, _omitEnumNames ? '' : 'CONTENT_KIND_PRESENTATION');

  static const $core.List<ContentKind> values = <ContentKind>[
    CONTENT_KIND_UNSPECIFIED,
    CONTENT_KIND_FULL_PICTURE,
    CONTENT_KIND_LYRICS,
    CONTENT_KIND_SCRIPTURE,
    CONTENT_KIND_PRESENTATION,
  ];

  static final $core.List<ContentKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ContentKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ContentKind._(super.value, super.name);
}

class Layer extends $pb.ProtobufEnum {
  static const Layer LAYER_UNSPECIFIED =
      Layer._(0, _omitEnumNames ? '' : 'LAYER_UNSPECIFIED');
  static const Layer LAYER_ALL = Layer._(1, _omitEnumNames ? '' : 'LAYER_ALL');
  static const Layer LAYER_SLIDE =
      Layer._(2, _omitEnumNames ? '' : 'LAYER_SLIDE');
  static const Layer LAYER_BACKGROUND =
      Layer._(3, _omitEnumNames ? '' : 'LAYER_BACKGROUND');
  static const Layer LAYER_PROPS =
      Layer._(4, _omitEnumNames ? '' : 'LAYER_PROPS');
  static const Layer LAYER_MESSAGES =
      Layer._(5, _omitEnumNames ? '' : 'LAYER_MESSAGES');
  static const Layer LAYER_AUDIO =
      Layer._(6, _omitEnumNames ? '' : 'LAYER_AUDIO');

  static const $core.List<Layer> values = <Layer>[
    LAYER_UNSPECIFIED,
    LAYER_ALL,
    LAYER_SLIDE,
    LAYER_BACKGROUND,
    LAYER_PROPS,
    LAYER_MESSAGES,
    LAYER_AUDIO,
  ];

  static final $core.List<Layer?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static Layer? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Layer._(super.value, super.name);
}

class TimerOp extends $pb.ProtobufEnum {
  static const TimerOp TIMER_OP_UNSPECIFIED =
      TimerOp._(0, _omitEnumNames ? '' : 'TIMER_OP_UNSPECIFIED');
  static const TimerOp TIMER_OP_START =
      TimerOp._(1, _omitEnumNames ? '' : 'TIMER_OP_START');
  static const TimerOp TIMER_OP_STOP =
      TimerOp._(2, _omitEnumNames ? '' : 'TIMER_OP_STOP');
  static const TimerOp TIMER_OP_RESTART =
      TimerOp._(3, _omitEnumNames ? '' : 'TIMER_OP_RESTART');
  static const TimerOp TIMER_OP_RESET =
      TimerOp._(4, _omitEnumNames ? '' : 'TIMER_OP_RESET');
  static const TimerOp TIMER_OP_SET =
      TimerOp._(5, _omitEnumNames ? '' : 'TIMER_OP_SET');

  static const $core.List<TimerOp> values = <TimerOp>[
    TIMER_OP_UNSPECIFIED,
    TIMER_OP_START,
    TIMER_OP_STOP,
    TIMER_OP_RESTART,
    TIMER_OP_RESET,
    TIMER_OP_SET,
  ];

  static final $core.List<TimerOp?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static TimerOp? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TimerOp._(super.value, super.name);
}

class MediaEnd extends $pb.ProtobufEnum {
  static const MediaEnd MEDIA_END_HOLD =
      MediaEnd._(0, _omitEnumNames ? '' : 'MEDIA_END_HOLD');
  static const MediaEnd MEDIA_END_LOOP =
      MediaEnd._(1, _omitEnumNames ? '' : 'MEDIA_END_LOOP');
  static const MediaEnd MEDIA_END_NEXT =
      MediaEnd._(2, _omitEnumNames ? '' : 'MEDIA_END_NEXT');
  static const MediaEnd MEDIA_END_INHERIT =
      MediaEnd._(3, _omitEnumNames ? '' : 'MEDIA_END_INHERIT');

  static const $core.List<MediaEnd> values = <MediaEnd>[
    MEDIA_END_HOLD,
    MEDIA_END_LOOP,
    MEDIA_END_NEXT,
    MEDIA_END_INHERIT,
  ];

  static final $core.List<MediaEnd?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static MediaEnd? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MediaEnd._(super.value, super.name);
}

class DeckPictures extends $pb.ProtobufEnum {
  static const DeckPictures DECK_PICTURES_UNSPECIFIED =
      DeckPictures._(0, _omitEnumNames ? '' : 'DECK_PICTURES_UNSPECIFIED');
  static const DeckPictures DECK_PICTURES_PDF =
      DeckPictures._(1, _omitEnumNames ? '' : 'DECK_PICTURES_PDF');
  static const DeckPictures DECK_PICTURES_POWERPOINT =
      DeckPictures._(2, _omitEnumNames ? '' : 'DECK_PICTURES_POWERPOINT');
  static const DeckPictures DECK_PICTURES_CANVA =
      DeckPictures._(4, _omitEnumNames ? '' : 'DECK_PICTURES_CANVA');
  static const DeckPictures DECK_PICTURES_RENDERER =
      DeckPictures._(3, _omitEnumNames ? '' : 'DECK_PICTURES_RENDERER');

  static const $core.List<DeckPictures> values = <DeckPictures>[
    DECK_PICTURES_UNSPECIFIED,
    DECK_PICTURES_PDF,
    DECK_PICTURES_POWERPOINT,
    DECK_PICTURES_CANVA,
    DECK_PICTURES_RENDERER,
  ];

  static final $core.List<DeckPictures?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static DeckPictures? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DeckPictures._(super.value, super.name);
}

class CompletionTarget extends $pb.ProtobufEnum {
  static const CompletionTarget COMPLETION_TARGET_UNSPECIFIED =
      CompletionTarget._(
          0, _omitEnumNames ? '' : 'COMPLETION_TARGET_UNSPECIFIED');
  static const CompletionTarget COMPLETION_TARGET_NEXT =
      CompletionTarget._(1, _omitEnumNames ? '' : 'COMPLETION_TARGET_NEXT');
  static const CompletionTarget COMPLETION_TARGET_FIRST =
      CompletionTarget._(2, _omitEnumNames ? '' : 'COMPLETION_TARGET_FIRST');

  static const $core.List<CompletionTarget> values = <CompletionTarget>[
    COMPLETION_TARGET_UNSPECIFIED,
    COMPLETION_TARGET_NEXT,
    COMPLETION_TARGET_FIRST,
  ];

  static final $core.List<CompletionTarget?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static CompletionTarget? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CompletionTarget._(super.value, super.name);
}

class HugSide extends $pb.ProtobufEnum {
  static const HugSide HUG_SIDE_FILL =
      HugSide._(0, _omitEnumNames ? '' : 'HUG_SIDE_FILL');
  static const HugSide HUG_SIDE_LEFT =
      HugSide._(1, _omitEnumNames ? '' : 'HUG_SIDE_LEFT');
  static const HugSide HUG_SIDE_RIGHT =
      HugSide._(2, _omitEnumNames ? '' : 'HUG_SIDE_RIGHT');
  static const HugSide HUG_SIDE_TOP =
      HugSide._(3, _omitEnumNames ? '' : 'HUG_SIDE_TOP');
  static const HugSide HUG_SIDE_BOTTOM =
      HugSide._(4, _omitEnumNames ? '' : 'HUG_SIDE_BOTTOM');
  static const HugSide HUG_SIDE_TOP_LEFT =
      HugSide._(5, _omitEnumNames ? '' : 'HUG_SIDE_TOP_LEFT');
  static const HugSide HUG_SIDE_TOP_RIGHT =
      HugSide._(6, _omitEnumNames ? '' : 'HUG_SIDE_TOP_RIGHT');
  static const HugSide HUG_SIDE_HEIGHT =
      HugSide._(7, _omitEnumNames ? '' : 'HUG_SIDE_HEIGHT');

  static const $core.List<HugSide> values = <HugSide>[
    HUG_SIDE_FILL,
    HUG_SIDE_LEFT,
    HUG_SIDE_RIGHT,
    HUG_SIDE_TOP,
    HUG_SIDE_BOTTOM,
    HUG_SIDE_TOP_LEFT,
    HUG_SIDE_TOP_RIGHT,
    HUG_SIDE_HEIGHT,
  ];

  static final $core.List<HugSide?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 7);
  static HugSide? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HugSide._(super.value, super.name);
}

class ShapeForm extends $pb.ProtobufEnum {
  static const ShapeForm SHAPE_FORM_RECTANGLE =
      ShapeForm._(0, _omitEnumNames ? '' : 'SHAPE_FORM_RECTANGLE');
  static const ShapeForm SHAPE_FORM_ELLIPSE =
      ShapeForm._(1, _omitEnumNames ? '' : 'SHAPE_FORM_ELLIPSE');
  static const ShapeForm SHAPE_FORM_TRIANGLE =
      ShapeForm._(2, _omitEnumNames ? '' : 'SHAPE_FORM_TRIANGLE');
  static const ShapeForm SHAPE_FORM_RIGHT_TRIANGLE =
      ShapeForm._(3, _omitEnumNames ? '' : 'SHAPE_FORM_RIGHT_TRIANGLE');
  static const ShapeForm SHAPE_FORM_DIAMOND =
      ShapeForm._(4, _omitEnumNames ? '' : 'SHAPE_FORM_DIAMOND');
  static const ShapeForm SHAPE_FORM_POLYGON =
      ShapeForm._(5, _omitEnumNames ? '' : 'SHAPE_FORM_POLYGON');
  static const ShapeForm SHAPE_FORM_STAR =
      ShapeForm._(6, _omitEnumNames ? '' : 'SHAPE_FORM_STAR');
  static const ShapeForm SHAPE_FORM_ARROW =
      ShapeForm._(7, _omitEnumNames ? '' : 'SHAPE_FORM_ARROW');
  static const ShapeForm SHAPE_FORM_DOUBLE_ARROW =
      ShapeForm._(8, _omitEnumNames ? '' : 'SHAPE_FORM_DOUBLE_ARROW');
  static const ShapeForm SHAPE_FORM_CHEVRON =
      ShapeForm._(9, _omitEnumNames ? '' : 'SHAPE_FORM_CHEVRON');
  static const ShapeForm SHAPE_FORM_CROSS =
      ShapeForm._(10, _omitEnumNames ? '' : 'SHAPE_FORM_CROSS');
  static const ShapeForm SHAPE_FORM_HEART =
      ShapeForm._(11, _omitEnumNames ? '' : 'SHAPE_FORM_HEART');
  static const ShapeForm SHAPE_FORM_BUBBLE =
      ShapeForm._(12, _omitEnumNames ? '' : 'SHAPE_FORM_BUBBLE');
  static const ShapeForm SHAPE_FORM_LINE =
      ShapeForm._(13, _omitEnumNames ? '' : 'SHAPE_FORM_LINE');

  static const $core.List<ShapeForm> values = <ShapeForm>[
    SHAPE_FORM_RECTANGLE,
    SHAPE_FORM_ELLIPSE,
    SHAPE_FORM_TRIANGLE,
    SHAPE_FORM_RIGHT_TRIANGLE,
    SHAPE_FORM_DIAMOND,
    SHAPE_FORM_POLYGON,
    SHAPE_FORM_STAR,
    SHAPE_FORM_ARROW,
    SHAPE_FORM_DOUBLE_ARROW,
    SHAPE_FORM_CHEVRON,
    SHAPE_FORM_CROSS,
    SHAPE_FORM_HEART,
    SHAPE_FORM_BUBBLE,
    SHAPE_FORM_LINE,
  ];

  static final $core.List<ShapeForm?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 13);
  static ShapeForm? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ShapeForm._(super.value, super.name);
}

class Dash extends $pb.ProtobufEnum {
  static const Dash DASH_SOLID = Dash._(0, _omitEnumNames ? '' : 'DASH_SOLID');
  static const Dash DASH_DASHED =
      Dash._(1, _omitEnumNames ? '' : 'DASH_DASHED');
  static const Dash DASH_DOTTED =
      Dash._(2, _omitEnumNames ? '' : 'DASH_DOTTED');

  static const $core.List<Dash> values = <Dash>[
    DASH_SOLID,
    DASH_DASHED,
    DASH_DOTTED,
  ];

  static final $core.List<Dash?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static Dash? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Dash._(super.value, super.name);
}

class Align extends $pb.ProtobufEnum {
  static const Align ALIGN_CENTER =
      Align._(0, _omitEnumNames ? '' : 'ALIGN_CENTER');
  static const Align ALIGN_LEFT =
      Align._(1, _omitEnumNames ? '' : 'ALIGN_LEFT');
  static const Align ALIGN_RIGHT =
      Align._(2, _omitEnumNames ? '' : 'ALIGN_RIGHT');
  static const Align ALIGN_JUSTIFIED =
      Align._(3, _omitEnumNames ? '' : 'ALIGN_JUSTIFIED');

  static const $core.List<Align> values = <Align>[
    ALIGN_CENTER,
    ALIGN_LEFT,
    ALIGN_RIGHT,
    ALIGN_JUSTIFIED,
  ];

  static final $core.List<Align?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static Align? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Align._(super.value, super.name);
}

class VAlign extends $pb.ProtobufEnum {
  static const VAlign V_ALIGN_MIDDLE =
      VAlign._(0, _omitEnumNames ? '' : 'V_ALIGN_MIDDLE');
  static const VAlign V_ALIGN_TOP =
      VAlign._(1, _omitEnumNames ? '' : 'V_ALIGN_TOP');
  static const VAlign V_ALIGN_BOTTOM =
      VAlign._(2, _omitEnumNames ? '' : 'V_ALIGN_BOTTOM');

  static const $core.List<VAlign> values = <VAlign>[
    V_ALIGN_MIDDLE,
    V_ALIGN_TOP,
    V_ALIGN_BOTTOM,
  ];

  static final $core.List<VAlign?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static VAlign? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const VAlign._(super.value, super.name);
}

class TextScale extends $pb.ProtobufEnum {
  static const TextScale TEXT_SCALE_SHRINK_TO_FIT =
      TextScale._(0, _omitEnumNames ? '' : 'TEXT_SCALE_SHRINK_TO_FIT');
  static const TextScale TEXT_SCALE_FIXED =
      TextScale._(1, _omitEnumNames ? '' : 'TEXT_SCALE_FIXED');
  static const TextScale TEXT_SCALE_GROW_AND_SHRINK =
      TextScale._(2, _omitEnumNames ? '' : 'TEXT_SCALE_GROW_AND_SHRINK');

  static const $core.List<TextScale> values = <TextScale>[
    TEXT_SCALE_SHRINK_TO_FIT,
    TEXT_SCALE_FIXED,
    TEXT_SCALE_GROW_AND_SHRINK,
  ];

  static final $core.List<TextScale?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static TextScale? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TextScale._(super.value, super.name);
}

class TextField extends $pb.ProtobufEnum {
  static const TextField TEXT_FIELD_TYPED =
      TextField._(0, _omitEnumNames ? '' : 'TEXT_FIELD_TYPED');
  static const TextField TEXT_FIELD_SPEAKER =
      TextField._(1, _omitEnumNames ? '' : 'TEXT_FIELD_SPEAKER');
  static const TextField TEXT_FIELD_TOPIC =
      TextField._(2, _omitEnumNames ? '' : 'TEXT_FIELD_TOPIC');
  static const TextField TEXT_FIELD_SEGMENT =
      TextField._(3, _omitEnumNames ? '' : 'TEXT_FIELD_SEGMENT');
  static const TextField TEXT_FIELD_INITIALS =
      TextField._(4, _omitEnumNames ? '' : 'TEXT_FIELD_INITIALS');
  static const TextField TEXT_FIELD_TITLE =
      TextField._(5, _omitEnumNames ? '' : 'TEXT_FIELD_TITLE');
  static const TextField TEXT_FIELD_SERVICE =
      TextField._(6, _omitEnumNames ? '' : 'TEXT_FIELD_SERVICE');
  static const TextField TEXT_FIELD_CLOCK =
      TextField._(7, _omitEnumNames ? '' : 'TEXT_FIELD_CLOCK');
  static const TextField TEXT_FIELD_COUNTDOWN =
      TextField._(8, _omitEnumNames ? '' : 'TEXT_FIELD_COUNTDOWN');
  static const TextField TEXT_FIELD_LINES =
      TextField._(9, _omitEnumNames ? '' : 'TEXT_FIELD_LINES');

  static const $core.List<TextField> values = <TextField>[
    TEXT_FIELD_TYPED,
    TEXT_FIELD_SPEAKER,
    TEXT_FIELD_TOPIC,
    TEXT_FIELD_SEGMENT,
    TEXT_FIELD_INITIALS,
    TEXT_FIELD_TITLE,
    TEXT_FIELD_SERVICE,
    TEXT_FIELD_CLOCK,
    TEXT_FIELD_COUNTDOWN,
    TEXT_FIELD_LINES,
  ];

  static final $core.List<TextField?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 9);
  static TextField? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const TextField._(super.value, super.name);
}

/// What a segment takes in when content is added without a segment chosen (smart placement).
class Receives extends $pb.ProtobufEnum {
  static const Receives RECEIVES_NOTHING =
      Receives._(0, _omitEnumNames ? '' : 'RECEIVES_NOTHING');
  static const Receives RECEIVES_DECKS =
      Receives._(1, _omitEnumNames ? '' : 'RECEIVES_DECKS');
  static const Receives RECEIVES_ANNOUNCEMENTS =
      Receives._(2, _omitEnumNames ? '' : 'RECEIVES_ANNOUNCEMENTS');

  static const $core.List<Receives> values = <Receives>[
    RECEIVES_NOTHING,
    RECEIVES_DECKS,
    RECEIVES_ANNOUNCEMENTS,
  ];

  static final $core.List<Receives?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static Receives? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const Receives._(super.value, super.name);
}

class ItemLevel extends $pb.ProtobufEnum {
  static const ItemLevel ITEM_LEVEL_RUNDOWN =
      ItemLevel._(0, _omitEnumNames ? '' : 'ITEM_LEVEL_RUNDOWN');
  static const ItemLevel ITEM_LEVEL_TEMPLATE =
      ItemLevel._(1, _omitEnumNames ? '' : 'ITEM_LEVEL_TEMPLATE');

  static const $core.List<ItemLevel> values = <ItemLevel>[
    ITEM_LEVEL_RUNDOWN,
    ITEM_LEVEL_TEMPLATE,
  ];

  static final $core.List<ItemLevel?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 1);
  static ItemLevel? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ItemLevel._(super.value, super.name);
}

class PlanPosition extends $pb.ProtobufEnum {
  static const PlanPosition PLAN_POSITION_UNSPECIFIED =
      PlanPosition._(0, _omitEnumNames ? '' : 'PLAN_POSITION_UNSPECIFIED');
  static const PlanPosition PLAN_POSITION_BEFORE =
      PlanPosition._(1, _omitEnumNames ? '' : 'PLAN_POSITION_BEFORE');
  static const PlanPosition PLAN_POSITION_AFTER =
      PlanPosition._(2, _omitEnumNames ? '' : 'PLAN_POSITION_AFTER');

  static const $core.List<PlanPosition> values = <PlanPosition>[
    PLAN_POSITION_UNSPECIFIED,
    PLAN_POSITION_BEFORE,
    PLAN_POSITION_AFTER,
  ];

  static final $core.List<PlanPosition?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static PlanPosition? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PlanPosition._(super.value, super.name);
}

class SdiProblem extends $pb.ProtobufEnum {
  static const SdiProblem SDI_PROBLEM_UNSPECIFIED =
      SdiProblem._(0, _omitEnumNames ? '' : 'SDI_PROBLEM_UNSPECIFIED');
  static const SdiProblem SDI_PROBLEM_NOT_CONNECTED =
      SdiProblem._(1, _omitEnumNames ? '' : 'SDI_PROBLEM_NOT_CONNECTED');
  static const SdiProblem SDI_PROBLEM_IN_USE =
      SdiProblem._(2, _omitEnumNames ? '' : 'SDI_PROBLEM_IN_USE');
  static const SdiProblem SDI_PROBLEM_FORMAT =
      SdiProblem._(3, _omitEnumNames ? '' : 'SDI_PROBLEM_FORMAT');
  static const SdiProblem SDI_PROBLEM_NO_KEY =
      SdiProblem._(4, _omitEnumNames ? '' : 'SDI_PROBLEM_NO_KEY');

  static const $core.List<SdiProblem> values = <SdiProblem>[
    SDI_PROBLEM_UNSPECIFIED,
    SDI_PROBLEM_NOT_CONNECTED,
    SDI_PROBLEM_IN_USE,
    SDI_PROBLEM_FORMAT,
    SDI_PROBLEM_NO_KEY,
  ];

  static final $core.List<SdiProblem?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static SdiProblem? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SdiProblem._(super.value, super.name);
}

class AudioSink extends $pb.ProtobufEnum {
  static const AudioSink AUDIO_SINK_UNSPECIFIED =
      AudioSink._(0, _omitEnumNames ? '' : 'AUDIO_SINK_UNSPECIFIED');
  static const AudioSink AUDIO_SINK_DISABLED =
      AudioSink._(1, _omitEnumNames ? '' : 'AUDIO_SINK_DISABLED');
  static const AudioSink AUDIO_SINK_STARTING =
      AudioSink._(2, _omitEnumNames ? '' : 'AUDIO_SINK_STARTING');
  static const AudioSink AUDIO_SINK_PLAYING =
      AudioSink._(3, _omitEnumNames ? '' : 'AUDIO_SINK_PLAYING');
  static const AudioSink AUDIO_SINK_UNAVAILABLE =
      AudioSink._(4, _omitEnumNames ? '' : 'AUDIO_SINK_UNAVAILABLE');
  static const AudioSink AUDIO_SINK_UNHEARD =
      AudioSink._(5, _omitEnumNames ? '' : 'AUDIO_SINK_UNHEARD');

  static const $core.List<AudioSink> values = <AudioSink>[
    AUDIO_SINK_UNSPECIFIED,
    AUDIO_SINK_DISABLED,
    AUDIO_SINK_STARTING,
    AUDIO_SINK_PLAYING,
    AUDIO_SINK_UNAVAILABLE,
    AUDIO_SINK_UNHEARD,
  ];

  static final $core.List<AudioSink?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static AudioSink? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AudioSink._(super.value, super.name);
}

class HealthLevel extends $pb.ProtobufEnum {
  static const HealthLevel HEALTH_LEVEL_UNSPECIFIED =
      HealthLevel._(0, _omitEnumNames ? '' : 'HEALTH_LEVEL_UNSPECIFIED');
  static const HealthLevel HEALTH_LEVEL_OK =
      HealthLevel._(1, _omitEnumNames ? '' : 'HEALTH_LEVEL_OK');
  static const HealthLevel HEALTH_LEVEL_WARNING =
      HealthLevel._(2, _omitEnumNames ? '' : 'HEALTH_LEVEL_WARNING');
  static const HealthLevel HEALTH_LEVEL_CRITICAL =
      HealthLevel._(3, _omitEnumNames ? '' : 'HEALTH_LEVEL_CRITICAL');

  static const $core.List<HealthLevel> values = <HealthLevel>[
    HEALTH_LEVEL_UNSPECIFIED,
    HEALTH_LEVEL_OK,
    HEALTH_LEVEL_WARNING,
    HEALTH_LEVEL_CRITICAL,
  ];

  static final $core.List<HealthLevel?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static HealthLevel? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HealthLevel._(super.value, super.name);
}

class StudioApp extends $pb.ProtobufEnum {
  static const StudioApp STUDIO_APP_UNSPECIFIED =
      StudioApp._(0, _omitEnumNames ? '' : 'STUDIO_APP_UNSPECIFIED');
  static const StudioApp STUDIO_APP_MYPRESENTER =
      StudioApp._(1, _omitEnumNames ? '' : 'STUDIO_APP_MYPRESENTER');
  static const StudioApp STUDIO_APP_VMIX =
      StudioApp._(2, _omitEnumNames ? '' : 'STUDIO_APP_VMIX');
  static const StudioApp STUDIO_APP_OBS =
      StudioApp._(3, _omitEnumNames ? '' : 'STUDIO_APP_OBS');
  static const StudioApp STUDIO_APP_NETWORK =
      StudioApp._(4, _omitEnumNames ? '' : 'STUDIO_APP_NETWORK');

  static const $core.List<StudioApp> values = <StudioApp>[
    STUDIO_APP_UNSPECIFIED,
    STUDIO_APP_MYPRESENTER,
    STUDIO_APP_VMIX,
    STUDIO_APP_OBS,
    STUDIO_APP_NETWORK,
  ];

  static final $core.List<StudioApp?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static StudioApp? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const StudioApp._(super.value, super.name);
}

class HealthCheck extends $pb.ProtobufEnum {
  static const HealthCheck HEALTH_CHECK_UNSPECIFIED =
      HealthCheck._(0, _omitEnumNames ? '' : 'HEALTH_CHECK_UNSPECIFIED');
  static const HealthCheck HEALTH_CHECK_FRAME_RATE =
      HealthCheck._(1, _omitEnumNames ? '' : 'HEALTH_CHECK_FRAME_RATE');
  static const HealthCheck HEALTH_CHECK_RESOLUTION =
      HealthCheck._(2, _omitEnumNames ? '' : 'HEALTH_CHECK_RESOLUTION');
  static const HealthCheck HEALTH_CHECK_NDI_BANDWIDTH =
      HealthCheck._(3, _omitEnumNames ? '' : 'HEALTH_CHECK_NDI_BANDWIDTH');
  static const HealthCheck HEALTH_CHECK_NDI_SOURCE =
      HealthCheck._(4, _omitEnumNames ? '' : 'HEALTH_CHECK_NDI_SOURCE');
  static const HealthCheck HEALTH_CHECK_NDI_LATENCY =
      HealthCheck._(5, _omitEnumNames ? '' : 'HEALTH_CHECK_NDI_LATENCY');
  static const HealthCheck HEALTH_CHECK_NDI_SYNC =
      HealthCheck._(6, _omitEnumNames ? '' : 'HEALTH_CHECK_NDI_SYNC');
  static const HealthCheck HEALTH_CHECK_ENCODER =
      HealthCheck._(7, _omitEnumNames ? '' : 'HEALTH_CHECK_ENCODER');
  static const HealthCheck HEALTH_CHECK_BITRATE =
      HealthCheck._(8, _omitEnumNames ? '' : 'HEALTH_CHECK_BITRATE');
  static const HealthCheck HEALTH_CHECK_KEYFRAME =
      HealthCheck._(9, _omitEnumNames ? '' : 'HEALTH_CHECK_KEYFRAME');
  static const HealthCheck HEALTH_CHECK_SAMPLE_RATE =
      HealthCheck._(10, _omitEnumNames ? '' : 'HEALTH_CHECK_SAMPLE_RATE');
  static const HealthCheck HEALTH_CHECK_COLOUR =
      HealthCheck._(11, _omitEnumNames ? '' : 'HEALTH_CHECK_COLOUR');
  static const HealthCheck HEALTH_CHECK_SKIPPED_FRAMES =
      HealthCheck._(12, _omitEnumNames ? '' : 'HEALTH_CHECK_SKIPPED_FRAMES');
  static const HealthCheck HEALTH_CHECK_CONGESTION =
      HealthCheck._(13, _omitEnumNames ? '' : 'HEALTH_CHECK_CONGESTION');
  static const HealthCheck HEALTH_CHECK_NO_RECEIVER =
      HealthCheck._(14, _omitEnumNames ? '' : 'HEALTH_CHECK_NO_RECEIVER');
  static const HealthCheck HEALTH_CHECK_ALPHA =
      HealthCheck._(15, _omitEnumNames ? '' : 'HEALTH_CHECK_ALPHA');
  static const HealthCheck HEALTH_CHECK_LINK_SPEED =
      HealthCheck._(16, _omitEnumNames ? '' : 'HEALTH_CHECK_LINK_SPEED');
  static const HealthCheck HEALTH_CHECK_UNREACHABLE =
      HealthCheck._(17, _omitEnumNames ? '' : 'HEALTH_CHECK_UNREACHABLE');
  static const HealthCheck HEALTH_CHECK_OUTPUT_AUDIO_GAP =
      HealthCheck._(18, _omitEnumNames ? '' : 'HEALTH_CHECK_OUTPUT_AUDIO_GAP');
  static const HealthCheck HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN = HealthCheck._(
      19, _omitEnumNames ? '' : 'HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN');
  static const HealthCheck HEALTH_CHECK_RENDERER =
      HealthCheck._(20, _omitEnumNames ? '' : 'HEALTH_CHECK_RENDERER');
  static const HealthCheck HEALTH_CHECK_FRAME_BUDGET =
      HealthCheck._(21, _omitEnumNames ? '' : 'HEALTH_CHECK_FRAME_BUDGET');
  static const HealthCheck HEALTH_CHECK_AUDIO_SINK =
      HealthCheck._(22, _omitEnumNames ? '' : 'HEALTH_CHECK_AUDIO_SINK');
  static const HealthCheck HEALTH_CHECK_DECODER =
      HealthCheck._(23, _omitEnumNames ? '' : 'HEALTH_CHECK_DECODER');
  static const HealthCheck HEALTH_CHECK_RENDER_STALLED =
      HealthCheck._(24, _omitEnumNames ? '' : 'HEALTH_CHECK_RENDER_STALLED');
  static const HealthCheck HEALTH_CHECK_DISPLAY_UNAVAILABLE = HealthCheck._(
      25, _omitEnumNames ? '' : 'HEALTH_CHECK_DISPLAY_UNAVAILABLE');
  static const HealthCheck HEALTH_CHECK_OBS_RENDER_LAG =
      HealthCheck._(26, _omitEnumNames ? '' : 'HEALTH_CHECK_OBS_RENDER_LAG');
  static const HealthCheck HEALTH_CHECK_CAMERA =
      HealthCheck._(27, _omitEnumNames ? '' : 'HEALTH_CHECK_CAMERA');

  static const $core.List<HealthCheck> values = <HealthCheck>[
    HEALTH_CHECK_UNSPECIFIED,
    HEALTH_CHECK_FRAME_RATE,
    HEALTH_CHECK_RESOLUTION,
    HEALTH_CHECK_NDI_BANDWIDTH,
    HEALTH_CHECK_NDI_SOURCE,
    HEALTH_CHECK_NDI_LATENCY,
    HEALTH_CHECK_NDI_SYNC,
    HEALTH_CHECK_ENCODER,
    HEALTH_CHECK_BITRATE,
    HEALTH_CHECK_KEYFRAME,
    HEALTH_CHECK_SAMPLE_RATE,
    HEALTH_CHECK_COLOUR,
    HEALTH_CHECK_SKIPPED_FRAMES,
    HEALTH_CHECK_CONGESTION,
    HEALTH_CHECK_NO_RECEIVER,
    HEALTH_CHECK_ALPHA,
    HEALTH_CHECK_LINK_SPEED,
    HEALTH_CHECK_UNREACHABLE,
    HEALTH_CHECK_OUTPUT_AUDIO_GAP,
    HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN,
    HEALTH_CHECK_RENDERER,
    HEALTH_CHECK_FRAME_BUDGET,
    HEALTH_CHECK_AUDIO_SINK,
    HEALTH_CHECK_DECODER,
    HEALTH_CHECK_RENDER_STALLED,
    HEALTH_CHECK_DISPLAY_UNAVAILABLE,
    HEALTH_CHECK_OBS_RENDER_LAG,
    HEALTH_CHECK_CAMERA,
  ];

  static final $core.List<HealthCheck?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 27);
  static HealthCheck? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const HealthCheck._(super.value, super.name);
}

class FixKind extends $pb.ProtobufEnum {
  static const FixKind FIX_KIND_UNSPECIFIED =
      FixKind._(0, _omitEnumNames ? '' : 'FIX_KIND_UNSPECIFIED');
  static const FixKind FIX_KIND_AUTOMATIC =
      FixKind._(1, _omitEnumNames ? '' : 'FIX_KIND_AUTOMATIC');
  static const FixKind FIX_KIND_MANUAL =
      FixKind._(2, _omitEnumNames ? '' : 'FIX_KIND_MANUAL');

  static const $core.List<FixKind> values = <FixKind>[
    FIX_KIND_UNSPECIFIED,
    FIX_KIND_AUTOMATIC,
    FIX_KIND_MANUAL,
  ];

  static final $core.List<FixKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static FixKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FixKind._(super.value, super.name);
}

class FixState extends $pb.ProtobufEnum {
  static const FixState FIX_STATE_OPEN =
      FixState._(0, _omitEnumNames ? '' : 'FIX_STATE_OPEN');
  static const FixState FIX_STATE_WAITING =
      FixState._(1, _omitEnumNames ? '' : 'FIX_STATE_WAITING');
  static const FixState FIX_STATE_FIXED =
      FixState._(2, _omitEnumNames ? '' : 'FIX_STATE_FIXED');
  static const FixState FIX_STATE_FAILED =
      FixState._(3, _omitEnumNames ? '' : 'FIX_STATE_FAILED');
  static const FixState FIX_STATE_RESTART =
      FixState._(4, _omitEnumNames ? '' : 'FIX_STATE_RESTART');

  static const $core.List<FixState> values = <FixState>[
    FIX_STATE_OPEN,
    FIX_STATE_WAITING,
    FIX_STATE_FIXED,
    FIX_STATE_FAILED,
    FIX_STATE_RESTART,
  ];

  static final $core.List<FixState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static FixState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const FixState._(super.value, super.name);
}

class DeckProgress_Phase extends $pb.ProtobufEnum {
  static const DeckProgress_Phase CHECKING =
      DeckProgress_Phase._(0, _omitEnumNames ? '' : 'CHECKING');
  static const DeckProgress_Phase DOWNLOADING =
      DeckProgress_Phase._(1, _omitEnumNames ? '' : 'DOWNLOADING');
  static const DeckProgress_Phase RENDERING =
      DeckProgress_Phase._(2, _omitEnumNames ? '' : 'RENDERING');
  static const DeckProgress_Phase SAVING =
      DeckProgress_Phase._(3, _omitEnumNames ? '' : 'SAVING');
  static const DeckProgress_Phase CANVA_QUEUED =
      DeckProgress_Phase._(4, _omitEnumNames ? '' : 'CANVA_QUEUED');
  static const DeckProgress_Phase CANVA_LINK =
      DeckProgress_Phase._(5, _omitEnumNames ? '' : 'CANVA_LINK');
  static const DeckProgress_Phase CANVA_OPENING =
      DeckProgress_Phase._(6, _omitEnumNames ? '' : 'CANVA_OPENING');
  static const DeckProgress_Phase CANVA_SLIDES =
      DeckProgress_Phase._(7, _omitEnumNames ? '' : 'CANVA_SLIDES');
  static const DeckProgress_Phase CANVA_MEDIA =
      DeckProgress_Phase._(8, _omitEnumNames ? '' : 'CANVA_MEDIA');
  static const DeckProgress_Phase CANVA_FINISHING =
      DeckProgress_Phase._(9, _omitEnumNames ? '' : 'CANVA_FINISHING');
  static const DeckProgress_Phase DRIVE_CHECK =
      DeckProgress_Phase._(10, _omitEnumNames ? '' : 'DRIVE_CHECK');
  static const DeckProgress_Phase DRIVE_RECEIVE =
      DeckProgress_Phase._(11, _omitEnumNames ? '' : 'DRIVE_RECEIVE');

  static const $core.List<DeckProgress_Phase> values = <DeckProgress_Phase>[
    CHECKING,
    DOWNLOADING,
    RENDERING,
    SAVING,
    CANVA_QUEUED,
    CANVA_LINK,
    CANVA_OPENING,
    CANVA_SLIDES,
    CANVA_MEDIA,
    CANVA_FINISHING,
    DRIVE_CHECK,
    DRIVE_RECEIVE,
  ];

  static final $core.List<DeckProgress_Phase?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 11);
  static DeckProgress_Phase? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DeckProgress_Phase._(super.value, super.name);
}

class DeckLayer_Kind extends $pb.ProtobufEnum {
  static const DeckLayer_Kind TEXT =
      DeckLayer_Kind._(0, _omitEnumNames ? '' : 'TEXT');
  static const DeckLayer_Kind PICTURE =
      DeckLayer_Kind._(1, _omitEnumNames ? '' : 'PICTURE');
  static const DeckLayer_Kind SHAPE =
      DeckLayer_Kind._(2, _omitEnumNames ? '' : 'SHAPE');
  static const DeckLayer_Kind BACKGROUND =
      DeckLayer_Kind._(3, _omitEnumNames ? '' : 'BACKGROUND');

  static const $core.List<DeckLayer_Kind> values = <DeckLayer_Kind>[
    TEXT,
    PICTURE,
    SHAPE,
    BACKGROUND,
  ];

  static final $core.List<DeckLayer_Kind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static DeckLayer_Kind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DeckLayer_Kind._(super.value, super.name);
}

class SegmentControl_Action extends $pb.ProtobufEnum {
  static const SegmentControl_Action UNSPECIFIED =
      SegmentControl_Action._(0, _omitEnumNames ? '' : 'UNSPECIFIED');
  static const SegmentControl_Action PAUSE_ADVANCE =
      SegmentControl_Action._(1, _omitEnumNames ? '' : 'PAUSE_ADVANCE');
  static const SegmentControl_Action RESUME_ADVANCE =
      SegmentControl_Action._(2, _omitEnumNames ? '' : 'RESUME_ADVANCE');
  static const SegmentControl_Action PAUSE_TIMER =
      SegmentControl_Action._(3, _omitEnumNames ? '' : 'PAUSE_TIMER');
  static const SegmentControl_Action RESUME_TIMER =
      SegmentControl_Action._(4, _omitEnumNames ? '' : 'RESUME_TIMER');
  static const SegmentControl_Action RESTART_TIMER =
      SegmentControl_Action._(5, _omitEnumNames ? '' : 'RESTART_TIMER');
  static const SegmentControl_Action HIDE_TIMER =
      SegmentControl_Action._(6, _omitEnumNames ? '' : 'HIDE_TIMER');
  static const SegmentControl_Action HIDE_LOGO =
      SegmentControl_Action._(7, _omitEnumNames ? '' : 'HIDE_LOGO');
  static const SegmentControl_Action SHOW_LOGO =
      SegmentControl_Action._(8, _omitEnumNames ? '' : 'SHOW_LOGO');
  static const SegmentControl_Action STOP_MUSIC =
      SegmentControl_Action._(9, _omitEnumNames ? '' : 'STOP_MUSIC');
  static const SegmentControl_Action PLAY_MUSIC =
      SegmentControl_Action._(10, _omitEnumNames ? '' : 'PLAY_MUSIC');
  static const SegmentControl_Action NEXT_TRACK =
      SegmentControl_Action._(11, _omitEnumNames ? '' : 'NEXT_TRACK');
  static const SegmentControl_Action PREVIOUS_TRACK =
      SegmentControl_Action._(12, _omitEnumNames ? '' : 'PREVIOUS_TRACK');
  static const SegmentControl_Action HIDE_BACKGROUND =
      SegmentControl_Action._(13, _omitEnumNames ? '' : 'HIDE_BACKGROUND');
  static const SegmentControl_Action SHOW_BACKGROUND =
      SegmentControl_Action._(14, _omitEnumNames ? '' : 'SHOW_BACKGROUND');

  /// Apply saved overlays, music and backdrop without replaying the card.
  /// Both started and rundown_revision must still match. Timing stays latched.
  static const SegmentControl_Action APPLY_MEDIA =
      SegmentControl_Action._(15, _omitEnumNames ? '' : 'APPLY_MEDIA');
  static const SegmentControl_Action CHANGE_ESTIMATE =
      SegmentControl_Action._(16, _omitEnumNames ? '' : 'CHANGE_ESTIMATE');
  static const SegmentControl_Action SKIP_ITEMS =
      SegmentControl_Action._(17, _omitEnumNames ? '' : 'SKIP_ITEMS');
  static const SegmentControl_Action RESTORE_ITEMS =
      SegmentControl_Action._(18, _omitEnumNames ? '' : 'RESTORE_ITEMS');
  static const SegmentControl_Action SHOW_TIMER =
      SegmentControl_Action._(19, _omitEnumNames ? '' : 'SHOW_TIMER');
  static const SegmentControl_Action END_LIVE =
      SegmentControl_Action._(20, _omitEnumNames ? '' : 'END_LIVE');

  static const $core.List<SegmentControl_Action> values =
      <SegmentControl_Action>[
    UNSPECIFIED,
    PAUSE_ADVANCE,
    RESUME_ADVANCE,
    PAUSE_TIMER,
    RESUME_TIMER,
    RESTART_TIMER,
    HIDE_TIMER,
    HIDE_LOGO,
    SHOW_LOGO,
    STOP_MUSIC,
    PLAY_MUSIC,
    NEXT_TRACK,
    PREVIOUS_TRACK,
    HIDE_BACKGROUND,
    SHOW_BACKGROUND,
    APPLY_MEDIA,
    CHANGE_ESTIMATE,
    SKIP_ITEMS,
    RESTORE_ITEMS,
    SHOW_TIMER,
    END_LIVE,
  ];

  static final $core.List<SegmentControl_Action?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 20);
  static SegmentControl_Action? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SegmentControl_Action._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
