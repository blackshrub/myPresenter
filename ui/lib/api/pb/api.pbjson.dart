// This is a generated file - do not edit.
//
// Generated from mypresenter/api/v1/api.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use lyricReferenceStatusDescriptor instead')
const LyricReferenceStatus$json = {
  '1': 'LyricReferenceStatus',
  '2': [
    {'1': 'LYRIC_REFERENCE_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'LYRIC_REFERENCE_STATUS_MATCHED', '2': 1},
    {'1': 'LYRIC_REFERENCE_STATUS_NO_MATCH', '2': 2},
    {'1': 'LYRIC_REFERENCE_STATUS_UNAVAILABLE', '2': 3},
  ],
};

/// Descriptor for `LyricReferenceStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List lyricReferenceStatusDescriptor = $convert.base64Decode(
    'ChRMeXJpY1JlZmVyZW5jZVN0YXR1cxImCiJMWVJJQ19SRUZFUkVOQ0VfU1RBVFVTX1VOU1BFQ0'
    'lGSUVEEAASIgoeTFlSSUNfUkVGRVJFTkNFX1NUQVRVU19NQVRDSEVEEAESIwofTFlSSUNfUkVG'
    'RVJFTkNFX1NUQVRVU19OT19NQVRDSBACEiYKIkxZUklDX1JFRkVSRU5DRV9TVEFUVVNfVU5BVk'
    'FJTEFCTEUQAw==');

@$core.Deprecated('Use helpProblemDescriptor instead')
const HelpProblem$json = {
  '1': 'HelpProblem',
  '2': [
    {'1': 'HELP_PROBLEM_NONE', '2': 0},
    {'1': 'HELP_PROBLEM_NO_KEY', '2': 1},
    {'1': 'HELP_PROBLEM_OFFLINE', '2': 2},
    {'1': 'HELP_PROBLEM_RATE_LIMITED', '2': 3},
    {'1': 'HELP_PROBLEM_BUSY', '2': 4},
    {'1': 'HELP_PROBLEM_KEY_REJECTED', '2': 5},
    {'1': 'HELP_PROBLEM_FAILED', '2': 6},
  ],
};

/// Descriptor for `HelpProblem`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List helpProblemDescriptor = $convert.base64Decode(
    'CgtIZWxwUHJvYmxlbRIVChFIRUxQX1BST0JMRU1fTk9ORRAAEhcKE0hFTFBfUFJPQkxFTV9OT1'
    '9LRVkQARIYChRIRUxQX1BST0JMRU1fT0ZGTElORRACEh0KGUhFTFBfUFJPQkxFTV9SQVRFX0xJ'
    'TUlURUQQAxIVChFIRUxQX1BST0JMRU1fQlVTWRAEEh0KGUhFTFBfUFJPQkxFTV9LRVlfUkVKRU'
    'NURUQQBRIXChNIRUxQX1BST0JMRU1fRkFJTEVEEAY=');

@$core.Deprecated('Use helpActionKindDescriptor instead')
const HelpActionKind$json = {
  '1': 'HelpActionKind',
  '2': [
    {'1': 'HELP_ACTION_KIND_UNSPECIFIED', '2': 0},
    {'1': 'HELP_ACTION_KIND_SET_LOOK', '2': 1},
    {'1': 'HELP_ACTION_KIND_SET_STAGE_LAYOUT', '2': 2},
    {'1': 'HELP_ACTION_KIND_ADD_SCRIPTURE', '2': 3},
    {'1': 'HELP_ACTION_KIND_ADD_ITEM', '2': 4},
    {'1': 'HELP_ACTION_KIND_MOVE_ITEM', '2': 5},
    {'1': 'HELP_ACTION_KIND_REMOVE_ITEM', '2': 6},
    {'1': 'HELP_ACTION_KIND_ACCEPT_SPELLING', '2': 7},
    {'1': 'HELP_ACTION_KIND_REJECT_SPELLING', '2': 8},
    {'1': 'HELP_ACTION_KIND_SET_TEXT', '2': 9},
    {'1': 'HELP_ACTION_KIND_SET_SETTING', '2': 10},
    {'1': 'HELP_ACTION_KIND_START_TIMER', '2': 11},
    {'1': 'HELP_ACTION_KIND_RESET_TIMER', '2': 12},
    {'1': 'HELP_ACTION_KIND_STAGE_MESSAGE', '2': 13},
    {'1': 'HELP_ACTION_KIND_SHOW_SLIDE', '2': 14},
    {'1': 'HELP_ACTION_KIND_UNDO', '2': 15},
    {'1': 'HELP_ACTION_KIND_PREVIOUS', '2': 16},
    {'1': 'HELP_ACTION_KIND_AUTO_LOOK', '2': 17},
    {'1': 'HELP_ACTION_KIND_AUTO_STAGE_LAYOUT', '2': 18},
    {'1': 'HELP_ACTION_KIND_SET_DISPLAY_PRESET', '2': 19},
    {'1': 'HELP_ACTION_KIND_AUTO_DISPLAY_PRESET', '2': 20},
  ],
};

/// Descriptor for `HelpActionKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List helpActionKindDescriptor = $convert.base64Decode(
    'Cg5IZWxwQWN0aW9uS2luZBIgChxIRUxQX0FDVElPTl9LSU5EX1VOU1BFQ0lGSUVEEAASHQoZSE'
    'VMUF9BQ1RJT05fS0lORF9TRVRfTE9PSxABEiUKIUhFTFBfQUNUSU9OX0tJTkRfU0VUX1NUQUdF'
    'X0xBWU9VVBACEiIKHkhFTFBfQUNUSU9OX0tJTkRfQUREX1NDUklQVFVSRRADEh0KGUhFTFBfQU'
    'NUSU9OX0tJTkRfQUREX0lURU0QBBIeChpIRUxQX0FDVElPTl9LSU5EX01PVkVfSVRFTRAFEiAK'
    'HEhFTFBfQUNUSU9OX0tJTkRfUkVNT1ZFX0lURU0QBhIkCiBIRUxQX0FDVElPTl9LSU5EX0FDQ0'
    'VQVF9TUEVMTElORxAHEiQKIEhFTFBfQUNUSU9OX0tJTkRfUkVKRUNUX1NQRUxMSU5HEAgSHQoZ'
    'SEVMUF9BQ1RJT05fS0lORF9TRVRfVEVYVBAJEiAKHEhFTFBfQUNUSU9OX0tJTkRfU0VUX1NFVF'
    'RJTkcQChIgChxIRUxQX0FDVElPTl9LSU5EX1NUQVJUX1RJTUVSEAsSIAocSEVMUF9BQ1RJT05f'
    'S0lORF9SRVNFVF9USU1FUhAMEiIKHkhFTFBfQUNUSU9OX0tJTkRfU1RBR0VfTUVTU0FHRRANEh'
    '8KG0hFTFBfQUNUSU9OX0tJTkRfU0hPV19TTElERRAOEhkKFUhFTFBfQUNUSU9OX0tJTkRfVU5E'
    'TxAPEh0KGUhFTFBfQUNUSU9OX0tJTkRfUFJFVklPVVMQEBIeChpIRUxQX0FDVElPTl9LSU5EX0'
    'FVVE9fTE9PSxAREiYKIkhFTFBfQUNUSU9OX0tJTkRfQVVUT19TVEFHRV9MQVlPVVQQEhInCiNI'
    'RUxQX0FDVElPTl9LSU5EX1NFVF9ESVNQTEFZX1BSRVNFVBATEigKJEhFTFBfQUNUSU9OX0tJTk'
    'RfQVVUT19ESVNQTEFZX1BSRVNFVBAU');

@$core.Deprecated('Use helpSymptomDescriptor instead')
const HelpSymptom$json = {
  '1': 'HelpSymptom',
  '2': [
    {'1': 'HELP_SYMPTOM_UNSPECIFIED', '2': 0},
    {'1': 'HELP_SYMPTOM_BLACK', '2': 1},
    {'1': 'HELP_SYMPTOM_LYRICS', '2': 2},
    {'1': 'HELP_SYMPTOM_SOUND', '2': 3},
    {'1': 'HELP_SYMPTOM_WRONG_SLIDE', '2': 4},
    {'1': 'HELP_SYMPTOM_STAGE', '2': 5},
    {'1': 'HELP_SYMPTOM_FROZEN', '2': 6},
  ],
};

/// Descriptor for `HelpSymptom`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List helpSymptomDescriptor = $convert.base64Decode(
    'CgtIZWxwU3ltcHRvbRIcChhIRUxQX1NZTVBUT01fVU5TUEVDSUZJRUQQABIWChJIRUxQX1NZTV'
    'BUT01fQkxBQ0sQARIXChNIRUxQX1NZTVBUT01fTFlSSUNTEAISFgoSSEVMUF9TWU1QVE9NX1NP'
    'VU5EEAMSHAoYSEVMUF9TWU1QVE9NX1dST05HX1NMSURFEAQSFgoSSEVMUF9TWU1QVE9NX1NUQU'
    'dFEAUSFwoTSEVMUF9TWU1QVE9NX0ZST1pFThAG');

@$core.Deprecated('Use helpCauseKindDescriptor instead')
const HelpCauseKind$json = {
  '1': 'HelpCauseKind',
  '2': [
    {'1': 'HELP_CAUSE_KIND_UNSPECIFIED', '2': 0},
    {'1': 'HELP_CAUSE_KIND_SLIDE_CLEARED', '2': 1},
    {'1': 'HELP_CAUSE_KIND_NOTHING_ON_AIR', '2': 2},
    {'1': 'HELP_CAUSE_KIND_LOOK_HIDES', '2': 3},
    {'1': 'HELP_CAUSE_KIND_NO_RECEIVER', '2': 4},
    {'1': 'HELP_CAUSE_KIND_NOT_ON_PROGRAM', '2': 5},
    {'1': 'HELP_CAUSE_KIND_NO_DEVICE', '2': 6},
    {'1': 'HELP_CAUSE_KIND_DEVICE_MISSING', '2': 7},
    {'1': 'HELP_CAUSE_KIND_GAIN_LOW', '2': 8},
    {'1': 'HELP_CAUSE_KIND_AUDIO_CLEARED', '2': 9},
    {'1': 'HELP_CAUSE_KIND_NOTHING_SOUNDING', '2': 10},
    {'1': 'HELP_CAUSE_KIND_ON_AIR', '2': 11},
    {'1': 'HELP_CAUSE_KIND_STAGE_EMPTY', '2': 12},
    {'1': 'HELP_CAUSE_KIND_NO_STAGE', '2': 13},
    {'1': 'HELP_CAUSE_KIND_LAYOUT_CLEARED', '2': 14},
  ],
};

/// Descriptor for `HelpCauseKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List helpCauseKindDescriptor = $convert.base64Decode(
    'Cg1IZWxwQ2F1c2VLaW5kEh8KG0hFTFBfQ0FVU0VfS0lORF9VTlNQRUNJRklFRBAAEiEKHUhFTF'
    'BfQ0FVU0VfS0lORF9TTElERV9DTEVBUkVEEAESIgoeSEVMUF9DQVVTRV9LSU5EX05PVEhJTkdf'
    'T05fQUlSEAISHgoaSEVMUF9DQVVTRV9LSU5EX0xPT0tfSElERVMQAxIfChtIRUxQX0NBVVNFX0'
    'tJTkRfTk9fUkVDRUlWRVIQBBIiCh5IRUxQX0NBVVNFX0tJTkRfTk9UX09OX1BST0dSQU0QBRId'
    'ChlIRUxQX0NBVVNFX0tJTkRfTk9fREVWSUNFEAYSIgoeSEVMUF9DQVVTRV9LSU5EX0RFVklDRV'
    '9NSVNTSU5HEAcSHAoYSEVMUF9DQVVTRV9LSU5EX0dBSU5fTE9XEAgSIQodSEVMUF9DQVVTRV9L'
    'SU5EX0FVRElPX0NMRUFSRUQQCRIkCiBIRUxQX0NBVVNFX0tJTkRfTk9USElOR19TT1VORElORx'
    'AKEhoKFkhFTFBfQ0FVU0VfS0lORF9PTl9BSVIQCxIfChtIRUxQX0NBVVNFX0tJTkRfU1RBR0Vf'
    'RU1QVFkQDBIcChhIRUxQX0NBVVNFX0tJTkRfTk9fU1RBR0UQDRIiCh5IRUxQX0NBVVNFX0tJTk'
    'RfTEFZT1VUX0NMRUFSRUQQDg==');

@$core.Deprecated('Use checkKindDescriptor instead')
const CheckKind$json = {
  '1': 'CheckKind',
  '2': [
    {'1': 'CHECK_KIND_UNSPECIFIED', '2': 0},
    {'1': 'CHECK_KIND_LOWER_THIRD_WRAP', '2': 1},
    {'1': 'CHECK_KIND_OUTSIDE_SAFE_AREA', '2': 2},
    {'1': 'CHECK_KIND_UNDER_LED_MASK', '2': 3},
    {'1': 'CHECK_KIND_LOW_CONTRAST', '2': 4},
    {'1': 'CHECK_KIND_MEDIA_MISSING', '2': 5},
    {'1': 'CHECK_KIND_FONT_MISSING', '2': 6},
    {'1': 'CHECK_KIND_DECK_MAY_DIFFER', '2': 7},
    {'1': 'CHECK_KIND_STAGE_SCREEN_MISSING', '2': 8},
    {'1': 'CHECK_KIND_MEDIA_DECODE', '2': 9},
    {'1': 'CHECK_KIND_MEDIA_RANGE', '2': 10},
    {'1': 'CHECK_KIND_COUNTDOWN_START', '2': 11},
    {'1': 'CHECK_KIND_TEXT_FLOOR', '2': 12},
    {'1': 'CHECK_KIND_LYRICS_UNCHECKED', '2': 13},
    {'1': 'CHECK_KIND_MUSIC_DOWNLOADING', '2': 14},
    {'1': 'CHECK_KIND_MUSIC_FAILED', '2': 15},
    {'1': 'CHECK_KIND_CAMERA_SILENT', '2': 16},
  ],
};

/// Descriptor for `CheckKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List checkKindDescriptor = $convert.base64Decode(
    'CglDaGVja0tpbmQSGgoWQ0hFQ0tfS0lORF9VTlNQRUNJRklFRBAAEh8KG0NIRUNLX0tJTkRfTE'
    '9XRVJfVEhJUkRfV1JBUBABEiAKHENIRUNLX0tJTkRfT1VUU0lERV9TQUZFX0FSRUEQAhIdChlD'
    'SEVDS19LSU5EX1VOREVSX0xFRF9NQVNLEAMSGwoXQ0hFQ0tfS0lORF9MT1dfQ09OVFJBU1QQBB'
    'IcChhDSEVDS19LSU5EX01FRElBX01JU1NJTkcQBRIbChdDSEVDS19LSU5EX0ZPTlRfTUlTU0lO'
    'RxAGEh4KGkNIRUNLX0tJTkRfREVDS19NQVlfRElGRkVSEAcSIwofQ0hFQ0tfS0lORF9TVEFHRV'
    '9TQ1JFRU5fTUlTU0lORxAIEhsKF0NIRUNLX0tJTkRfTUVESUFfREVDT0RFEAkSGgoWQ0hFQ0tf'
    'S0lORF9NRURJQV9SQU5HRRAKEh4KGkNIRUNLX0tJTkRfQ09VTlRET1dOX1NUQVJUEAsSGQoVQ0'
    'hFQ0tfS0lORF9URVhUX0ZMT09SEAwSHwobQ0hFQ0tfS0lORF9MWVJJQ1NfVU5DSEVDS0VEEA0S'
    'IAocQ0hFQ0tfS0lORF9NVVNJQ19ET1dOTE9BRElORxAOEhsKF0NIRUNLX0tJTkRfTVVTSUNfRk'
    'FJTEVEEA8SHAoYQ0hFQ0tfS0lORF9DQU1FUkFfU0lMRU5UEBA=');

@$core.Deprecated('Use keyColorDescriptor instead')
const KeyColor$json = {
  '1': 'KeyColor',
  '2': [
    {'1': 'KEY_COLOR_OFF', '2': 0},
    {'1': 'KEY_COLOR_BLACK', '2': 1},
    {'1': 'KEY_COLOR_GREEN', '2': 2},
  ],
};

/// Descriptor for `KeyColor`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List keyColorDescriptor = $convert.base64Decode(
    'CghLZXlDb2xvchIRCg1LRVlfQ09MT1JfT0ZGEAASEwoPS0VZX0NPTE9SX0JMQUNLEAESEwoPS0'
    'VZX0NPTE9SX0dSRUVOEAI=');

@$core.Deprecated('Use errorCodeDescriptor instead')
const ErrorCode$json = {
  '1': 'ErrorCode',
  '2': [
    {'1': 'ERROR_CODE_UNSPECIFIED', '2': 0},
    {'1': 'ERROR_CODE_BAD_REQUEST', '2': 1},
    {'1': 'ERROR_CODE_UNSUPPORTED_PROTOCOL', '2': 2},
    {'1': 'ERROR_CODE_NOT_FOUND', '2': 3},
    {'1': 'ERROR_CODE_STALE_REVISION', '2': 4},
    {'1': 'ERROR_CODE_CORE_UNAVAILABLE', '2': 5},
    {'1': 'ERROR_CODE_REJECTED', '2': 6},
    {'1': 'ERROR_CODE_UNAUTHORIZED', '2': 7},
    {'1': 'ERROR_CODE_CONFIRM_MEANING_CHANGE', '2': 8},
    {'1': 'ERROR_CODE_CHECK_DEFERRED', '2': 9},
    {'1': 'ERROR_CODE_SAVE_FAILED', '2': 10},
  ],
};

/// Descriptor for `ErrorCode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List errorCodeDescriptor = $convert.base64Decode(
    'CglFcnJvckNvZGUSGgoWRVJST1JfQ09ERV9VTlNQRUNJRklFRBAAEhoKFkVSUk9SX0NPREVfQk'
    'FEX1JFUVVFU1QQARIjCh9FUlJPUl9DT0RFX1VOU1VQUE9SVEVEX1BST1RPQ09MEAISGAoURVJS'
    'T1JfQ09ERV9OT1RfRk9VTkQQAxIdChlFUlJPUl9DT0RFX1NUQUxFX1JFVklTSU9OEAQSHwobRV'
    'JST1JfQ09ERV9DT1JFX1VOQVZBSUxBQkxFEAUSFwoTRVJST1JfQ09ERV9SRUpFQ1RFRBAGEhsK'
    'F0VSUk9SX0NPREVfVU5BVVRIT1JJWkVEEAcSJQohRVJST1JfQ09ERV9DT05GSVJNX01FQU5JTk'
    'dfQ0hBTkdFEAgSHQoZRVJST1JfQ09ERV9DSEVDS19ERUZFUlJFRBAJEhoKFkVSUk9SX0NPREVf'
    'U0FWRV9GQUlMRUQQCg==');

@$core.Deprecated('Use bandKindDescriptor instead')
const BandKind$json = {
  '1': 'BandKind',
  '2': [
    {'1': 'BAND_KIND_NONE', '2': 0},
    {'1': 'BAND_KIND_SOFT', '2': 1},
    {'1': 'BAND_KIND_SOLID', '2': 2},
    {'1': 'BAND_KIND_GLASS', '2': 3},
    {'1': 'BAND_KIND_RIBBON', '2': 4},
  ],
};

/// Descriptor for `BandKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List bandKindDescriptor = $convert.base64Decode(
    'CghCYW5kS2luZBISCg5CQU5EX0tJTkRfTk9ORRAAEhIKDkJBTkRfS0lORF9TT0ZUEAESEwoPQk'
    'FORF9LSU5EX1NPTElEEAISEwoPQkFORF9LSU5EX0dMQVNTEAMSFAoQQkFORF9LSU5EX1JJQkJP'
    'ThAE');

@$core.Deprecated('Use fontGroupDescriptor instead')
const FontGroup$json = {
  '1': 'FontGroup',
  '2': [
    {'1': 'FONT_GROUP_UNSPECIFIED', '2': 0},
    {'1': 'FONT_GROUP_LYRICS', '2': 1},
    {'1': 'FONT_GROUP_TITLES', '2': 2},
    {'1': 'FONT_GROUP_VERSES', '2': 3},
  ],
};

/// Descriptor for `FontGroup`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List fontGroupDescriptor = $convert.base64Decode(
    'CglGb250R3JvdXASGgoWRk9OVF9HUk9VUF9VTlNQRUNJRklFRBAAEhUKEUZPTlRfR1JPVVBfTF'
    'lSSUNTEAESFQoRRk9OVF9HUk9VUF9USVRMRVMQAhIVChFGT05UX0dST1VQX1ZFUlNFUxAD');

@$core.Deprecated('Use textBackdropDescriptor instead')
const TextBackdrop$json = {
  '1': 'TextBackdrop',
  '2': [
    {'1': 'TEXT_BACKDROP_SLIDE', '2': 0},
    {'1': 'TEXT_BACKDROP_SOFTEN', '2': 1},
  ],
};

/// Descriptor for `TextBackdrop`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List textBackdropDescriptor = $convert.base64Decode(
    'CgxUZXh0QmFja2Ryb3ASFwoTVEVYVF9CQUNLRFJPUF9TTElERRAAEhgKFFRFWFRfQkFDS0RST1'
    'BfU09GVEVOEAE=');

@$core.Deprecated('Use entranceDescriptor instead')
const Entrance$json = {
  '1': 'Entrance',
  '2': [
    {'1': 'ENTRANCE_NONE', '2': 0},
    {'1': 'ENTRANCE_FADE', '2': 1},
    {'1': 'ENTRANCE_RISE', '2': 2},
    {'1': 'ENTRANCE_LINES', '2': 3},
    {'1': 'ENTRANCE_WORDS', '2': 4},
    {'1': 'ENTRANCE_CHARACTERS', '2': 5},
    {'1': 'ENTRANCE_OFF', '2': 6},
    {'1': 'ENTRANCE_FOCUS_CHARACTERS', '2': 7},
    {'1': 'ENTRANCE_FOCUS_WORDS', '2': 8},
    {'1': 'ENTRANCE_POP_WORDS', '2': 9},
    {'1': 'ENTRANCE_WAVE_CHARACTERS', '2': 10},
    {'1': 'ENTRANCE_SLIDE_LINES', '2': 11},
    {'1': 'ENTRANCE_ZOOM_LINES', '2': 12},
    {'1': 'ENTRANCE_LIGHT_SWEEP', '2': 13},
    {'1': 'ENTRANCE_UNVEIL_LINES', '2': 14},
    {'1': 'ENTRANCE_CURTAIN_LINES', '2': 15},
    {'1': 'ENTRANCE_GATHER_LINES', '2': 16},
    {'1': 'ENTRANCE_CASCADE_LETTERS', '2': 17},
    {'1': 'ENTRANCE_SWING_WORDS', '2': 18},
    {'1': 'ENTRANCE_BOUNCE_WORDS', '2': 19},
    {'1': 'ENTRANCE_FOLD_WORDS', '2': 20},
    {'1': 'ENTRANCE_SCATTER_LETTERS', '2': 21},
    {'1': 'ENTRANCE_ELASTIC_LINES', '2': 22},
    {'1': 'ENTRANCE_CAROUSEL', '2': 23},
  ],
};

/// Descriptor for `Entrance`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List entranceDescriptor = $convert.base64Decode(
    'CghFbnRyYW5jZRIRCg1FTlRSQU5DRV9OT05FEAASEQoNRU5UUkFOQ0VfRkFERRABEhEKDUVOVF'
    'JBTkNFX1JJU0UQAhISCg5FTlRSQU5DRV9MSU5FUxADEhIKDkVOVFJBTkNFX1dPUkRTEAQSFwoT'
    'RU5UUkFOQ0VfQ0hBUkFDVEVSUxAFEhAKDEVOVFJBTkNFX09GRhAGEh0KGUVOVFJBTkNFX0ZPQ1'
    'VTX0NIQVJBQ1RFUlMQBxIYChRFTlRSQU5DRV9GT0NVU19XT1JEUxAIEhYKEkVOVFJBTkNFX1BP'
    'UF9XT1JEUxAJEhwKGEVOVFJBTkNFX1dBVkVfQ0hBUkFDVEVSUxAKEhgKFEVOVFJBTkNFX1NMSU'
    'RFX0xJTkVTEAsSFwoTRU5UUkFOQ0VfWk9PTV9MSU5FUxAMEhgKFEVOVFJBTkNFX0xJR0hUX1NX'
    'RUVQEA0SGQoVRU5UUkFOQ0VfVU5WRUlMX0xJTkVTEA4SGgoWRU5UUkFOQ0VfQ1VSVEFJTl9MSU'
    '5FUxAPEhkKFUVOVFJBTkNFX0dBVEhFUl9MSU5FUxAQEhwKGEVOVFJBTkNFX0NBU0NBREVfTEVU'
    'VEVSUxAREhgKFEVOVFJBTkNFX1NXSU5HX1dPUkRTEBISGQoVRU5UUkFOQ0VfQk9VTkNFX1dPUk'
    'RTEBMSFwoTRU5UUkFOQ0VfRk9MRF9XT1JEUxAUEhwKGEVOVFJBTkNFX1NDQVRURVJfTEVUVEVS'
    'UxAVEhoKFkVOVFJBTkNFX0VMQVNUSUNfTElORVMQFhIVChFFTlRSQU5DRV9DQVJPVVNFTBAX');

@$core.Deprecated('Use revealDirectionDescriptor instead')
const RevealDirection$json = {
  '1': 'RevealDirection',
  '2': [
    {'1': 'REVEAL_DIRECTION_START', '2': 0},
    {'1': 'REVEAL_DIRECTION_CENTER', '2': 1},
    {'1': 'REVEAL_DIRECTION_END', '2': 2},
  ],
};

/// Descriptor for `RevealDirection`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List revealDirectionDescriptor = $convert.base64Decode(
    'Cg9SZXZlYWxEaXJlY3Rpb24SGgoWUkVWRUFMX0RJUkVDVElPTl9TVEFSVBAAEhsKF1JFVkVBTF'
    '9ESVJFQ1RJT05fQ0VOVEVSEAESGAoUUkVWRUFMX0RJUkVDVElPTl9FTkQQAg==');

@$core.Deprecated('Use afterMotionDescriptor instead')
const AfterMotion$json = {
  '1': 'AfterMotion',
  '2': [
    {'1': 'AFTER_MOTION_NONE', '2': 0},
    {'1': 'AFTER_MOTION_GROW', '2': 1},
    {'1': 'AFTER_MOTION_SHRINK', '2': 2},
    {'1': 'AFTER_MOTION_UP', '2': 3},
    {'1': 'AFTER_MOTION_DOWN', '2': 4},
  ],
};

/// Descriptor for `AfterMotion`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List afterMotionDescriptor = $convert.base64Decode(
    'CgtBZnRlck1vdGlvbhIVChFBRlRFUl9NT1RJT05fTk9ORRAAEhUKEUFGVEVSX01PVElPTl9HUk'
    '9XEAESFwoTQUZURVJfTU9USU9OX1NIUklOSxACEhMKD0FGVEVSX01PVElPTl9VUBADEhUKEUFG'
    'VEVSX01PVElPTl9ET1dOEAQ=');

@$core.Deprecated('Use motionAmountDescriptor instead')
const MotionAmount$json = {
  '1': 'MotionAmount',
  '2': [
    {'1': 'MOTION_AMOUNT_SUBTLE', '2': 0},
    {'1': 'MOTION_AMOUNT_STANDARD', '2': 1},
    {'1': 'MOTION_AMOUNT_DRAMATIC', '2': 2},
  ],
};

/// Descriptor for `MotionAmount`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List motionAmountDescriptor = $convert.base64Decode(
    'CgxNb3Rpb25BbW91bnQSGAoUTU9USU9OX0FNT1VOVF9TVUJUTEUQABIaChZNT1RJT05fQU1PVU'
    '5UX1NUQU5EQVJEEAESGgoWTU9USU9OX0FNT1VOVF9EUkFNQVRJQxAC');

@$core.Deprecated('Use laptopStateDescriptor instead')
const LaptopState$json = {
  '1': 'LaptopState',
  '2': [
    {'1': 'LAPTOP_STATE_WAITING', '2': 0},
    {'1': 'LAPTOP_STATE_CONNECTING', '2': 1},
    {'1': 'LAPTOP_STATE_CONNECTED', '2': 2},
  ],
};

/// Descriptor for `LaptopState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List laptopStateDescriptor = $convert.base64Decode(
    'CgtMYXB0b3BTdGF0ZRIYChRMQVBUT1BfU1RBVEVfV0FJVElORxAAEhsKF0xBUFRPUF9TVEFURV'
    '9DT05ORUNUSU5HEAESGgoWTEFQVE9QX1NUQVRFX0NPTk5FQ1RFRBAC');

@$core.Deprecated('Use contentKindDescriptor instead')
const ContentKind$json = {
  '1': 'ContentKind',
  '2': [
    {'1': 'CONTENT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'CONTENT_KIND_FULL_PICTURE', '2': 1},
    {'1': 'CONTENT_KIND_LYRICS', '2': 2},
    {'1': 'CONTENT_KIND_SCRIPTURE', '2': 3},
    {'1': 'CONTENT_KIND_PRESENTATION', '2': 4},
  ],
};

/// Descriptor for `ContentKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List contentKindDescriptor = $convert.base64Decode(
    'CgtDb250ZW50S2luZBIcChhDT05URU5UX0tJTkRfVU5TUEVDSUZJRUQQABIdChlDT05URU5UX0'
    'tJTkRfRlVMTF9QSUNUVVJFEAESFwoTQ09OVEVOVF9LSU5EX0xZUklDUxACEhoKFkNPTlRFTlRf'
    'S0lORF9TQ1JJUFRVUkUQAxIdChlDT05URU5UX0tJTkRfUFJFU0VOVEFUSU9OEAQ=');

@$core.Deprecated('Use layerDescriptor instead')
const Layer$json = {
  '1': 'Layer',
  '2': [
    {'1': 'LAYER_UNSPECIFIED', '2': 0},
    {'1': 'LAYER_ALL', '2': 1},
    {'1': 'LAYER_SLIDE', '2': 2},
    {'1': 'LAYER_BACKGROUND', '2': 3},
    {'1': 'LAYER_PROPS', '2': 4},
    {'1': 'LAYER_MESSAGES', '2': 5},
    {'1': 'LAYER_AUDIO', '2': 6},
  ],
};

/// Descriptor for `Layer`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List layerDescriptor = $convert.base64Decode(
    'CgVMYXllchIVChFMQVlFUl9VTlNQRUNJRklFRBAAEg0KCUxBWUVSX0FMTBABEg8KC0xBWUVSX1'
    'NMSURFEAISFAoQTEFZRVJfQkFDS0dST1VORBADEg8KC0xBWUVSX1BST1BTEAQSEgoOTEFZRVJf'
    'TUVTU0FHRVMQBRIPCgtMQVlFUl9BVURJTxAG');

@$core.Deprecated('Use timerOpDescriptor instead')
const TimerOp$json = {
  '1': 'TimerOp',
  '2': [
    {'1': 'TIMER_OP_UNSPECIFIED', '2': 0},
    {'1': 'TIMER_OP_START', '2': 1},
    {'1': 'TIMER_OP_STOP', '2': 2},
    {'1': 'TIMER_OP_RESTART', '2': 3},
    {'1': 'TIMER_OP_RESET', '2': 4},
    {'1': 'TIMER_OP_SET', '2': 5},
  ],
};

/// Descriptor for `TimerOp`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List timerOpDescriptor = $convert.base64Decode(
    'CgdUaW1lck9wEhgKFFRJTUVSX09QX1VOU1BFQ0lGSUVEEAASEgoOVElNRVJfT1BfU1RBUlQQAR'
    'IRCg1USU1FUl9PUF9TVE9QEAISFAoQVElNRVJfT1BfUkVTVEFSVBADEhIKDlRJTUVSX09QX1JF'
    'U0VUEAQSEAoMVElNRVJfT1BfU0VUEAU=');

@$core.Deprecated('Use mediaEndDescriptor instead')
const MediaEnd$json = {
  '1': 'MediaEnd',
  '2': [
    {'1': 'MEDIA_END_HOLD', '2': 0},
    {'1': 'MEDIA_END_LOOP', '2': 1},
    {'1': 'MEDIA_END_NEXT', '2': 2},
    {'1': 'MEDIA_END_INHERIT', '2': 3},
  ],
};

/// Descriptor for `MediaEnd`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List mediaEndDescriptor = $convert.base64Decode(
    'CghNZWRpYUVuZBISCg5NRURJQV9FTkRfSE9MRBAAEhIKDk1FRElBX0VORF9MT09QEAESEgoOTU'
    'VESUFfRU5EX05FWFQQAhIVChFNRURJQV9FTkRfSU5IRVJJVBAD');

@$core.Deprecated('Use deckPicturesDescriptor instead')
const DeckPictures$json = {
  '1': 'DeckPictures',
  '2': [
    {'1': 'DECK_PICTURES_UNSPECIFIED', '2': 0},
    {'1': 'DECK_PICTURES_PDF', '2': 1},
    {'1': 'DECK_PICTURES_POWERPOINT', '2': 2},
    {'1': 'DECK_PICTURES_CANVA', '2': 4},
    {'1': 'DECK_PICTURES_RENDERER', '2': 3},
  ],
};

/// Descriptor for `DeckPictures`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List deckPicturesDescriptor = $convert.base64Decode(
    'CgxEZWNrUGljdHVyZXMSHQoZREVDS19QSUNUVVJFU19VTlNQRUNJRklFRBAAEhUKEURFQ0tfUE'
    'lDVFVSRVNfUERGEAESHAoYREVDS19QSUNUVVJFU19QT1dFUlBPSU5UEAISFwoTREVDS19QSUNU'
    'VVJFU19DQU5WQRAEEhoKFkRFQ0tfUElDVFVSRVNfUkVOREVSRVIQAw==');

@$core.Deprecated('Use completionTargetDescriptor instead')
const CompletionTarget$json = {
  '1': 'CompletionTarget',
  '2': [
    {'1': 'COMPLETION_TARGET_UNSPECIFIED', '2': 0},
    {'1': 'COMPLETION_TARGET_NEXT', '2': 1},
    {'1': 'COMPLETION_TARGET_FIRST', '2': 2},
  ],
};

/// Descriptor for `CompletionTarget`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List completionTargetDescriptor = $convert.base64Decode(
    'ChBDb21wbGV0aW9uVGFyZ2V0EiEKHUNPTVBMRVRJT05fVEFSR0VUX1VOU1BFQ0lGSUVEEAASGg'
    'oWQ09NUExFVElPTl9UQVJHRVRfTkVYVBABEhsKF0NPTVBMRVRJT05fVEFSR0VUX0ZJUlNUEAI=');

@$core.Deprecated('Use hugSideDescriptor instead')
const HugSide$json = {
  '1': 'HugSide',
  '2': [
    {'1': 'HUG_SIDE_FILL', '2': 0},
    {'1': 'HUG_SIDE_LEFT', '2': 1},
    {'1': 'HUG_SIDE_RIGHT', '2': 2},
    {'1': 'HUG_SIDE_TOP', '2': 3},
    {'1': 'HUG_SIDE_BOTTOM', '2': 4},
    {'1': 'HUG_SIDE_TOP_LEFT', '2': 5},
    {'1': 'HUG_SIDE_TOP_RIGHT', '2': 6},
    {'1': 'HUG_SIDE_HEIGHT', '2': 7},
  ],
};

/// Descriptor for `HugSide`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List hugSideDescriptor = $convert.base64Decode(
    'CgdIdWdTaWRlEhEKDUhVR19TSURFX0ZJTEwQABIRCg1IVUdfU0lERV9MRUZUEAESEgoOSFVHX1'
    'NJREVfUklHSFQQAhIQCgxIVUdfU0lERV9UT1AQAxITCg9IVUdfU0lERV9CT1RUT00QBBIVChFI'
    'VUdfU0lERV9UT1BfTEVGVBAFEhYKEkhVR19TSURFX1RPUF9SSUdIVBAGEhMKD0hVR19TSURFX0'
    'hFSUdIVBAH');

@$core.Deprecated('Use shapeFormDescriptor instead')
const ShapeForm$json = {
  '1': 'ShapeForm',
  '2': [
    {'1': 'SHAPE_FORM_RECTANGLE', '2': 0},
    {'1': 'SHAPE_FORM_ELLIPSE', '2': 1},
    {'1': 'SHAPE_FORM_TRIANGLE', '2': 2},
    {'1': 'SHAPE_FORM_RIGHT_TRIANGLE', '2': 3},
    {'1': 'SHAPE_FORM_DIAMOND', '2': 4},
    {'1': 'SHAPE_FORM_POLYGON', '2': 5},
    {'1': 'SHAPE_FORM_STAR', '2': 6},
    {'1': 'SHAPE_FORM_ARROW', '2': 7},
    {'1': 'SHAPE_FORM_DOUBLE_ARROW', '2': 8},
    {'1': 'SHAPE_FORM_CHEVRON', '2': 9},
    {'1': 'SHAPE_FORM_CROSS', '2': 10},
    {'1': 'SHAPE_FORM_HEART', '2': 11},
    {'1': 'SHAPE_FORM_BUBBLE', '2': 12},
    {'1': 'SHAPE_FORM_LINE', '2': 13},
  ],
};

/// Descriptor for `ShapeForm`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List shapeFormDescriptor = $convert.base64Decode(
    'CglTaGFwZUZvcm0SGAoUU0hBUEVfRk9STV9SRUNUQU5HTEUQABIWChJTSEFQRV9GT1JNX0VMTE'
    'lQU0UQARIXChNTSEFQRV9GT1JNX1RSSUFOR0xFEAISHQoZU0hBUEVfRk9STV9SSUdIVF9UUklB'
    'TkdMRRADEhYKElNIQVBFX0ZPUk1fRElBTU9ORBAEEhYKElNIQVBFX0ZPUk1fUE9MWUdPThAFEh'
    'MKD1NIQVBFX0ZPUk1fU1RBUhAGEhQKEFNIQVBFX0ZPUk1fQVJST1cQBxIbChdTSEFQRV9GT1JN'
    'X0RPVUJMRV9BUlJPVxAIEhYKElNIQVBFX0ZPUk1fQ0hFVlJPThAJEhQKEFNIQVBFX0ZPUk1fQ1'
    'JPU1MQChIUChBTSEFQRV9GT1JNX0hFQVJUEAsSFQoRU0hBUEVfRk9STV9CVUJCTEUQDBITCg9T'
    'SEFQRV9GT1JNX0xJTkUQDQ==');

@$core.Deprecated('Use dashDescriptor instead')
const Dash$json = {
  '1': 'Dash',
  '2': [
    {'1': 'DASH_SOLID', '2': 0},
    {'1': 'DASH_DASHED', '2': 1},
    {'1': 'DASH_DOTTED', '2': 2},
  ],
};

/// Descriptor for `Dash`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List dashDescriptor = $convert.base64Decode(
    'CgREYXNoEg4KCkRBU0hfU09MSUQQABIPCgtEQVNIX0RBU0hFRBABEg8KC0RBU0hfRE9UVEVEEA'
    'I=');

@$core.Deprecated('Use alignDescriptor instead')
const Align$json = {
  '1': 'Align',
  '2': [
    {'1': 'ALIGN_CENTER', '2': 0},
    {'1': 'ALIGN_LEFT', '2': 1},
    {'1': 'ALIGN_RIGHT', '2': 2},
    {'1': 'ALIGN_JUSTIFIED', '2': 3},
  ],
};

/// Descriptor for `Align`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List alignDescriptor = $convert.base64Decode(
    'CgVBbGlnbhIQCgxBTElHTl9DRU5URVIQABIOCgpBTElHTl9MRUZUEAESDwoLQUxJR05fUklHSF'
    'QQAhITCg9BTElHTl9KVVNUSUZJRUQQAw==');

@$core.Deprecated('Use vAlignDescriptor instead')
const VAlign$json = {
  '1': 'VAlign',
  '2': [
    {'1': 'V_ALIGN_MIDDLE', '2': 0},
    {'1': 'V_ALIGN_TOP', '2': 1},
    {'1': 'V_ALIGN_BOTTOM', '2': 2},
  ],
};

/// Descriptor for `VAlign`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List vAlignDescriptor = $convert.base64Decode(
    'CgZWQWxpZ24SEgoOVl9BTElHTl9NSURETEUQABIPCgtWX0FMSUdOX1RPUBABEhIKDlZfQUxJR0'
    '5fQk9UVE9NEAI=');

@$core.Deprecated('Use textScaleDescriptor instead')
const TextScale$json = {
  '1': 'TextScale',
  '2': [
    {'1': 'TEXT_SCALE_SHRINK_TO_FIT', '2': 0},
    {'1': 'TEXT_SCALE_FIXED', '2': 1},
    {'1': 'TEXT_SCALE_GROW_AND_SHRINK', '2': 2},
  ],
};

/// Descriptor for `TextScale`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List textScaleDescriptor = $convert.base64Decode(
    'CglUZXh0U2NhbGUSHAoYVEVYVF9TQ0FMRV9TSFJJTktfVE9fRklUEAASFAoQVEVYVF9TQ0FMRV'
    '9GSVhFRBABEh4KGlRFWFRfU0NBTEVfR1JPV19BTkRfU0hSSU5LEAI=');

@$core.Deprecated('Use textFieldDescriptor instead')
const TextField$json = {
  '1': 'TextField',
  '2': [
    {'1': 'TEXT_FIELD_TYPED', '2': 0},
    {'1': 'TEXT_FIELD_SPEAKER', '2': 1},
    {'1': 'TEXT_FIELD_TOPIC', '2': 2},
    {'1': 'TEXT_FIELD_SEGMENT', '2': 3},
    {'1': 'TEXT_FIELD_INITIALS', '2': 4},
    {'1': 'TEXT_FIELD_TITLE', '2': 5},
    {'1': 'TEXT_FIELD_SERVICE', '2': 6},
    {'1': 'TEXT_FIELD_CLOCK', '2': 7},
    {'1': 'TEXT_FIELD_COUNTDOWN', '2': 8},
    {'1': 'TEXT_FIELD_LINES', '2': 9},
  ],
};

/// Descriptor for `TextField`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List textFieldDescriptor = $convert.base64Decode(
    'CglUZXh0RmllbGQSFAoQVEVYVF9GSUVMRF9UWVBFRBAAEhYKElRFWFRfRklFTERfU1BFQUtFUh'
    'ABEhQKEFRFWFRfRklFTERfVE9QSUMQAhIWChJURVhUX0ZJRUxEX1NFR01FTlQQAxIXChNURVhU'
    'X0ZJRUxEX0lOSVRJQUxTEAQSFAoQVEVYVF9GSUVMRF9USVRMRRAFEhYKElRFWFRfRklFTERfU0'
    'VSVklDRRAGEhQKEFRFWFRfRklFTERfQ0xPQ0sQBxIYChRURVhUX0ZJRUxEX0NPVU5URE9XThAI'
    'EhQKEFRFWFRfRklFTERfTElORVMQCQ==');

@$core.Deprecated('Use receivesDescriptor instead')
const Receives$json = {
  '1': 'Receives',
  '2': [
    {'1': 'RECEIVES_NOTHING', '2': 0},
    {'1': 'RECEIVES_DECKS', '2': 1},
    {'1': 'RECEIVES_ANNOUNCEMENTS', '2': 2},
  ],
};

/// Descriptor for `Receives`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List receivesDescriptor = $convert.base64Decode(
    'CghSZWNlaXZlcxIUChBSRUNFSVZFU19OT1RISU5HEAASEgoOUkVDRUlWRVNfREVDS1MQARIaCh'
    'ZSRUNFSVZFU19BTk5PVU5DRU1FTlRTEAI=');

@$core.Deprecated('Use itemLevelDescriptor instead')
const ItemLevel$json = {
  '1': 'ItemLevel',
  '2': [
    {'1': 'ITEM_LEVEL_RUNDOWN', '2': 0},
    {'1': 'ITEM_LEVEL_TEMPLATE', '2': 1},
  ],
};

/// Descriptor for `ItemLevel`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List itemLevelDescriptor = $convert.base64Decode(
    'CglJdGVtTGV2ZWwSFgoSSVRFTV9MRVZFTF9SVU5ET1dOEAASFwoTSVRFTV9MRVZFTF9URU1QTE'
    'FURRAB');

@$core.Deprecated('Use planPositionDescriptor instead')
const PlanPosition$json = {
  '1': 'PlanPosition',
  '2': [
    {'1': 'PLAN_POSITION_UNSPECIFIED', '2': 0},
    {'1': 'PLAN_POSITION_BEFORE', '2': 1},
    {'1': 'PLAN_POSITION_AFTER', '2': 2},
  ],
};

/// Descriptor for `PlanPosition`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List planPositionDescriptor = $convert.base64Decode(
    'CgxQbGFuUG9zaXRpb24SHQoZUExBTl9QT1NJVElPTl9VTlNQRUNJRklFRBAAEhgKFFBMQU5fUE'
    '9TSVRJT05fQkVGT1JFEAESFwoTUExBTl9QT1NJVElPTl9BRlRFUhAC');

@$core.Deprecated('Use sdiProblemDescriptor instead')
const SdiProblem$json = {
  '1': 'SdiProblem',
  '2': [
    {'1': 'SDI_PROBLEM_UNSPECIFIED', '2': 0},
    {'1': 'SDI_PROBLEM_NOT_CONNECTED', '2': 1},
    {'1': 'SDI_PROBLEM_IN_USE', '2': 2},
    {'1': 'SDI_PROBLEM_FORMAT', '2': 3},
    {'1': 'SDI_PROBLEM_NO_KEY', '2': 4},
  ],
};

/// Descriptor for `SdiProblem`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List sdiProblemDescriptor = $convert.base64Decode(
    'CgpTZGlQcm9ibGVtEhsKF1NESV9QUk9CTEVNX1VOU1BFQ0lGSUVEEAASHQoZU0RJX1BST0JMRU'
    '1fTk9UX0NPTk5FQ1RFRBABEhYKElNESV9QUk9CTEVNX0lOX1VTRRACEhYKElNESV9QUk9CTEVN'
    'X0ZPUk1BVBADEhYKElNESV9QUk9CTEVNX05PX0tFWRAE');

@$core.Deprecated('Use audioSinkDescriptor instead')
const AudioSink$json = {
  '1': 'AudioSink',
  '2': [
    {'1': 'AUDIO_SINK_UNSPECIFIED', '2': 0},
    {'1': 'AUDIO_SINK_DISABLED', '2': 1},
    {'1': 'AUDIO_SINK_STARTING', '2': 2},
    {'1': 'AUDIO_SINK_PLAYING', '2': 3},
    {'1': 'AUDIO_SINK_UNAVAILABLE', '2': 4},
    {'1': 'AUDIO_SINK_UNHEARD', '2': 5},
  ],
};

/// Descriptor for `AudioSink`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List audioSinkDescriptor = $convert.base64Decode(
    'CglBdWRpb1NpbmsSGgoWQVVESU9fU0lOS19VTlNQRUNJRklFRBAAEhcKE0FVRElPX1NJTktfRE'
    'lTQUJMRUQQARIXChNBVURJT19TSU5LX1NUQVJUSU5HEAISFgoSQVVESU9fU0lOS19QTEFZSU5H'
    'EAMSGgoWQVVESU9fU0lOS19VTkFWQUlMQUJMRRAEEhYKEkFVRElPX1NJTktfVU5IRUFSRBAF');

@$core.Deprecated('Use healthLevelDescriptor instead')
const HealthLevel$json = {
  '1': 'HealthLevel',
  '2': [
    {'1': 'HEALTH_LEVEL_UNSPECIFIED', '2': 0},
    {'1': 'HEALTH_LEVEL_OK', '2': 1},
    {'1': 'HEALTH_LEVEL_WARNING', '2': 2},
    {'1': 'HEALTH_LEVEL_CRITICAL', '2': 3},
  ],
};

/// Descriptor for `HealthLevel`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List healthLevelDescriptor = $convert.base64Decode(
    'CgtIZWFsdGhMZXZlbBIcChhIRUFMVEhfTEVWRUxfVU5TUEVDSUZJRUQQABITCg9IRUFMVEhfTE'
    'VWRUxfT0sQARIYChRIRUFMVEhfTEVWRUxfV0FSTklORxACEhkKFUhFQUxUSF9MRVZFTF9DUklU'
    'SUNBTBAD');

@$core.Deprecated('Use studioAppDescriptor instead')
const StudioApp$json = {
  '1': 'StudioApp',
  '2': [
    {'1': 'STUDIO_APP_UNSPECIFIED', '2': 0},
    {'1': 'STUDIO_APP_MYPRESENTER', '2': 1},
    {'1': 'STUDIO_APP_VMIX', '2': 2},
    {'1': 'STUDIO_APP_OBS', '2': 3},
    {'1': 'STUDIO_APP_NETWORK', '2': 4},
  ],
};

/// Descriptor for `StudioApp`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List studioAppDescriptor = $convert.base64Decode(
    'CglTdHVkaW9BcHASGgoWU1RVRElPX0FQUF9VTlNQRUNJRklFRBAAEhoKFlNUVURJT19BUFBfTV'
    'lQUkVTRU5URVIQARITCg9TVFVESU9fQVBQX1ZNSVgQAhISCg5TVFVESU9fQVBQX09CUxADEhYK'
    'ElNUVURJT19BUFBfTkVUV09SSxAE');

@$core.Deprecated('Use healthCheckDescriptor instead')
const HealthCheck$json = {
  '1': 'HealthCheck',
  '2': [
    {'1': 'HEALTH_CHECK_UNSPECIFIED', '2': 0},
    {'1': 'HEALTH_CHECK_FRAME_RATE', '2': 1},
    {'1': 'HEALTH_CHECK_RESOLUTION', '2': 2},
    {'1': 'HEALTH_CHECK_NDI_BANDWIDTH', '2': 3},
    {'1': 'HEALTH_CHECK_NDI_SOURCE', '2': 4},
    {'1': 'HEALTH_CHECK_NDI_LATENCY', '2': 5},
    {'1': 'HEALTH_CHECK_NDI_SYNC', '2': 6},
    {'1': 'HEALTH_CHECK_ENCODER', '2': 7},
    {'1': 'HEALTH_CHECK_BITRATE', '2': 8},
    {'1': 'HEALTH_CHECK_KEYFRAME', '2': 9},
    {'1': 'HEALTH_CHECK_SAMPLE_RATE', '2': 10},
    {'1': 'HEALTH_CHECK_COLOUR', '2': 11},
    {'1': 'HEALTH_CHECK_SKIPPED_FRAMES', '2': 12},
    {'1': 'HEALTH_CHECK_CONGESTION', '2': 13},
    {'1': 'HEALTH_CHECK_NO_RECEIVER', '2': 14},
    {'1': 'HEALTH_CHECK_ALPHA', '2': 15},
    {'1': 'HEALTH_CHECK_LINK_SPEED', '2': 16},
    {'1': 'HEALTH_CHECK_UNREACHABLE', '2': 17},
    {'1': 'HEALTH_CHECK_OUTPUT_AUDIO_GAP', '2': 18},
    {'1': 'HEALTH_CHECK_OUTPUT_VIDEO_OVERRUN', '2': 19},
    {'1': 'HEALTH_CHECK_RENDERER', '2': 20},
    {'1': 'HEALTH_CHECK_FRAME_BUDGET', '2': 21},
    {'1': 'HEALTH_CHECK_AUDIO_SINK', '2': 22},
    {'1': 'HEALTH_CHECK_DECODER', '2': 23},
    {'1': 'HEALTH_CHECK_RENDER_STALLED', '2': 24},
    {'1': 'HEALTH_CHECK_DISPLAY_UNAVAILABLE', '2': 25},
    {'1': 'HEALTH_CHECK_OBS_RENDER_LAG', '2': 26},
    {'1': 'HEALTH_CHECK_CAMERA', '2': 27},
  ],
};

/// Descriptor for `HealthCheck`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List healthCheckDescriptor = $convert.base64Decode(
    'CgtIZWFsdGhDaGVjaxIcChhIRUFMVEhfQ0hFQ0tfVU5TUEVDSUZJRUQQABIbChdIRUFMVEhfQ0'
    'hFQ0tfRlJBTUVfUkFURRABEhsKF0hFQUxUSF9DSEVDS19SRVNPTFVUSU9OEAISHgoaSEVBTFRI'
    'X0NIRUNLX05ESV9CQU5EV0lEVEgQAxIbChdIRUFMVEhfQ0hFQ0tfTkRJX1NPVVJDRRAEEhwKGE'
    'hFQUxUSF9DSEVDS19ORElfTEFURU5DWRAFEhkKFUhFQUxUSF9DSEVDS19ORElfU1lOQxAGEhgK'
    'FEhFQUxUSF9DSEVDS19FTkNPREVSEAcSGAoUSEVBTFRIX0NIRUNLX0JJVFJBVEUQCBIZChVIRU'
    'FMVEhfQ0hFQ0tfS0VZRlJBTUUQCRIcChhIRUFMVEhfQ0hFQ0tfU0FNUExFX1JBVEUQChIXChNI'
    'RUFMVEhfQ0hFQ0tfQ09MT1VSEAsSHwobSEVBTFRIX0NIRUNLX1NLSVBQRURfRlJBTUVTEAwSGw'
    'oXSEVBTFRIX0NIRUNLX0NPTkdFU1RJT04QDRIcChhIRUFMVEhfQ0hFQ0tfTk9fUkVDRUlWRVIQ'
    'DhIWChJIRUFMVEhfQ0hFQ0tfQUxQSEEQDxIbChdIRUFMVEhfQ0hFQ0tfTElOS19TUEVFRBAQEh'
    'wKGEhFQUxUSF9DSEVDS19VTlJFQUNIQUJMRRAREiEKHUhFQUxUSF9DSEVDS19PVVRQVVRfQVVE'
    'SU9fR0FQEBISJQohSEVBTFRIX0NIRUNLX09VVFBVVF9WSURFT19PVkVSUlVOEBMSGQoVSEVBTF'
    'RIX0NIRUNLX1JFTkRFUkVSEBQSHQoZSEVBTFRIX0NIRUNLX0ZSQU1FX0JVREdFVBAVEhsKF0hF'
    'QUxUSF9DSEVDS19BVURJT19TSU5LEBYSGAoUSEVBTFRIX0NIRUNLX0RFQ09ERVIQFxIfChtIRU'
    'FMVEhfQ0hFQ0tfUkVOREVSX1NUQUxMRUQQGBIkCiBIRUFMVEhfQ0hFQ0tfRElTUExBWV9VTkFW'
    'QUlMQUJMRRAZEh8KG0hFQUxUSF9DSEVDS19PQlNfUkVOREVSX0xBRxAaEhcKE0hFQUxUSF9DSE'
    'VDS19DQU1FUkEQGw==');

@$core.Deprecated('Use fixKindDescriptor instead')
const FixKind$json = {
  '1': 'FixKind',
  '2': [
    {'1': 'FIX_KIND_UNSPECIFIED', '2': 0},
    {'1': 'FIX_KIND_AUTOMATIC', '2': 1},
    {'1': 'FIX_KIND_MANUAL', '2': 2},
  ],
};

/// Descriptor for `FixKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List fixKindDescriptor = $convert.base64Decode(
    'CgdGaXhLaW5kEhgKFEZJWF9LSU5EX1VOU1BFQ0lGSUVEEAASFgoSRklYX0tJTkRfQVVUT01BVE'
    'lDEAESEwoPRklYX0tJTkRfTUFOVUFMEAI=');

@$core.Deprecated('Use fixStateDescriptor instead')
const FixState$json = {
  '1': 'FixState',
  '2': [
    {'1': 'FIX_STATE_OPEN', '2': 0},
    {'1': 'FIX_STATE_WAITING', '2': 1},
    {'1': 'FIX_STATE_FIXED', '2': 2},
    {'1': 'FIX_STATE_FAILED', '2': 3},
    {'1': 'FIX_STATE_RESTART', '2': 4},
  ],
};

/// Descriptor for `FixState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List fixStateDescriptor = $convert.base64Decode(
    'CghGaXhTdGF0ZRISCg5GSVhfU1RBVEVfT1BFThAAEhUKEUZJWF9TVEFURV9XQUlUSU5HEAESEw'
    'oPRklYX1NUQVRFX0ZJWEVEEAISFAoQRklYX1NUQVRFX0ZBSUxFRBADEhUKEUZJWF9TVEFURV9S'
    'RVNUQVJUEAQ=');

@$core.Deprecated('Use clientMessageDescriptor instead')
const ClientMessage$json = {
  '1': 'ClientMessage',
  '2': [
    {
      '1': 'hello',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Hello',
      '9': 0,
      '10': 'hello'
    },
    {
      '1': 'request',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Request',
      '9': 0,
      '10': 'request'
    },
    {
      '1': 'authenticate',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Authenticate',
      '9': 0,
      '10': 'authenticate'
    },
  ],
  '8': [
    {'1': 'msg'},
  ],
};

/// Descriptor for `ClientMessage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List clientMessageDescriptor = $convert.base64Decode(
    'Cg1DbGllbnRNZXNzYWdlEjEKBWhlbGxvGAEgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkhlbG'
    'xvSABSBWhlbGxvEjcKB3JlcXVlc3QYAiABKAsyGy5teXByZXNlbnRlci5hcGkudjEuUmVxdWVz'
    'dEgAUgdyZXF1ZXN0EkYKDGF1dGhlbnRpY2F0ZRgDIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS'
    '5BdXRoZW50aWNhdGVIAFIMYXV0aGVudGljYXRlQgUKA21zZw==');

@$core.Deprecated('Use serverMessageDescriptor instead')
const ServerMessage$json = {
  '1': 'ServerMessage',
  '2': [
    {
      '1': 'welcome',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Welcome',
      '9': 0,
      '10': 'welcome'
    },
    {
      '1': 'response',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Response',
      '9': 0,
      '10': 'response'
    },
    {
      '1': 'event',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Event',
      '9': 0,
      '10': 'event'
    },
    {
      '1': 'telemetry',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Telemetry',
      '9': 0,
      '10': 'telemetry'
    },
    {
      '1': 'snapshot',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Snapshot',
      '9': 0,
      '10': 'snapshot'
    },
    {
      '1': 'auth_challenge',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AuthChallenge',
      '9': 0,
      '10': 'authChallenge'
    },
    {
      '1': 'help',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpAnswer',
      '9': 0,
      '10': 'help'
    },
    {
      '1': 'web_preview_frame',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.WebPreviewFrame',
      '9': 0,
      '10': 'webPreviewFrame'
    },
    {
      '1': 'deck_progress',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckProgress',
      '9': 0,
      '10': 'deckProgress'
    },
    {
      '1': 'web_scene',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.WebScene',
      '9': 0,
      '10': 'webScene'
    },
  ],
  '8': [
    {'1': 'msg'},
  ],
};

/// Descriptor for `ServerMessage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List serverMessageDescriptor = $convert.base64Decode(
    'Cg1TZXJ2ZXJNZXNzYWdlEjcKB3dlbGNvbWUYASABKAsyGy5teXByZXNlbnRlci5hcGkudjEuV2'
    'VsY29tZUgAUgd3ZWxjb21lEjoKCHJlc3BvbnNlGAIgASgLMhwubXlwcmVzZW50ZXIuYXBpLnYx'
    'LlJlc3BvbnNlSABSCHJlc3BvbnNlEjEKBWV2ZW50GAMgASgLMhkubXlwcmVzZW50ZXIuYXBpLn'
    'YxLkV2ZW50SABSBWV2ZW50Ej0KCXRlbGVtZXRyeRgEIAEoCzIdLm15cHJlc2VudGVyLmFwaS52'
    'MS5UZWxlbWV0cnlIAFIJdGVsZW1ldHJ5EjoKCHNuYXBzaG90GAUgASgLMhwubXlwcmVzZW50ZX'
    'IuYXBpLnYxLlNuYXBzaG90SABSCHNuYXBzaG90EkoKDmF1dGhfY2hhbGxlbmdlGAYgASgLMiEu'
    'bXlwcmVzZW50ZXIuYXBpLnYxLkF1dGhDaGFsbGVuZ2VIAFINYXV0aENoYWxsZW5nZRI0CgRoZW'
    'xwGAcgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLkhlbHBBbnN3ZXJIAFIEaGVscBJRChF3ZWJf'
    'cHJldmlld19mcmFtZRgIIAEoCzIjLm15cHJlc2VudGVyLmFwaS52MS5XZWJQcmV2aWV3RnJhbW'
    'VIAFIPd2ViUHJldmlld0ZyYW1lEkcKDWRlY2tfcHJvZ3Jlc3MYCSABKAsyIC5teXByZXNlbnRl'
    'ci5hcGkudjEuRGVja1Byb2dyZXNzSABSDGRlY2tQcm9ncmVzcxI7Cgl3ZWJfc2NlbmUYCiABKA'
    'syHC5teXByZXNlbnRlci5hcGkudjEuV2ViU2NlbmVIAFIId2ViU2NlbmVCBQoDbXNn');

@$core.Deprecated('Use deckProgressDescriptor instead')
const DeckProgress$json = {
  '1': 'DeckProgress',
  '2': [
    {'1': 'request_id', '3': 1, '4': 1, '5': 4, '10': 'requestId'},
    {
      '1': 'phase',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.DeckProgress.Phase',
      '10': 'phase'
    },
    {'1': 'family', '3': 3, '4': 1, '5': 9, '10': 'family'},
    {'1': 'completed', '3': 4, '4': 1, '5': 13, '10': 'completed'},
    {'1': 'total', '3': 5, '4': 1, '5': 13, '10': 'total'},
    {'1': 'canva_steps', '3': 6, '4': 1, '5': 13, '10': 'canvaSteps'},
  ],
  '4': [DeckProgress_Phase$json],
};

@$core.Deprecated('Use deckProgressDescriptor instead')
const DeckProgress_Phase$json = {
  '1': 'Phase',
  '2': [
    {'1': 'CHECKING', '2': 0},
    {'1': 'DOWNLOADING', '2': 1},
    {'1': 'RENDERING', '2': 2},
    {'1': 'SAVING', '2': 3},
    {'1': 'CANVA_QUEUED', '2': 4},
    {'1': 'CANVA_LINK', '2': 5},
    {'1': 'CANVA_OPENING', '2': 6},
    {'1': 'CANVA_SLIDES', '2': 7},
    {'1': 'CANVA_MEDIA', '2': 8},
    {'1': 'CANVA_FINISHING', '2': 9},
    {'1': 'DRIVE_CHECK', '2': 10},
    {'1': 'DRIVE_RECEIVE', '2': 11},
  ],
};

/// Descriptor for `DeckProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckProgressDescriptor = $convert.base64Decode(
    'CgxEZWNrUHJvZ3Jlc3MSHQoKcmVxdWVzdF9pZBgBIAEoBFIJcmVxdWVzdElkEjwKBXBoYXNlGA'
    'IgASgOMiYubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2tQcm9ncmVzcy5QaGFzZVIFcGhhc2USFgoG'
    'ZmFtaWx5GAMgASgJUgZmYW1pbHkSHAoJY29tcGxldGVkGAQgASgNUgljb21wbGV0ZWQSFAoFdG'
    '90YWwYBSABKA1SBXRvdGFsEh8KC2NhbnZhX3N0ZXBzGAYgASgNUgpjYW52YVN0ZXBzItIBCgVQ'
    'aGFzZRIMCghDSEVDS0lORxAAEg8KC0RPV05MT0FESU5HEAESDQoJUkVOREVSSU5HEAISCgoGU0'
    'FWSU5HEAMSEAoMQ0FOVkFfUVVFVUVEEAQSDgoKQ0FOVkFfTElOSxAFEhEKDUNBTlZBX09QRU5J'
    'TkcQBhIQCgxDQU5WQV9TTElERVMQBxIPCgtDQU5WQV9NRURJQRAIEhMKD0NBTlZBX0ZJTklTSE'
    'lORxAJEg8KC0RSSVZFX0NIRUNLEAoSEQoNRFJJVkVfUkVDRUlWRRAL');

@$core.Deprecated('Use authChallengeDescriptor instead')
const AuthChallenge$json = {
  '1': 'AuthChallenge',
  '2': [
    {'1': 'salt', '3': 1, '4': 1, '5': 9, '10': 'salt'},
    {'1': 'challenge', '3': 2, '4': 1, '5': 9, '10': 'challenge'},
  ],
};

/// Descriptor for `AuthChallenge`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authChallengeDescriptor = $convert.base64Decode(
    'Cg1BdXRoQ2hhbGxlbmdlEhIKBHNhbHQYASABKAlSBHNhbHQSHAoJY2hhbGxlbmdlGAIgASgJUg'
    'ljaGFsbGVuZ2U=');

@$core.Deprecated('Use authenticateDescriptor instead')
const Authenticate$json = {
  '1': 'Authenticate',
  '2': [
    {'1': 'response', '3': 1, '4': 1, '5': 9, '10': 'response'},
  ],
};

/// Descriptor for `Authenticate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List authenticateDescriptor = $convert
    .base64Decode('CgxBdXRoZW50aWNhdGUSGgoIcmVzcG9uc2UYASABKAlSCHJlc3BvbnNl');

@$core.Deprecated('Use helloDescriptor instead')
const Hello$json = {
  '1': 'Hello',
  '2': [
    {'1': 'protocol_major', '3': 1, '4': 1, '5': 13, '10': 'protocolMajor'},
    {'1': 'protocol_minor', '3': 2, '4': 1, '5': 13, '10': 'protocolMinor'},
    {'1': 'client', '3': 3, '4': 1, '5': 9, '10': 'client'},
    {'1': 'resume_session', '3': 4, '4': 1, '5': 9, '10': 'resumeSession'},
    {'1': 'resume_after_seq', '3': 5, '4': 1, '5': 4, '10': 'resumeAfterSeq'},
    {'1': 'telemetry', '3': 6, '4': 1, '5': 8, '10': 'telemetry'},
  ],
};

/// Descriptor for `Hello`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helloDescriptor = $convert.base64Decode(
    'CgVIZWxsbxIlCg5wcm90b2NvbF9tYWpvchgBIAEoDVINcHJvdG9jb2xNYWpvchIlCg5wcm90b2'
    'NvbF9taW5vchgCIAEoDVINcHJvdG9jb2xNaW5vchIWCgZjbGllbnQYAyABKAlSBmNsaWVudBIl'
    'Cg5yZXN1bWVfc2Vzc2lvbhgEIAEoCVINcmVzdW1lU2Vzc2lvbhIoChByZXN1bWVfYWZ0ZXJfc2'
    'VxGAUgASgEUg5yZXN1bWVBZnRlclNlcRIcCgl0ZWxlbWV0cnkYBiABKAhSCXRlbGVtZXRyeQ==');

@$core.Deprecated('Use welcomeDescriptor instead')
const Welcome$json = {
  '1': 'Welcome',
  '2': [
    {'1': 'protocol_major', '3': 1, '4': 1, '5': 13, '10': 'protocolMajor'},
    {'1': 'protocol_minor', '3': 2, '4': 1, '5': 13, '10': 'protocolMinor'},
    {'1': 'session', '3': 3, '4': 1, '5': 9, '10': 'session'},
    {'1': 'seq', '3': 4, '4': 1, '5': 4, '10': 'seq'},
    {'1': 'resumed', '3': 5, '4': 1, '5': 8, '10': 'resumed'},
    {'1': 'read_only', '3': 6, '4': 1, '5': 8, '10': 'readOnly'},
    {'1': 'web_previews', '3': 7, '4': 1, '5': 8, '10': 'webPreviews'},
  ],
};

/// Descriptor for `Welcome`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List welcomeDescriptor = $convert.base64Decode(
    'CgdXZWxjb21lEiUKDnByb3RvY29sX21ham9yGAEgASgNUg1wcm90b2NvbE1ham9yEiUKDnByb3'
    'RvY29sX21pbm9yGAIgASgNUg1wcm90b2NvbE1pbm9yEhgKB3Nlc3Npb24YAyABKAlSB3Nlc3Np'
    'b24SEAoDc2VxGAQgASgEUgNzZXESGAoHcmVzdW1lZBgFIAEoCFIHcmVzdW1lZBIbCglyZWFkX2'
    '9ubHkYBiABKAhSCHJlYWRPbmx5EiEKDHdlYl9wcmV2aWV3cxgHIAEoCFILd2ViUHJldmlld3M=');

@$core.Deprecated('Use requestDescriptor instead')
const Request$json = {
  '1': 'Request',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 4, '10': 'id'},
    {'1': 'beat', '3': 2, '4': 1, '5': 4, '10': 'beat'},
    {
      '1': 'list_presentations',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ListPresentations',
      '9': 0,
      '10': 'listPresentations'
    },
    {
      '1': 'get_presentation',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetPresentation',
      '9': 0,
      '10': 'getPresentation'
    },
    {
      '1': 'get_playlists',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetPlaylists',
      '9': 0,
      '10': 'getPlaylists'
    },
    {
      '1': 'edit_presentation',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditPresentation',
      '9': 0,
      '10': 'editPresentation'
    },
    {
      '1': 'edit_playlist',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditPlaylist',
      '9': 0,
      '10': 'editPlaylist'
    },
    {
      '1': 'live',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveCommand',
      '9': 0,
      '10': 'live'
    },
    {
      '1': 'get_setup',
      '3': 40,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetSetup',
      '9': 0,
      '10': 'getSetup'
    },
    {
      '1': 'set_settings',
      '3': 41,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetSettings',
      '9': 0,
      '10': 'setSettings'
    },
    {
      '1': 'new_token',
      '3': 42,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.NewToken',
      '9': 0,
      '10': 'newToken'
    },
    {
      '1': 'play_test_tone',
      '3': 43,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlayTestTone',
      '9': 0,
      '10': 'playTestTone'
    },
    {
      '1': 'list_bibles',
      '3': 44,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ListBibles',
      '9': 0,
      '10': 'listBibles'
    },
    {
      '1': 'lookup_scripture',
      '3': 45,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LookupScripture',
      '9': 0,
      '10': 'lookupScripture'
    },
    {
      '1': 'search_scripture',
      '3': 46,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SearchScripture',
      '9': 0,
      '10': 'searchScripture'
    },
    {
      '1': 'make_scripture',
      '3': 47,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MakeScripture',
      '9': 0,
      '10': 'makeScripture'
    },
    {
      '1': 'set_previews',
      '3': 48,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetPreviews',
      '9': 0,
      '10': 'setPreviews'
    },
    {
      '1': 'get_suggestions',
      '3': 49,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetSuggestions',
      '9': 0,
      '10': 'getSuggestions'
    },
    {
      '1': 'propose_song',
      '3': 50,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ProposeSong',
      '9': 0,
      '10': 'proposeSong'
    },
    {
      '1': 'search_library',
      '3': 51,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SearchLibrary',
      '9': 0,
      '10': 'searchLibrary'
    },
    {
      '1': 'check_playlist',
      '3': 52,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CheckPlaylist',
      '9': 0,
      '10': 'checkPlaylist'
    },
    {
      '1': 'rename_look',
      '3': 53,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenameLook',
      '9': 0,
      '10': 'renameLook'
    },
    {
      '1': 'ask_help',
      '3': 54,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AskHelp',
      '9': 0,
      '10': 'askHelp'
    },
    {
      '1': 'diagnose',
      '3': 55,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Diagnose',
      '9': 0,
      '10': 'diagnose'
    },
    {
      '1': 'import_deck',
      '3': 56,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportDeck',
      '9': 0,
      '10': 'importDeck'
    },
    {
      '1': 'identify_displays',
      '3': 57,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.IdentifyDisplays',
      '9': 0,
      '10': 'identifyDisplays'
    },
    {
      '1': 'import_propresenter',
      '3': 58,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportProPresenter',
      '9': 0,
      '10': 'importPropresenter'
    },
    {
      '1': 'get_looks',
      '3': 59,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetLooks',
      '9': 0,
      '10': 'getLooks'
    },
    {
      '1': 'apply_update',
      '3': 60,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ApplyUpdate',
      '9': 0,
      '10': 'applyUpdate'
    },
    {
      '1': 'allow_ndi',
      '3': 61,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AllowNdi',
      '9': 0,
      '10': 'allowNdi'
    },
    {
      '1': 'check_for_updates',
      '3': 64,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CheckForUpdates',
      '9': 0,
      '10': 'checkForUpdates'
    },
    {
      '1': 'edit_look',
      '3': 62,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditLook',
      '9': 0,
      '10': 'editLook'
    },
    {'1': 'test_signal', '3': 97, '4': 1, '5': 9, '9': 0, '10': 'testSignal'},
    {
      '1': 'get_health',
      '3': 70,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetHealth',
      '9': 0,
      '10': 'getHealth'
    },
    {
      '1': 'apply_fixes',
      '3': 71,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ApplyFixes',
      '9': 0,
      '10': 'applyFixes'
    },
    {
      '1': 'undo_fix',
      '3': 72,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.UndoFix',
      '9': 0,
      '10': 'undoFix'
    },
    {
      '1': 'rename_stage_layout',
      '3': 63,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenameStageLayout',
      '9': 0,
      '10': 'renameStageLayout'
    },
    {
      '1': 'restore_backup',
      '3': 65,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RestoreBackup',
      '9': 0,
      '10': 'restoreBackup'
    },
    {
      '1': 'edit_stage_layout',
      '3': 66,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditStageLayout',
      '9': 0,
      '10': 'editStageLayout'
    },
    {
      '1': 'get_usage',
      '3': 67,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetUsage',
      '9': 0,
      '10': 'getUsage'
    },
    {
      '1': 'fit_text',
      '3': 68,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.FitText',
      '9': 0,
      '10': 'fitText'
    },
    {
      '1': 'edit_template',
      '3': 73,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditTemplate',
      '9': 0,
      '10': 'editTemplate'
    },
    {
      '1': 'edit_rundown',
      '3': 74,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditRundown',
      '9': 0,
      '10': 'editRundown'
    },
    {
      '1': 'get_display_presets',
      '3': 75,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetDisplayPresets',
      '9': 0,
      '10': 'getDisplayPresets'
    },
    {
      '1': 'edit_display_preset',
      '3': 76,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditDisplayPreset',
      '9': 0,
      '10': 'editDisplayPreset'
    },
    {
      '1': 'rename_display_preset',
      '3': 77,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenameDisplayPreset',
      '9': 0,
      '10': 'renameDisplayPreset'
    },
    {
      '1': 'import_media',
      '3': 78,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportMedia',
      '9': 0,
      '10': 'importMedia'
    },
    {
      '1': 'list_media',
      '3': 79,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ListMedia',
      '9': 0,
      '10': 'listMedia'
    },
    {
      '1': 'fit_saved_lyrics',
      '3': 80,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.FitSavedLyrics',
      '9': 0,
      '10': 'fitSavedLyrics'
    },
    {
      '1': 'media_poster',
      '3': 81,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaPosterRequest',
      '9': 0,
      '10': 'mediaPoster'
    },
    {
      '1': 'check_rundown_files',
      '3': 82,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CheckPlaylist',
      '9': 0,
      '10': 'checkRundownFiles'
    },
    {
      '1': 'get_plan_sync',
      '3': 98,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'getPlanSync'
    },
    {
      '1': 'get_booth_access',
      '3': 83,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'getBoothAccess'
    },
    {
      '1': 'set_booth_access',
      '3': 84,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetBoothAccess',
      '9': 0,
      '10': 'setBoothAccess'
    },
    {
      '1': 'check_lyrics',
      '3': 85,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CheckLyrics',
      '9': 0,
      '10': 'checkLyrics'
    },
    {
      '1': 'duplicate_display_preset',
      '3': 86,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DuplicateDisplayPreset',
      '9': 0,
      '10': 'duplicateDisplayPreset'
    },
    {
      '1': 'list_plan_attachments',
      '3': 87,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachmentCard',
      '9': 0,
      '10': 'listPlanAttachments'
    },
    {
      '1': 'import_plan_attachment',
      '3': 88,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportPlanAttachment',
      '9': 0,
      '10': 'importPlanAttachment'
    },
    {
      '1': 'set_media_collection',
      '3': 89,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetMediaCollection',
      '9': 0,
      '10': 'setMediaCollection'
    },
    {
      '1': 'publish_plan_attachment',
      '3': 93,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PublishPlanAttachment',
      '9': 0,
      '10': 'publishPlanAttachment'
    },
    {
      '1': 'deck_phone',
      '3': 95,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckPhone',
      '9': 0,
      '10': 'deckPhone'
    },
    {
      '1': 'get_deck_page',
      '3': 96,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GetDeckPage',
      '9': 0,
      '10': 'getDeckPage'
    },
    {
      '1': 'render_output',
      '3': 94,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenderOutput',
      '9': 0,
      '10': 'renderOutput'
    },
    {
      '1': 'disconnect_laptop',
      '3': 99,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'disconnectLaptop'
    },
    {
      '1': 'inspect_music_link',
      '3': 100,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.InspectMusicLink',
      '9': 0,
      '10': 'inspectMusicLink'
    },
    {
      '1': 'font_samples',
      '3': 101,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.FontSamples',
      '9': 0,
      '10': 'fontSamples'
    },
    {
      '1': 'edit_background',
      '3': 102,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditBackground',
      '9': 0,
      '10': 'editBackground'
    },
    {
      '1': 'render_background',
      '3': 103,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenderBackground',
      '9': 0,
      '10': 'renderBackground'
    },
    {
      '1': 'import_songs',
      '3': 104,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportSongs',
      '9': 0,
      '10': 'importSongs'
    },
    {
      '1': 'import_bible',
      '3': 105,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportBible',
      '9': 0,
      '10': 'importBible'
    },
    {
      '1': 'find_cameras',
      '3': 106,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'findCameras'
    },
    {
      '1': 'find_controllers',
      '3': 107,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.FindControllers',
      '9': 0,
      '10': 'findControllers'
    },
  ],
  '8': [
    {'1': 'body'},
  ],
};

/// Descriptor for `Request`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List requestDescriptor = $convert.base64Decode(
    'CgdSZXF1ZXN0Eg4KAmlkGAEgASgEUgJpZBISCgRiZWF0GAIgASgEUgRiZWF0ElYKEmxpc3RfcH'
    'Jlc2VudGF0aW9ucxgKIAEoCzIlLm15cHJlc2VudGVyLmFwaS52MS5MaXN0UHJlc2VudGF0aW9u'
    'c0gAUhFsaXN0UHJlc2VudGF0aW9ucxJQChBnZXRfcHJlc2VudGF0aW9uGAsgASgLMiMubXlwcm'
    'VzZW50ZXIuYXBpLnYxLkdldFByZXNlbnRhdGlvbkgAUg9nZXRQcmVzZW50YXRpb24SRwoNZ2V0'
    'X3BsYXlsaXN0cxgMIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5HZXRQbGF5bGlzdHNIAFIMZ2'
    'V0UGxheWxpc3RzElMKEWVkaXRfcHJlc2VudGF0aW9uGBQgASgLMiQubXlwcmVzZW50ZXIuYXBp'
    'LnYxLkVkaXRQcmVzZW50YXRpb25IAFIQZWRpdFByZXNlbnRhdGlvbhJHCg1lZGl0X3BsYXlsaX'
    'N0GBUgASgLMiAubXlwcmVzZW50ZXIuYXBpLnYxLkVkaXRQbGF5bGlzdEgAUgxlZGl0UGxheWxp'
    'c3QSNQoEbGl2ZRgeIAEoCzIfLm15cHJlc2VudGVyLmFwaS52MS5MaXZlQ29tbWFuZEgAUgRsaX'
    'ZlEjsKCWdldF9zZXR1cBgoIAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS5HZXRTZXR1cEgAUghn'
    'ZXRTZXR1cBJECgxzZXRfc2V0dGluZ3MYKSABKAsyHy5teXByZXNlbnRlci5hcGkudjEuU2V0U2'
    'V0dGluZ3NIAFILc2V0U2V0dGluZ3MSOwoJbmV3X3Rva2VuGCogASgLMhwubXlwcmVzZW50ZXIu'
    'YXBpLnYxLk5ld1Rva2VuSABSCG5ld1Rva2VuEkgKDnBsYXlfdGVzdF90b25lGCsgASgLMiAubX'
    'lwcmVzZW50ZXIuYXBpLnYxLlBsYXlUZXN0VG9uZUgAUgxwbGF5VGVzdFRvbmUSQQoLbGlzdF9i'
    'aWJsZXMYLCABKAsyHi5teXByZXNlbnRlci5hcGkudjEuTGlzdEJpYmxlc0gAUgpsaXN0QmlibG'
    'VzElAKEGxvb2t1cF9zY3JpcHR1cmUYLSABKAsyIy5teXByZXNlbnRlci5hcGkudjEuTG9va3Vw'
    'U2NyaXB0dXJlSABSD2xvb2t1cFNjcmlwdHVyZRJQChBzZWFyY2hfc2NyaXB0dXJlGC4gASgLMi'
    'MubXlwcmVzZW50ZXIuYXBpLnYxLlNlYXJjaFNjcmlwdHVyZUgAUg9zZWFyY2hTY3JpcHR1cmUS'
    'SgoObWFrZV9zY3JpcHR1cmUYLyABKAsyIS5teXByZXNlbnRlci5hcGkudjEuTWFrZVNjcmlwdH'
    'VyZUgAUg1tYWtlU2NyaXB0dXJlEkQKDHNldF9wcmV2aWV3cxgwIAEoCzIfLm15cHJlc2VudGVy'
    'LmFwaS52MS5TZXRQcmV2aWV3c0gAUgtzZXRQcmV2aWV3cxJNCg9nZXRfc3VnZ2VzdGlvbnMYMS'
    'ABKAsyIi5teXByZXNlbnRlci5hcGkudjEuR2V0U3VnZ2VzdGlvbnNIAFIOZ2V0U3VnZ2VzdGlv'
    'bnMSRAoMcHJvcG9zZV9zb25nGDIgASgLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLlByb3Bvc2VTb2'
    '5nSABSC3Byb3Bvc2VTb25nEkoKDnNlYXJjaF9saWJyYXJ5GDMgASgLMiEubXlwcmVzZW50ZXIu'
    'YXBpLnYxLlNlYXJjaExpYnJhcnlIAFINc2VhcmNoTGlicmFyeRJKCg5jaGVja19wbGF5bGlzdB'
    'g0IAEoCzIhLm15cHJlc2VudGVyLmFwaS52MS5DaGVja1BsYXlsaXN0SABSDWNoZWNrUGxheWxp'
    'c3QSQQoLcmVuYW1lX2xvb2sYNSABKAsyHi5teXByZXNlbnRlci5hcGkudjEuUmVuYW1lTG9va0'
    'gAUgpyZW5hbWVMb29rEjgKCGFza19oZWxwGDYgASgLMhsubXlwcmVzZW50ZXIuYXBpLnYxLkFz'
    'a0hlbHBIAFIHYXNrSGVscBI6CghkaWFnbm9zZRg3IAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS'
    '5EaWFnbm9zZUgAUghkaWFnbm9zZRJBCgtpbXBvcnRfZGVjaxg4IAEoCzIeLm15cHJlc2VudGVy'
    'LmFwaS52MS5JbXBvcnREZWNrSABSCmltcG9ydERlY2sSUwoRaWRlbnRpZnlfZGlzcGxheXMYOS'
    'ABKAsyJC5teXByZXNlbnRlci5hcGkudjEuSWRlbnRpZnlEaXNwbGF5c0gAUhBpZGVudGlmeURp'
    'c3BsYXlzElkKE2ltcG9ydF9wcm9wcmVzZW50ZXIYOiABKAsyJi5teXByZXNlbnRlci5hcGkudj'
    'EuSW1wb3J0UHJvUHJlc2VudGVySABSEmltcG9ydFByb3ByZXNlbnRlchI7CglnZXRfbG9va3MY'
    'OyABKAsyHC5teXByZXNlbnRlci5hcGkudjEuR2V0TG9va3NIAFIIZ2V0TG9va3MSRAoMYXBwbH'
    'lfdXBkYXRlGDwgASgLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkFwcGx5VXBkYXRlSABSC2FwcGx5'
    'VXBkYXRlEjsKCWFsbG93X25kaRg9IAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS5BbGxvd05kaU'
    'gAUghhbGxvd05kaRJRChFjaGVja19mb3JfdXBkYXRlcxhAIAEoCzIjLm15cHJlc2VudGVyLmFw'
    'aS52MS5DaGVja0ZvclVwZGF0ZXNIAFIPY2hlY2tGb3JVcGRhdGVzEjsKCWVkaXRfbG9vaxg+IA'
    'EoCzIcLm15cHJlc2VudGVyLmFwaS52MS5FZGl0TG9va0gAUghlZGl0TG9vaxIhCgt0ZXN0X3Np'
    'Z25hbBhhIAEoCUgAUgp0ZXN0U2lnbmFsEj4KCmdldF9oZWFsdGgYRiABKAsyHS5teXByZXNlbn'
    'Rlci5hcGkudjEuR2V0SGVhbHRoSABSCWdldEhlYWx0aBJBCgthcHBseV9maXhlcxhHIAEoCzIe'
    'Lm15cHJlc2VudGVyLmFwaS52MS5BcHBseUZpeGVzSABSCmFwcGx5Rml4ZXMSOAoIdW5kb19maX'
    'gYSCABKAsyGy5teXByZXNlbnRlci5hcGkudjEuVW5kb0ZpeEgAUgd1bmRvRml4ElcKE3JlbmFt'
    'ZV9zdGFnZV9sYXlvdXQYPyABKAsyJS5teXByZXNlbnRlci5hcGkudjEuUmVuYW1lU3RhZ2VMYX'
    'lvdXRIAFIRcmVuYW1lU3RhZ2VMYXlvdXQSSgoOcmVzdG9yZV9iYWNrdXAYQSABKAsyIS5teXBy'
    'ZXNlbnRlci5hcGkudjEuUmVzdG9yZUJhY2t1cEgAUg1yZXN0b3JlQmFja3VwElEKEWVkaXRfc3'
    'RhZ2VfbGF5b3V0GEIgASgLMiMubXlwcmVzZW50ZXIuYXBpLnYxLkVkaXRTdGFnZUxheW91dEgA'
    'Ug9lZGl0U3RhZ2VMYXlvdXQSOwoJZ2V0X3VzYWdlGEMgASgLMhwubXlwcmVzZW50ZXIuYXBpLn'
    'YxLkdldFVzYWdlSABSCGdldFVzYWdlEjgKCGZpdF90ZXh0GEQgASgLMhsubXlwcmVzZW50ZXIu'
    'YXBpLnYxLkZpdFRleHRIAFIHZml0VGV4dBJHCg1lZGl0X3RlbXBsYXRlGEkgASgLMiAubXlwcm'
    'VzZW50ZXIuYXBpLnYxLkVkaXRUZW1wbGF0ZUgAUgxlZGl0VGVtcGxhdGUSRAoMZWRpdF9ydW5k'
    'b3duGEogASgLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkVkaXRSdW5kb3duSABSC2VkaXRSdW5kb3'
    'duElcKE2dldF9kaXNwbGF5X3ByZXNldHMYSyABKAsyJS5teXByZXNlbnRlci5hcGkudjEuR2V0'
    'RGlzcGxheVByZXNldHNIAFIRZ2V0RGlzcGxheVByZXNldHMSVwoTZWRpdF9kaXNwbGF5X3ByZX'
    'NldBhMIAEoCzIlLm15cHJlc2VudGVyLmFwaS52MS5FZGl0RGlzcGxheVByZXNldEgAUhFlZGl0'
    'RGlzcGxheVByZXNldBJdChVyZW5hbWVfZGlzcGxheV9wcmVzZXQYTSABKAsyJy5teXByZXNlbn'
    'Rlci5hcGkudjEuUmVuYW1lRGlzcGxheVByZXNldEgAUhNyZW5hbWVEaXNwbGF5UHJlc2V0EkQK'
    'DGltcG9ydF9tZWRpYRhOIAEoCzIfLm15cHJlc2VudGVyLmFwaS52MS5JbXBvcnRNZWRpYUgAUg'
    'tpbXBvcnRNZWRpYRI+CgpsaXN0X21lZGlhGE8gASgLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkxp'
    'c3RNZWRpYUgAUglsaXN0TWVkaWESTgoQZml0X3NhdmVkX2x5cmljcxhQIAEoCzIiLm15cHJlc2'
    'VudGVyLmFwaS52MS5GaXRTYXZlZEx5cmljc0gAUg5maXRTYXZlZEx5cmljcxJLCgxtZWRpYV9w'
    'b3N0ZXIYUSABKAsyJi5teXByZXNlbnRlci5hcGkudjEuTWVkaWFQb3N0ZXJSZXF1ZXN0SABSC2'
    '1lZGlhUG9zdGVyElMKE2NoZWNrX3J1bmRvd25fZmlsZXMYUiABKAsyIS5teXByZXNlbnRlci5h'
    'cGkudjEuQ2hlY2tQbGF5bGlzdEgAUhFjaGVja1J1bmRvd25GaWxlcxI/Cg1nZXRfcGxhbl9zeW'
    '5jGGIgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSC2dldFBsYW5TeW5jEkUKEGdl'
    'dF9ib290aF9hY2Nlc3MYUyABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdHlIAFIOZ2V0Qm'
    '9vdGhBY2Nlc3MSTgoQc2V0X2Jvb3RoX2FjY2VzcxhUIAEoCzIiLm15cHJlc2VudGVyLmFwaS52'
    'MS5TZXRCb290aEFjY2Vzc0gAUg5zZXRCb290aEFjY2VzcxJECgxjaGVja19seXJpY3MYVSABKA'
    'syHy5teXByZXNlbnRlci5hcGkudjEuQ2hlY2tMeXJpY3NIAFILY2hlY2tMeXJpY3MSZgoYZHVw'
    'bGljYXRlX2Rpc3BsYXlfcHJlc2V0GFYgASgLMioubXlwcmVzZW50ZXIuYXBpLnYxLkR1cGxpY2'
    'F0ZURpc3BsYXlQcmVzZXRIAFIWZHVwbGljYXRlRGlzcGxheVByZXNldBJcChVsaXN0X3BsYW5f'
    'YXR0YWNobWVudHMYVyABKAsyJi5teXByZXNlbnRlci5hcGkudjEuUGxhbkF0dGFjaG1lbnRDYX'
    'JkSABSE2xpc3RQbGFuQXR0YWNobWVudHMSYAoWaW1wb3J0X3BsYW5fYXR0YWNobWVudBhYIAEo'
    'CzIoLm15cHJlc2VudGVyLmFwaS52MS5JbXBvcnRQbGFuQXR0YWNobWVudEgAUhRpbXBvcnRQbG'
    'FuQXR0YWNobWVudBJaChRzZXRfbWVkaWFfY29sbGVjdGlvbhhZIAEoCzImLm15cHJlc2VudGVy'
    'LmFwaS52MS5TZXRNZWRpYUNvbGxlY3Rpb25IAFISc2V0TWVkaWFDb2xsZWN0aW9uEmMKF3B1Ym'
    'xpc2hfcGxhbl9hdHRhY2htZW50GF0gASgLMikubXlwcmVzZW50ZXIuYXBpLnYxLlB1Ymxpc2hQ'
    'bGFuQXR0YWNobWVudEgAUhVwdWJsaXNoUGxhbkF0dGFjaG1lbnQSPgoKZGVja19waG9uZRhfIA'
    'EoCzIdLm15cHJlc2VudGVyLmFwaS52MS5EZWNrUGhvbmVIAFIJZGVja1Bob25lEkUKDWdldF9k'
    'ZWNrX3BhZ2UYYCABKAsyHy5teXByZXNlbnRlci5hcGkudjEuR2V0RGVja1BhZ2VIAFILZ2V0RG'
    'Vja1BhZ2USRwoNcmVuZGVyX291dHB1dBheIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5SZW5k'
    'ZXJPdXRwdXRIAFIMcmVuZGVyT3V0cHV0EkgKEWRpc2Nvbm5lY3RfbGFwdG9wGGMgASgLMhkubX'
    'lwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSEGRpc2Nvbm5lY3RMYXB0b3ASVAoSaW5zcGVjdF9t'
    'dXNpY19saW5rGGQgASgLMiQubXlwcmVzZW50ZXIuYXBpLnYxLkluc3BlY3RNdXNpY0xpbmtIAF'
    'IQaW5zcGVjdE11c2ljTGluaxJECgxmb250X3NhbXBsZXMYZSABKAsyHy5teXByZXNlbnRlci5h'
    'cGkudjEuRm9udFNhbXBsZXNIAFILZm9udFNhbXBsZXMSTQoPZWRpdF9iYWNrZ3JvdW5kGGYgAS'
    'gLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkVkaXRCYWNrZ3JvdW5kSABSDmVkaXRCYWNrZ3JvdW5k'
    'ElMKEXJlbmRlcl9iYWNrZ3JvdW5kGGcgASgLMiQubXlwcmVzZW50ZXIuYXBpLnYxLlJlbmRlck'
    'JhY2tncm91bmRIAFIQcmVuZGVyQmFja2dyb3VuZBJECgxpbXBvcnRfc29uZ3MYaCABKAsyHy5t'
    'eXByZXNlbnRlci5hcGkudjEuSW1wb3J0U29uZ3NIAFILaW1wb3J0U29uZ3MSRAoMaW1wb3J0X2'
    'JpYmxlGGkgASgLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkltcG9ydEJpYmxlSABSC2ltcG9ydEJp'
    'YmxlEj4KDGZpbmRfY2FtZXJhcxhqIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUg'
    'tmaW5kQ2FtZXJhcxJQChBmaW5kX2NvbnRyb2xsZXJzGGsgASgLMiMubXlwcmVzZW50ZXIuYXBp'
    'LnYxLkZpbmRDb250cm9sbGVyc0gAUg9maW5kQ29udHJvbGxlcnNCBgoEYm9keQ==');

@$core.Deprecated('Use responseDescriptor instead')
const Response$json = {
  '1': 'Response',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 4, '10': 'id'},
    {
      '1': 'done',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Done',
      '9': 0,
      '10': 'done'
    },
    {
      '1': 'presentations',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationList',
      '9': 0,
      '10': 'presentations'
    },
    {
      '1': 'presentation',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationDoc',
      '9': 0,
      '10': 'presentation'
    },
    {
      '1': 'playlists',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistList',
      '9': 0,
      '10': 'playlists'
    },
    {
      '1': 'setup',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetupInfo',
      '9': 0,
      '10': 'setup'
    },
    {
      '1': 'bibles',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BibleList',
      '9': 0,
      '10': 'bibles'
    },
    {
      '1': 'scripture',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Scripture',
      '9': 0,
      '10': 'scripture'
    },
    {
      '1': 'scripture_hits',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ScriptureHits',
      '9': 0,
      '10': 'scriptureHits'
    },
    {
      '1': 'previews',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PreviewsInfo',
      '9': 0,
      '10': 'previews'
    },
    {
      '1': 'suggestions',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Suggestions',
      '9': 0,
      '10': 'suggestions'
    },
    {
      '1': 'song_proposal',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SongProposal',
      '9': 0,
      '10': 'songProposal'
    },
    {
      '1': 'library_hits',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LibraryHits',
      '9': 0,
      '10': 'libraryHits'
    },
    {
      '1': 'playlist_check',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistCheck',
      '9': 0,
      '10': 'playlistCheck'
    },
    {
      '1': 'error',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Error',
      '9': 0,
      '10': 'error'
    },
    {
      '1': 'diagnosis',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Diagnosis',
      '9': 0,
      '10': 'diagnosis'
    },
    {
      '1': 'deck_imported',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckImported',
      '9': 0,
      '10': 'deckImported'
    },
    {
      '1': 'looks',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LookList',
      '9': 0,
      '10': 'looks'
    },
    {
      '1': 'import_report',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportReport',
      '9': 0,
      '10': 'importReport'
    },
    {
      '1': 'health',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HealthReport',
      '9': 0,
      '10': 'health'
    },
    {
      '1': 'usage',
      '3': 21,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Usage',
      '9': 0,
      '10': 'usage'
    },
    {
      '1': 'text_fit',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextFit',
      '9': 0,
      '10': 'textFit'
    },
    {
      '1': 'display_presets',
      '3': 23,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPresetList',
      '9': 0,
      '10': 'displayPresets'
    },
    {
      '1': 'media_shelf',
      '3': 24,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaShelf',
      '9': 0,
      '10': 'mediaShelf'
    },
    {
      '1': 'media_poster',
      '3': 25,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaPoster',
      '9': 0,
      '10': 'mediaPoster'
    },
    {
      '1': 'booth_access',
      '3': 26,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BoothAccess',
      '9': 0,
      '10': 'boothAccess'
    },
    {
      '1': 'lyric_review',
      '3': 27,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricReview',
      '9': 0,
      '10': 'lyricReview'
    },
    {
      '1': 'plan_attachments',
      '3': 28,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachmentList',
      '9': 0,
      '10': 'planAttachments'
    },
    {
      '1': 'output_picture',
      '3': 29,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.OutputPicture',
      '9': 0,
      '10': 'outputPicture'
    },
    {
      '1': 'deck_page',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckPagePreview',
      '9': 0,
      '10': 'deckPage'
    },
    {
      '1': 'canva_media',
      '3': 31,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CanvaMediaPreview',
      '9': 0,
      '10': 'canvaMedia'
    },
    {
      '1': 'plan_sync',
      '3': 32,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanSync',
      '9': 0,
      '10': 'planSync'
    },
    {
      '1': 'music_link',
      '3': 40,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MusicLink',
      '9': 0,
      '10': 'musicLink'
    },
    {
      '1': 'font_samples',
      '3': 41,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.FontSamplePictures',
      '9': 0,
      '10': 'fontSamples'
    },
    {
      '1': 'background_picture',
      '3': 42,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BackgroundPicture',
      '9': 0,
      '10': 'backgroundPicture'
    },
    {
      '1': 'cameras',
      '3': 43,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CameraList',
      '9': 0,
      '10': 'cameras'
    },
    {
      '1': 'controllers',
      '3': 44,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ControllerList',
      '9': 0,
      '10': 'controllers'
    },
  ],
  '8': [
    {'1': 'result'},
  ],
};

/// Descriptor for `Response`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List responseDescriptor = $convert.base64Decode(
    'CghSZXNwb25zZRIOCgJpZBgBIAEoBFICaWQSLgoEZG9uZRgCIAEoCzIYLm15cHJlc2VudGVyLm'
    'FwaS52MS5Eb25lSABSBGRvbmUSTAoNcHJlc2VudGF0aW9ucxgDIAEoCzIkLm15cHJlc2VudGVy'
    'LmFwaS52MS5QcmVzZW50YXRpb25MaXN0SABSDXByZXNlbnRhdGlvbnMSSQoMcHJlc2VudGF0aW'
    '9uGAQgASgLMiMubXlwcmVzZW50ZXIuYXBpLnYxLlByZXNlbnRhdGlvbkRvY0gAUgxwcmVzZW50'
    'YXRpb24SQAoJcGxheWxpc3RzGAUgASgLMiAubXlwcmVzZW50ZXIuYXBpLnYxLlBsYXlsaXN0TG'
    'lzdEgAUglwbGF5bGlzdHMSNQoFc2V0dXAYBiABKAsyHS5teXByZXNlbnRlci5hcGkudjEuU2V0'
    'dXBJbmZvSABSBXNldHVwEjcKBmJpYmxlcxgHIAEoCzIdLm15cHJlc2VudGVyLmFwaS52MS5CaW'
    'JsZUxpc3RIAFIGYmlibGVzEj0KCXNjcmlwdHVyZRgIIAEoCzIdLm15cHJlc2VudGVyLmFwaS52'
    'MS5TY3JpcHR1cmVIAFIJc2NyaXB0dXJlEkoKDnNjcmlwdHVyZV9oaXRzGAkgASgLMiEubXlwcm'
    'VzZW50ZXIuYXBpLnYxLlNjcmlwdHVyZUhpdHNIAFINc2NyaXB0dXJlSGl0cxI+CghwcmV2aWV3'
    'cxgKIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5QcmV2aWV3c0luZm9IAFIIcHJldmlld3MSQw'
    'oLc3VnZ2VzdGlvbnMYCyABKAsyHy5teXByZXNlbnRlci5hcGkudjEuU3VnZ2VzdGlvbnNIAFIL'
    'c3VnZ2VzdGlvbnMSRwoNc29uZ19wcm9wb3NhbBgMIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS'
    '5Tb25nUHJvcG9zYWxIAFIMc29uZ1Byb3Bvc2FsEkQKDGxpYnJhcnlfaGl0cxgNIAEoCzIfLm15'
    'cHJlc2VudGVyLmFwaS52MS5MaWJyYXJ5SGl0c0gAUgtsaWJyYXJ5SGl0cxJKCg5wbGF5bGlzdF'
    '9jaGVjaxgOIAEoCzIhLm15cHJlc2VudGVyLmFwaS52MS5QbGF5bGlzdENoZWNrSABSDXBsYXls'
    'aXN0Q2hlY2sSMQoFZXJyb3IYDyABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRXJyb3JIAFIFZX'
    'Jyb3ISPQoJZGlhZ25vc2lzGBAgASgLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkRpYWdub3Npc0gA'
    'UglkaWFnbm9zaXMSRwoNZGVja19pbXBvcnRlZBgRIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS'
    '5EZWNrSW1wb3J0ZWRIAFIMZGVja0ltcG9ydGVkEjQKBWxvb2tzGBIgASgLMhwubXlwcmVzZW50'
    'ZXIuYXBpLnYxLkxvb2tMaXN0SABSBWxvb2tzEkcKDWltcG9ydF9yZXBvcnQYEyABKAsyIC5teX'
    'ByZXNlbnRlci5hcGkudjEuSW1wb3J0UmVwb3J0SABSDGltcG9ydFJlcG9ydBI6CgZoZWFsdGgY'
    'FCABKAsyIC5teXByZXNlbnRlci5hcGkudjEuSGVhbHRoUmVwb3J0SABSBmhlYWx0aBIxCgV1c2'
    'FnZRgVIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5Vc2FnZUgAUgV1c2FnZRI4Cgh0ZXh0X2Zp'
    'dBgWIAEoCzIbLm15cHJlc2VudGVyLmFwaS52MS5UZXh0Rml0SABSB3RleHRGaXQSUAoPZGlzcG'
    'xheV9wcmVzZXRzGBcgASgLMiUubXlwcmVzZW50ZXIuYXBpLnYxLkRpc3BsYXlQcmVzZXRMaXN0'
    'SABSDmRpc3BsYXlQcmVzZXRzEkEKC21lZGlhX3NoZWxmGBggASgLMh4ubXlwcmVzZW50ZXIuYX'
    'BpLnYxLk1lZGlhU2hlbGZIAFIKbWVkaWFTaGVsZhJECgxtZWRpYV9wb3N0ZXIYGSABKAsyHy5t'
    'eXByZXNlbnRlci5hcGkudjEuTWVkaWFQb3N0ZXJIAFILbWVkaWFQb3N0ZXISRAoMYm9vdGhfYW'
    'NjZXNzGBogASgLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkJvb3RoQWNjZXNzSABSC2Jvb3RoQWNj'
    'ZXNzEkQKDGx5cmljX3JldmlldxgbIAEoCzIfLm15cHJlc2VudGVyLmFwaS52MS5MeXJpY1Jldm'
    'lld0gAUgtseXJpY1JldmlldxJTChBwbGFuX2F0dGFjaG1lbnRzGBwgASgLMiYubXlwcmVzZW50'
    'ZXIuYXBpLnYxLlBsYW5BdHRhY2htZW50TGlzdEgAUg9wbGFuQXR0YWNobWVudHMSSgoOb3V0cH'
    'V0X3BpY3R1cmUYHSABKAsyIS5teXByZXNlbnRlci5hcGkudjEuT3V0cHV0UGljdHVyZUgAUg1v'
    'dXRwdXRQaWN0dXJlEkIKCWRlY2tfcGFnZRgeIAEoCzIjLm15cHJlc2VudGVyLmFwaS52MS5EZW'
    'NrUGFnZVByZXZpZXdIAFIIZGVja1BhZ2USSAoLY2FudmFfbWVkaWEYHyABKAsyJS5teXByZXNl'
    'bnRlci5hcGkudjEuQ2FudmFNZWRpYVByZXZpZXdIAFIKY2FudmFNZWRpYRI7CglwbGFuX3N5bm'
    'MYICABKAsyHC5teXByZXNlbnRlci5hcGkudjEuUGxhblN5bmNIAFIIcGxhblN5bmMSPgoKbXVz'
    'aWNfbGluaxgoIAEoCzIdLm15cHJlc2VudGVyLmFwaS52MS5NdXNpY0xpbmtIAFIJbXVzaWNMaW'
    '5rEksKDGZvbnRfc2FtcGxlcxgpIAEoCzImLm15cHJlc2VudGVyLmFwaS52MS5Gb250U2FtcGxl'
    'UGljdHVyZXNIAFILZm9udFNhbXBsZXMSVgoSYmFja2dyb3VuZF9waWN0dXJlGCogASgLMiUubX'
    'lwcmVzZW50ZXIuYXBpLnYxLkJhY2tncm91bmRQaWN0dXJlSABSEWJhY2tncm91bmRQaWN0dXJl'
    'EjoKB2NhbWVyYXMYKyABKAsyHi5teXByZXNlbnRlci5hcGkudjEuQ2FtZXJhTGlzdEgAUgdjYW'
    '1lcmFzEkYKC2NvbnRyb2xsZXJzGCwgASgLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkNvbnRyb2xs'
    'ZXJMaXN0SABSC2NvbnRyb2xsZXJzQggKBnJlc3VsdA==');

@$core.Deprecated('Use setBoothAccessDescriptor instead')
const SetBoothAccess$json = {
  '1': 'SetBoothAccess',
  '2': [
    {
      '1': 'enabled',
      '3': 1,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'enabled',
      '17': true
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '9': 1, '10': 'name', '17': true},
    {
      '1': 'passcode',
      '3': 3,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'passcode',
      '17': true
    },
    {
      '1': 'browser_control',
      '3': 4,
      '4': 1,
      '5': 8,
      '9': 3,
      '10': 'browserControl',
      '17': true
    },
    {
      '1': 'disconnect_device',
      '3': 5,
      '4': 1,
      '5': 9,
      '9': 4,
      '10': 'disconnectDevice',
      '17': true
    },
    {'1': 'new_passcode', '3': 6, '4': 1, '5': 8, '10': 'newPasscode'},
  ],
  '8': [
    {'1': '_enabled'},
    {'1': '_name'},
    {'1': '_passcode'},
    {'1': '_browser_control'},
    {'1': '_disconnect_device'},
  ],
};

/// Descriptor for `SetBoothAccess`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setBoothAccessDescriptor = $convert.base64Decode(
    'Cg5TZXRCb290aEFjY2VzcxIdCgdlbmFibGVkGAEgASgISABSB2VuYWJsZWSIAQESFwoEbmFtZR'
    'gCIAEoCUgBUgRuYW1liAEBEh8KCHBhc3Njb2RlGAMgASgJSAJSCHBhc3Njb2RliAEBEiwKD2Jy'
    'b3dzZXJfY29udHJvbBgEIAEoCEgDUg5icm93c2VyQ29udHJvbIgBARIwChFkaXNjb25uZWN0X2'
    'RldmljZRgFIAEoCUgEUhBkaXNjb25uZWN0RGV2aWNliAEBEiEKDG5ld19wYXNzY29kZRgGIAEo'
    'CFILbmV3UGFzc2NvZGVCCgoIX2VuYWJsZWRCBwoFX25hbWVCCwoJX3Bhc3Njb2RlQhIKEF9icm'
    '93c2VyX2NvbnRyb2xCFAoSX2Rpc2Nvbm5lY3RfZGV2aWNl');

@$core.Deprecated('Use boothAccessDescriptor instead')
const BoothAccess$json = {
  '1': 'BoothAccess',
  '2': [
    {'1': 'enabled', '3': 1, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'access_id', '3': 2, '4': 1, '5': 9, '10': 'accessId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'passcode', '3': 4, '4': 1, '5': 9, '10': 'passcode'},
    {'1': 'connected', '3': 5, '4': 1, '5': 8, '10': 'connected'},
    {
      '1': 'entries',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BoothAccessEntry',
      '10': 'entries'
    },
    {'1': 'browser_control', '3': 7, '4': 1, '5': 8, '10': 'browserControl'},
    {
      '1': 'browser_operating',
      '3': 8,
      '4': 1,
      '5': 8,
      '10': 'browserOperating'
    },
    {
      '1': 'devices',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BoothDevice',
      '10': 'devices'
    },
    {'1': 'plan_link', '3': 10, '4': 1, '5': 9, '10': 'planLink'},
  ],
};

/// Descriptor for `BoothAccess`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List boothAccessDescriptor = $convert.base64Decode(
    'CgtCb290aEFjY2VzcxIYCgdlbmFibGVkGAEgASgIUgdlbmFibGVkEhsKCWFjY2Vzc19pZBgCIA'
    'EoCVIIYWNjZXNzSWQSEgoEbmFtZRgDIAEoCVIEbmFtZRIaCghwYXNzY29kZRgEIAEoCVIIcGFz'
    'c2NvZGUSHAoJY29ubmVjdGVkGAUgASgIUgljb25uZWN0ZWQSPgoHZW50cmllcxgGIAMoCzIkLm'
    '15cHJlc2VudGVyLmFwaS52MS5Cb290aEFjY2Vzc0VudHJ5UgdlbnRyaWVzEicKD2Jyb3dzZXJf'
    'Y29udHJvbBgHIAEoCFIOYnJvd3NlckNvbnRyb2wSKwoRYnJvd3Nlcl9vcGVyYXRpbmcYCCABKA'
    'hSEGJyb3dzZXJPcGVyYXRpbmcSOQoHZGV2aWNlcxgJIAMoCzIfLm15cHJlc2VudGVyLmFwaS52'
    'MS5Cb290aERldmljZVIHZGV2aWNlcxIbCglwbGFuX2xpbmsYCiABKAlSCHBsYW5MaW5r');

@$core.Deprecated('Use boothDeviceDescriptor instead')
const BoothDevice$json = {
  '1': 'BoothDevice',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'source', '3': 2, '4': 1, '5': 9, '10': 'source'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'device', '3': 4, '4': 1, '5': 9, '10': 'device'},
    {'1': 'time', '3': 5, '4': 1, '5': 4, '10': 'time'},
  ],
};

/// Descriptor for `BoothDevice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List boothDeviceDescriptor = $convert.base64Decode(
    'CgtCb290aERldmljZRIOCgJpZBgBIAEoCVICaWQSFgoGc291cmNlGAIgASgJUgZzb3VyY2USEg'
    'oEbmFtZRgDIAEoCVIEbmFtZRIWCgZkZXZpY2UYBCABKAlSBmRldmljZRISCgR0aW1lGAUgASgE'
    'UgR0aW1l');

@$core.Deprecated('Use boothAccessEntryDescriptor instead')
const BoothAccessEntry$json = {
  '1': 'BoothAccessEntry',
  '2': [
    {'1': 'time', '3': 1, '4': 1, '5': 4, '10': 'time'},
    {'1': 'source', '3': 2, '4': 1, '5': 9, '10': 'source'},
    {'1': 'device', '3': 3, '4': 1, '5': 9, '10': 'device'},
    {'1': 'ip', '3': 4, '4': 1, '5': 9, '10': 'ip'},
    {'1': 'location', '3': 5, '4': 1, '5': 9, '10': 'location'},
  ],
};

/// Descriptor for `BoothAccessEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List boothAccessEntryDescriptor = $convert.base64Decode(
    'ChBCb290aEFjY2Vzc0VudHJ5EhIKBHRpbWUYASABKARSBHRpbWUSFgoGc291cmNlGAIgASgJUg'
    'Zzb3VyY2USFgoGZGV2aWNlGAMgASgJUgZkZXZpY2USDgoCaXAYBCABKAlSAmlwEhoKCGxvY2F0'
    'aW9uGAUgASgJUghsb2NhdGlvbg==');

@$core.Deprecated('Use listMediaDescriptor instead')
const ListMedia$json = {
  '1': 'ListMedia',
};

/// Descriptor for `ListMedia`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMediaDescriptor =
    $convert.base64Decode('CglMaXN0TWVkaWE=');

@$core.Deprecated('Use mediaPosterRequestDescriptor instead')
const MediaPosterRequest$json = {
  '1': 'MediaPosterRequest',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'motion', '3': 2, '4': 1, '5': 8, '10': 'motion'},
    {'1': 'start_ms', '3': 3, '4': 1, '5': 13, '10': 'startMs'},
    {'1': 'end_ms', '3': 4, '4': 1, '5': 13, '9': 0, '10': 'endMs', '17': true},
    {'1': 'preserve_alpha', '3': 5, '4': 1, '5': 8, '10': 'preserveAlpha'},
  ],
  '8': [
    {'1': '_end_ms'},
  ],
};

/// Descriptor for `MediaPosterRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaPosterRequestDescriptor = $convert.base64Decode(
    'ChJNZWRpYVBvc3RlclJlcXVlc3QSEgoEcGF0aBgBIAEoCVIEcGF0aBIWCgZtb3Rpb24YAiABKA'
    'hSBm1vdGlvbhIZCghzdGFydF9tcxgDIAEoDVIHc3RhcnRNcxIaCgZlbmRfbXMYBCABKA1IAFIF'
    'ZW5kTXOIAQESJQoOcHJlc2VydmVfYWxwaGEYBSABKAhSDXByZXNlcnZlQWxwaGFCCQoHX2VuZF'
    '9tcw==');

@$core.Deprecated('Use mediaPosterDescriptor instead')
const MediaPoster$json = {
  '1': 'MediaPoster',
  '2': [
    {'1': 'jpeg', '3': 1, '4': 1, '5': 12, '10': 'jpeg'},
    {
      '1': 'duration',
      '3': 2,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'duration',
      '17': true
    },
    {'1': 'motion_frames', '3': 3, '4': 3, '5': 12, '10': 'motionFrames'},
    {'1': 'width', '3': 4, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 5, '4': 1, '5': 13, '10': 'height'},
    {'1': 'codec', '3': 6, '4': 1, '5': 9, '10': 'codec'},
    {'1': 'has_audio_track', '3': 7, '4': 1, '5': 8, '10': 'hasAudioTrack'},
    {'1': 'file_bytes', '3': 8, '4': 1, '5': 4, '10': 'fileBytes'},
    {'1': 'png', '3': 9, '4': 1, '5': 12, '10': 'png'},
  ],
  '8': [
    {'1': '_duration'},
  ],
};

/// Descriptor for `MediaPoster`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaPosterDescriptor = $convert.base64Decode(
    'CgtNZWRpYVBvc3RlchISCgRqcGVnGAEgASgMUgRqcGVnEh8KCGR1cmF0aW9uGAIgASgBSABSCG'
    'R1cmF0aW9uiAEBEiMKDW1vdGlvbl9mcmFtZXMYAyADKAxSDG1vdGlvbkZyYW1lcxIUCgV3aWR0'
    'aBgEIAEoDVIFd2lkdGgSFgoGaGVpZ2h0GAUgASgNUgZoZWlnaHQSFAoFY29kZWMYBiABKAlSBW'
    'NvZGVjEiYKD2hhc19hdWRpb190cmFjaxgHIAEoCFINaGFzQXVkaW9UcmFjaxIdCgpmaWxlX2J5'
    'dGVzGAggASgEUglmaWxlQnl0ZXMSEAoDcG5nGAkgASgMUgNwbmdCCwoJX2R1cmF0aW9u');

@$core.Deprecated('Use mediaShelfDescriptor instead')
const MediaShelf$json = {
  '1': 'MediaShelf',
  '2': [
    {
      '1': 'assets',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaAsset',
      '10': 'assets'
    },
    {
      '1': 'music',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaAsset',
      '10': 'music'
    },
  ],
};

/// Descriptor for `MediaShelf`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaShelfDescriptor = $convert.base64Decode(
    'CgpNZWRpYVNoZWxmEjYKBmFzc2V0cxgBIAMoCzIeLm15cHJlc2VudGVyLmFwaS52MS5NZWRpYU'
    'Fzc2V0UgZhc3NldHMSNAoFbXVzaWMYAiADKAsyHi5teXByZXNlbnRlci5hcGkudjEuTWVkaWFB'
    'c3NldFIFbXVzaWM=');

@$core.Deprecated('Use setMediaCollectionDescriptor instead')
const SetMediaCollection$json = {
  '1': 'SetMediaCollection',
  '2': [
    {'1': 'paths', '3': 1, '4': 3, '5': 9, '10': 'paths'},
    {'1': 'collection', '3': 2, '4': 1, '5': 9, '10': 'collection'},
  ],
};

/// Descriptor for `SetMediaCollection`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMediaCollectionDescriptor = $convert.base64Decode(
    'ChJTZXRNZWRpYUNvbGxlY3Rpb24SFAoFcGF0aHMYASADKAlSBXBhdGhzEh4KCmNvbGxlY3Rpb2'
    '4YAiABKAlSCmNvbGxlY3Rpb24=');

@$core.Deprecated('Use mediaAssetDescriptor instead')
const MediaAsset$json = {
  '1': 'MediaAsset',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'video', '3': 3, '4': 1, '5': 8, '10': 'video'},
    {'1': 'missing', '3': 4, '4': 1, '5': 8, '10': 'missing'},
    {'1': 'background', '3': 5, '4': 1, '5': 8, '10': 'background'},
    {'1': 'collection', '3': 6, '4': 1, '5': 9, '10': 'collection'},
    {'1': 'foreground', '3': 7, '4': 1, '5': 8, '10': 'foreground'},
  ],
};

/// Descriptor for `MediaAsset`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaAssetDescriptor = $convert.base64Decode(
    'CgpNZWRpYUFzc2V0EhIKBHBhdGgYASABKAlSBHBhdGgSEgoEbmFtZRgCIAEoCVIEbmFtZRIUCg'
    'V2aWRlbxgDIAEoCFIFdmlkZW8SGAoHbWlzc2luZxgEIAEoCFIHbWlzc2luZxIeCgpiYWNrZ3Jv'
    'dW5kGAUgASgIUgpiYWNrZ3JvdW5kEh4KCmNvbGxlY3Rpb24YBiABKAlSCmNvbGxlY3Rpb24SHg'
    'oKZm9yZWdyb3VuZBgHIAEoCFIKZm9yZWdyb3VuZA==');

@$core.Deprecated('Use planSyncDescriptor instead')
const PlanSync$json = {
  '1': 'PlanSync',
  '2': [
    {
      '1': 'files',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanTransfer',
      '10': 'files'
    },
    {'1': 'connected', '3': 2, '4': 1, '5': 8, '10': 'connected'},
    {'1': 'paused', '3': 3, '4': 1, '5': 8, '10': 'paused'},
  ],
};

/// Descriptor for `PlanSync`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planSyncDescriptor = $convert.base64Decode(
    'CghQbGFuU3luYxI2CgVmaWxlcxgBIAMoCzIgLm15cHJlc2VudGVyLmFwaS52MS5QbGFuVHJhbn'
    'NmZXJSBWZpbGVzEhwKCWNvbm5lY3RlZBgCIAEoCFIJY29ubmVjdGVkEhYKBnBhdXNlZBgDIAEo'
    'CFIGcGF1c2Vk');

@$core.Deprecated('Use planTransferDescriptor instead')
const PlanTransfer$json = {
  '1': 'PlanTransfer',
  '2': [
    {'1': 'document_id', '3': 1, '4': 1, '5': 9, '10': 'documentId'},
    {'1': 'item_id', '3': 2, '4': 1, '5': 9, '10': 'itemId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'id', '3': 4, '4': 1, '5': 9, '10': 'id'},
    {'1': 'version', '3': 5, '4': 1, '5': 9, '10': 'version'},
    {'1': 'bytes', '3': 6, '4': 1, '5': 13, '10': 'bytes'},
    {'1': 'transferred', '3': 7, '4': 1, '5': 13, '10': 'transferred'},
    {'1': 'outgoing', '3': 8, '4': 1, '5': 8, '10': 'outgoing'},
    {'1': 'selected', '3': 9, '4': 1, '5': 8, '10': 'selected'},
    {'1': 'received', '3': 10, '4': 1, '5': 8, '10': 'received'},
    {'1': 'retrying', '3': 11, '4': 1, '5': 8, '10': 'retrying'},
    {'1': 'active', '3': 12, '4': 1, '5': 8, '10': 'active'},
    {'1': 'count', '3': 13, '4': 1, '5': 13, '10': 'count'},
  ],
};

/// Descriptor for `PlanTransfer`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planTransferDescriptor = $convert.base64Decode(
    'CgxQbGFuVHJhbnNmZXISHwoLZG9jdW1lbnRfaWQYASABKAlSCmRvY3VtZW50SWQSFwoHaXRlbV'
    '9pZBgCIAEoCVIGaXRlbUlkEhIKBG5hbWUYAyABKAlSBG5hbWUSDgoCaWQYBCABKAlSAmlkEhgK'
    'B3ZlcnNpb24YBSABKAlSB3ZlcnNpb24SFAoFYnl0ZXMYBiABKA1SBWJ5dGVzEiAKC3RyYW5zZm'
    'VycmVkGAcgASgNUgt0cmFuc2ZlcnJlZBIaCghvdXRnb2luZxgIIAEoCFIIb3V0Z29pbmcSGgoI'
    'c2VsZWN0ZWQYCSABKAhSCHNlbGVjdGVkEhoKCHJlY2VpdmVkGAogASgIUghyZWNlaXZlZBIaCg'
    'hyZXRyeWluZxgLIAEoCFIIcmV0cnlpbmcSFgoGYWN0aXZlGAwgASgIUgZhY3RpdmUSFAoFY291'
    'bnQYDSABKA1SBWNvdW50');

@$core.Deprecated('Use planAttachmentCardDescriptor instead')
const PlanAttachmentCard$json = {
  '1': 'PlanAttachmentCard',
  '2': [
    {'1': 'document_id', '3': 1, '4': 1, '5': 9, '10': 'documentId'},
    {'1': 'item_id', '3': 2, '4': 1, '5': 9, '10': 'itemId'},
  ],
};

/// Descriptor for `PlanAttachmentCard`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planAttachmentCardDescriptor = $convert.base64Decode(
    'ChJQbGFuQXR0YWNobWVudENhcmQSHwoLZG9jdW1lbnRfaWQYASABKAlSCmRvY3VtZW50SWQSFw'
    'oHaXRlbV9pZBgCIAEoCVIGaXRlbUlk');

@$core.Deprecated('Use planAttachmentDescriptor instead')
const PlanAttachment$json = {
  '1': 'PlanAttachment',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'version', '3': 2, '4': 1, '5': 9, '10': 'version'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {'1': 'mime', '3': 4, '4': 1, '5': 9, '10': 'mime'},
    {'1': 'bytes', '3': 5, '4': 1, '5': 4, '10': 'bytes'},
    {'1': 'item_id', '3': 6, '4': 1, '5': 9, '10': 'itemId'},
    {'1': 'presentation_id', '3': 7, '4': 1, '5': 9, '10': 'presentationId'},
  ],
};

/// Descriptor for `PlanAttachment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planAttachmentDescriptor = $convert.base64Decode(
    'Cg5QbGFuQXR0YWNobWVudBIOCgJpZBgBIAEoCVICaWQSGAoHdmVyc2lvbhgCIAEoCVIHdmVyc2'
    'lvbhISCgRuYW1lGAMgASgJUgRuYW1lEhIKBG1pbWUYBCABKAlSBG1pbWUSFAoFYnl0ZXMYBSAB'
    'KARSBWJ5dGVzEhcKB2l0ZW1faWQYBiABKAlSBml0ZW1JZBInCg9wcmVzZW50YXRpb25faWQYBy'
    'ABKAlSDnByZXNlbnRhdGlvbklk');

@$core.Deprecated('Use planAttachmentListDescriptor instead')
const PlanAttachmentList$json = {
  '1': 'PlanAttachmentList',
  '2': [
    {
      '1': 'files',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachment',
      '10': 'files'
    },
  ],
};

/// Descriptor for `PlanAttachmentList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planAttachmentListDescriptor = $convert.base64Decode(
    'ChJQbGFuQXR0YWNobWVudExpc3QSOAoFZmlsZXMYASADKAsyIi5teXByZXNlbnRlci5hcGkudj'
    'EuUGxhbkF0dGFjaG1lbnRSBWZpbGVz');

@$core.Deprecated('Use importPlanAttachmentDescriptor instead')
const ImportPlanAttachment$json = {
  '1': 'ImportPlanAttachment',
  '2': [
    {
      '1': 'card',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachmentCard',
      '10': 'card'
    },
    {'1': 'attachment_id', '3': 2, '4': 1, '5': 9, '10': 'attachmentId'},
    {'1': 'version', '3': 3, '4': 1, '5': 9, '10': 'version'},
    {
      '1': 'image_slides',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachment',
      '10': 'imageSlides'
    },
    {'1': 'image_title', '3': 5, '4': 1, '5': 9, '10': 'imageTitle'},
  ],
};

/// Descriptor for `ImportPlanAttachment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importPlanAttachmentDescriptor = $convert.base64Decode(
    'ChRJbXBvcnRQbGFuQXR0YWNobWVudBI6CgRjYXJkGAEgASgLMiYubXlwcmVzZW50ZXIuYXBpLn'
    'YxLlBsYW5BdHRhY2htZW50Q2FyZFIEY2FyZBIjCg1hdHRhY2htZW50X2lkGAIgASgJUgxhdHRh'
    'Y2htZW50SWQSGAoHdmVyc2lvbhgDIAEoCVIHdmVyc2lvbhJFCgxpbWFnZV9zbGlkZXMYBCADKA'
    'syIi5teXByZXNlbnRlci5hcGkudjEuUGxhbkF0dGFjaG1lbnRSC2ltYWdlU2xpZGVzEh8KC2lt'
    'YWdlX3RpdGxlGAUgASgJUgppbWFnZVRpdGxl');

@$core.Deprecated('Use publishPlanAttachmentDescriptor instead')
const PublishPlanAttachment$json = {
  '1': 'PublishPlanAttachment',
  '2': [
    {
      '1': 'card',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachmentCard',
      '10': 'card'
    },
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `PublishPlanAttachment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List publishPlanAttachmentDescriptor = $convert.base64Decode(
    'ChVQdWJsaXNoUGxhbkF0dGFjaG1lbnQSOgoEY2FyZBgBIAEoCzImLm15cHJlc2VudGVyLmFwaS'
    '52MS5QbGFuQXR0YWNobWVudENhcmRSBGNhcmQSEgoEcGF0aBgCIAEoCVIEcGF0aA==');

@$core.Deprecated('Use setPreviewsDescriptor instead')
const SetPreviews$json = {
  '1': 'SetPreviews',
  '2': [
    {
      '1': 'previews',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PreviewRequest',
      '10': 'previews'
    },
  ],
};

/// Descriptor for `SetPreviews`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPreviewsDescriptor = $convert.base64Decode(
    'CgtTZXRQcmV2aWV3cxI+CghwcmV2aWV3cxgBIAMoCzIiLm15cHJlc2VudGVyLmFwaS52MS5Qcm'
    'V2aWV3UmVxdWVzdFIIcHJldmlld3M=');

@$core.Deprecated('Use previewRequestDescriptor instead')
const PreviewRequest$json = {
  '1': 'PreviewRequest',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {
      '1': 'next',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveCommand',
      '10': 'next'
    },
    {'1': 'width', '3': 3, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 4, '4': 1, '5': 13, '10': 'height'},
    {'1': 'max_fps', '3': 5, '4': 1, '5': 2, '10': 'maxFps'},
    {'1': 'scene', '3': 6, '4': 1, '5': 13, '10': 'scene'},
  ],
};

/// Descriptor for `PreviewRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewRequestDescriptor = $convert.base64Decode(
    'Cg5QcmV2aWV3UmVxdWVzdBIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEjMKBG5leHQYAi'
    'ADKAsyHy5teXByZXNlbnRlci5hcGkudjEuTGl2ZUNvbW1hbmRSBG5leHQSFAoFd2lkdGgYAyAB'
    'KA1SBXdpZHRoEhYKBmhlaWdodBgEIAEoDVIGaGVpZ2h0EhcKB21heF9mcHMYBSABKAJSBm1heE'
    'ZwcxIUCgVzY2VuZRgGIAEoDVIFc2NlbmU=');

@$core.Deprecated('Use previewsInfoDescriptor instead')
const PreviewsInfo$json = {
  '1': 'PreviewsInfo',
  '2': [
    {
      '1': 'previews',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PreviewInfo',
      '10': 'previews'
    },
  ],
};

/// Descriptor for `PreviewsInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewsInfoDescriptor = $convert.base64Decode(
    'CgxQcmV2aWV3c0luZm8SOwoIcHJldmlld3MYASADKAsyHy5teXByZXNlbnRlci5hcGkudjEuUH'
    'Jldmlld0luZm9SCHByZXZpZXdz');

@$core.Deprecated('Use previewInfoDescriptor instead')
const PreviewInfo$json = {
  '1': 'PreviewInfo',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'width', '3': 2, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 3, '4': 1, '5': 13, '10': 'height'},
    {'1': 'stride', '3': 4, '4': 1, '5': 13, '10': 'stride'},
    {'1': 'format', '3': 5, '4': 1, '5': 13, '10': 'format'},
    {'1': 'slots', '3': 6, '4': 1, '5': 13, '10': 'slots'},
    {'1': 'header_bytes', '3': 7, '4': 1, '5': 13, '10': 'headerBytes'},
    {'1': 'scene', '3': 8, '4': 1, '5': 13, '10': 'scene'},
  ],
};

/// Descriptor for `PreviewInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewInfoDescriptor = $convert.base64Decode(
    'CgtQcmV2aWV3SW5mbxISCgRuYW1lGAEgASgJUgRuYW1lEhQKBXdpZHRoGAIgASgNUgV3aWR0aB'
    'IWCgZoZWlnaHQYAyABKA1SBmhlaWdodBIWCgZzdHJpZGUYBCABKA1SBnN0cmlkZRIWCgZmb3Jt'
    'YXQYBSABKA1SBmZvcm1hdBIUCgVzbG90cxgGIAEoDVIFc2xvdHMSIQoMaGVhZGVyX2J5dGVzGA'
    'cgASgNUgtoZWFkZXJCeXRlcxIUCgVzY2VuZRgIIAEoDVIFc2NlbmU=');

@$core.Deprecated('Use webPreviewFrameDescriptor instead')
const WebPreviewFrame$json = {
  '1': 'WebPreviewFrame',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'jpeg', '3': 2, '4': 1, '5': 12, '10': 'jpeg'},
  ],
};

/// Descriptor for `WebPreviewFrame`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List webPreviewFrameDescriptor = $convert.base64Decode(
    'Cg9XZWJQcmV2aWV3RnJhbWUSEgoEbmFtZRgBIAEoCVIEbmFtZRISCgRqcGVnGAIgASgMUgRqcG'
    'Vn');

@$core.Deprecated('Use webSceneDescriptor instead')
const WebScene$json = {
  '1': 'WebScene',
  '2': [
    {'1': 'data', '3': 1, '4': 1, '5': 12, '10': 'data'},
    {'1': 'stream', '3': 2, '4': 1, '5': 13, '10': 'stream'},
    {'1': 'more', '3': 3, '4': 1, '5': 8, '10': 'more'},
  ],
};

/// Descriptor for `WebScene`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List webSceneDescriptor = $convert.base64Decode(
    'CghXZWJTY2VuZRISCgRkYXRhGAEgASgMUgRkYXRhEhYKBnN0cmVhbRgCIAEoDVIGc3RyZWFtEh'
    'IKBG1vcmUYAyABKAhSBG1vcmU=');

@$core.Deprecated('Use listBiblesDescriptor instead')
const ListBibles$json = {
  '1': 'ListBibles',
};

/// Descriptor for `ListBibles`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listBiblesDescriptor =
    $convert.base64Decode('CgpMaXN0QmlibGVz');

@$core.Deprecated('Use bibleInfoDescriptor instead')
const BibleInfo$json = {
  '1': 'BibleInfo',
  '2': [
    {'1': 'abbreviation', '3': 1, '4': 1, '5': 9, '10': 'abbreviation'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'language', '3': 3, '4': 1, '5': 9, '10': 'language'},
    {'1': 'copyright', '3': 4, '4': 1, '5': 9, '10': 'copyright'},
    {'1': 'books', '3': 5, '4': 1, '5': 13, '10': 'books'},
    {'1': 'added', '3': 6, '4': 1, '5': 8, '10': 'added'},
  ],
};

/// Descriptor for `BibleInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List bibleInfoDescriptor = $convert.base64Decode(
    'CglCaWJsZUluZm8SIgoMYWJicmV2aWF0aW9uGAEgASgJUgxhYmJyZXZpYXRpb24SEgoEbmFtZR'
    'gCIAEoCVIEbmFtZRIaCghsYW5ndWFnZRgDIAEoCVIIbGFuZ3VhZ2USHAoJY29weXJpZ2h0GAQg'
    'ASgJUgljb3B5cmlnaHQSFAoFYm9va3MYBSABKA1SBWJvb2tzEhQKBWFkZGVkGAYgASgIUgVhZG'
    'RlZA==');

@$core.Deprecated('Use bibleListDescriptor instead')
const BibleList$json = {
  '1': 'BibleList',
  '2': [
    {
      '1': 'bibles',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BibleInfo',
      '10': 'bibles'
    },
  ],
};

/// Descriptor for `BibleList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List bibleListDescriptor = $convert.base64Decode(
    'CglCaWJsZUxpc3QSNQoGYmlibGVzGAEgAygLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkJpYmxlSW'
    '5mb1IGYmlibGVz');

@$core.Deprecated('Use lookupScriptureDescriptor instead')
const LookupScripture$json = {
  '1': 'LookupScripture',
  '2': [
    {'1': 'bible', '3': 1, '4': 1, '5': 9, '10': 'bible'},
    {'1': 'reference', '3': 2, '4': 1, '5': 9, '10': 'reference'},
  ],
};

/// Descriptor for `LookupScripture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lookupScriptureDescriptor = $convert.base64Decode(
    'Cg9Mb29rdXBTY3JpcHR1cmUSFAoFYmlibGUYASABKAlSBWJpYmxlEhwKCXJlZmVyZW5jZRgCIA'
    'EoCVIJcmVmZXJlbmNl');

@$core.Deprecated('Use verseDescriptor instead')
const Verse$json = {
  '1': 'Verse',
  '2': [
    {'1': 'book', '3': 1, '4': 1, '5': 9, '10': 'book'},
    {'1': 'chapter', '3': 2, '4': 1, '5': 13, '10': 'chapter'},
    {'1': 'verse', '3': 3, '4': 1, '5': 13, '10': 'verse'},
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `Verse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List verseDescriptor = $convert.base64Decode(
    'CgVWZXJzZRISCgRib29rGAEgASgJUgRib29rEhgKB2NoYXB0ZXIYAiABKA1SB2NoYXB0ZXISFA'
    'oFdmVyc2UYAyABKA1SBXZlcnNlEhIKBHRleHQYBCABKAlSBHRleHQ=');

@$core.Deprecated('Use scriptureDescriptor instead')
const Scripture$json = {
  '1': 'Scripture',
  '2': [
    {'1': 'label', '3': 1, '4': 1, '5': 9, '10': 'label'},
    {'1': 'bible', '3': 2, '4': 1, '5': 9, '10': 'bible'},
    {
      '1': 'verses',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Verse',
      '10': 'verses'
    },
  ],
};

/// Descriptor for `Scripture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scriptureDescriptor = $convert.base64Decode(
    'CglTY3JpcHR1cmUSFAoFbGFiZWwYASABKAlSBWxhYmVsEhQKBWJpYmxlGAIgASgJUgViaWJsZR'
    'IxCgZ2ZXJzZXMYAyADKAsyGS5teXByZXNlbnRlci5hcGkudjEuVmVyc2VSBnZlcnNlcw==');

@$core.Deprecated('Use searchScriptureDescriptor instead')
const SearchScripture$json = {
  '1': 'SearchScripture',
  '2': [
    {'1': 'bible', '3': 1, '4': 1, '5': 9, '10': 'bible'},
    {'1': 'query', '3': 2, '4': 1, '5': 9, '10': 'query'},
    {'1': 'limit', '3': 3, '4': 1, '5': 13, '10': 'limit'},
  ],
};

/// Descriptor for `SearchScripture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchScriptureDescriptor = $convert.base64Decode(
    'Cg9TZWFyY2hTY3JpcHR1cmUSFAoFYmlibGUYASABKAlSBWJpYmxlEhQKBXF1ZXJ5GAIgASgJUg'
    'VxdWVyeRIUCgVsaW1pdBgDIAEoDVIFbGltaXQ=');

@$core.Deprecated('Use scriptureHitDescriptor instead')
const ScriptureHit$json = {
  '1': 'ScriptureHit',
  '2': [
    {'1': 'label', '3': 1, '4': 1, '5': 9, '10': 'label'},
    {'1': 'reference', '3': 2, '4': 1, '5': 9, '10': 'reference'},
    {'1': 'text', '3': 3, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `ScriptureHit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scriptureHitDescriptor = $convert.base64Decode(
    'CgxTY3JpcHR1cmVIaXQSFAoFbGFiZWwYASABKAlSBWxhYmVsEhwKCXJlZmVyZW5jZRgCIAEoCV'
    'IJcmVmZXJlbmNlEhIKBHRleHQYAyABKAlSBHRleHQ=');

@$core.Deprecated('Use scriptureHitsDescriptor instead')
const ScriptureHits$json = {
  '1': 'ScriptureHits',
  '2': [
    {
      '1': 'hits',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.ScriptureHit',
      '10': 'hits'
    },
  ],
};

/// Descriptor for `ScriptureHits`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scriptureHitsDescriptor = $convert.base64Decode(
    'Cg1TY3JpcHR1cmVIaXRzEjQKBGhpdHMYASADKAsyIC5teXByZXNlbnRlci5hcGkudjEuU2NyaX'
    'B0dXJlSGl0UgRoaXRz');

@$core.Deprecated('Use makeScriptureDescriptor instead')
const MakeScripture$json = {
  '1': 'MakeScripture',
  '2': [
    {'1': 'bible', '3': 1, '4': 1, '5': 9, '10': 'bible'},
    {'1': 'reference', '3': 2, '4': 1, '5': 9, '10': 'reference'},
    {'1': 'library', '3': 3, '4': 1, '5': 9, '10': 'library'},
    {'1': 'verse_numbers', '3': 4, '4': 1, '5': 8, '10': 'verseNumbers'},
    {'1': 'max_chars', '3': 5, '4': 1, '5': 13, '10': 'maxChars'},
    {
      '1': 'translation_in_reference',
      '3': 6,
      '4': 1,
      '5': 8,
      '10': 'translationInReference'
    },
    {'1': 'fit_outputs', '3': 7, '4': 1, '5': 8, '10': 'fitOutputs'},
    {'1': 'preview', '3': 8, '4': 1, '5': 8, '10': 'preview'},
    {'1': 'slide_parts', '3': 9, '4': 1, '5': 13, '10': 'slideParts'},
  ],
};

/// Descriptor for `MakeScripture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List makeScriptureDescriptor = $convert.base64Decode(
    'Cg1NYWtlU2NyaXB0dXJlEhQKBWJpYmxlGAEgASgJUgViaWJsZRIcCglyZWZlcmVuY2UYAiABKA'
    'lSCXJlZmVyZW5jZRIYCgdsaWJyYXJ5GAMgASgJUgdsaWJyYXJ5EiMKDXZlcnNlX251bWJlcnMY'
    'BCABKAhSDHZlcnNlTnVtYmVycxIbCgltYXhfY2hhcnMYBSABKA1SCG1heENoYXJzEjgKGHRyYW'
    '5zbGF0aW9uX2luX3JlZmVyZW5jZRgGIAEoCFIWdHJhbnNsYXRpb25JblJlZmVyZW5jZRIfCgtm'
    'aXRfb3V0cHV0cxgHIAEoCFIKZml0T3V0cHV0cxIYCgdwcmV2aWV3GAggASgIUgdwcmV2aWV3Eh'
    '8KC3NsaWRlX3BhcnRzGAkgASgNUgpzbGlkZVBhcnRz');

@$core.Deprecated('Use proposeSongDescriptor instead')
const ProposeSong$json = {
  '1': 'ProposeSong',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '10': 'text'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'library', '3': 3, '4': 1, '5': 9, '10': 'library'},
    {'1': 'lines_per_slide', '3': 4, '4': 1, '5': 13, '10': 'linesPerSlide'},
    {'1': 'auto_reflow', '3': 5, '4': 1, '5': 8, '10': 'autoReflow'},
    {
      '1': 'report_section_issues',
      '3': 6,
      '4': 1,
      '5': 8,
      '10': 'reportSectionIssues'
    },
    {
      '1': 'reuse_with_item_order',
      '3': 7,
      '4': 1,
      '5': 8,
      '10': 'reuseWithItemOrder'
    },
    {'1': 'check_references', '3': 8, '4': 1, '5': 8, '10': 'checkReferences'},
    {'1': 'review_only', '3': 9, '4': 1, '5': 8, '10': 'reviewOnly'},
  ],
};

/// Descriptor for `ProposeSong`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List proposeSongDescriptor = $convert.base64Decode(
    'CgtQcm9wb3NlU29uZxISCgR0ZXh0GAEgASgJUgR0ZXh0EhIKBG5hbWUYAiABKAlSBG5hbWUSGA'
    'oHbGlicmFyeRgDIAEoCVIHbGlicmFyeRImCg9saW5lc19wZXJfc2xpZGUYBCABKA1SDWxpbmVz'
    'UGVyU2xpZGUSHwoLYXV0b19yZWZsb3cYBSABKAhSCmF1dG9SZWZsb3cSMgoVcmVwb3J0X3NlY3'
    'Rpb25faXNzdWVzGAYgASgIUhNyZXBvcnRTZWN0aW9uSXNzdWVzEjEKFXJldXNlX3dpdGhfaXRl'
    'bV9vcmRlchgHIAEoCFIScmV1c2VXaXRoSXRlbU9yZGVyEikKEGNoZWNrX3JlZmVyZW5jZXMYCC'
    'ABKAhSD2NoZWNrUmVmZXJlbmNlcxIfCgtyZXZpZXdfb25seRgJIAEoCFIKcmV2aWV3T25seQ==');

@$core.Deprecated('Use songProposalDescriptor instead')
const SongProposal$json = {
  '1': 'SongProposal',
  '2': [
    {
      '1': 'presentation',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Presentation',
      '10': 'presentation'
    },
    {
      '1': 'corrections',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '10': 'corrections'
    },
    {
      '1': 'fit_issues',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricFitIssue',
      '10': 'fitIssues'
    },
    {
      '1': 'section_issue',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SongSectionIssue',
      '10': 'sectionIssue'
    },
    {'1': 'base_revision', '3': 5, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'splits',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricSplit',
      '10': 'splits'
    },
    {'1': 'item_group_order', '3': 7, '4': 3, '5': 9, '10': 'itemGroupOrder'},
    {
      '1': 'review',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricReview',
      '10': 'review'
    },
    {'1': 'authored_breaks', '3': 9, '4': 1, '5': 8, '10': 'authoredBreaks'},
  ],
};

/// Descriptor for `SongProposal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songProposalDescriptor = $convert.base64Decode(
    'CgxTb25nUHJvcG9zYWwSRAoMcHJlc2VudGF0aW9uGAEgASgLMiAubXlwcmVzZW50ZXIuYXBpLn'
    'YxLlByZXNlbnRhdGlvblIMcHJlc2VudGF0aW9uEkAKC2NvcnJlY3Rpb25zGAIgAygLMh4ubXlw'
    'cmVzZW50ZXIuYXBpLnYxLkNvcnJlY3Rpb25SC2NvcnJlY3Rpb25zEkAKCmZpdF9pc3N1ZXMYAy'
    'ADKAsyIS5teXByZXNlbnRlci5hcGkudjEuTHlyaWNGaXRJc3N1ZVIJZml0SXNzdWVzEkkKDXNl'
    'Y3Rpb25faXNzdWUYBCABKAsyJC5teXByZXNlbnRlci5hcGkudjEuU29uZ1NlY3Rpb25Jc3N1ZV'
    'IMc2VjdGlvbklzc3VlEiMKDWJhc2VfcmV2aXNpb24YBSABKARSDGJhc2VSZXZpc2lvbhI2CgZz'
    'cGxpdHMYBiADKAsyHi5teXByZXNlbnRlci5hcGkudjEuTHlyaWNTcGxpdFIGc3BsaXRzEigKEG'
    'l0ZW1fZ3JvdXBfb3JkZXIYByADKAlSDml0ZW1Hcm91cE9yZGVyEjcKBnJldmlldxgIIAEoCzIf'
    'Lm15cHJlc2VudGVyLmFwaS52MS5MeXJpY1Jldmlld1IGcmV2aWV3EicKD2F1dGhvcmVkX2JyZW'
    'FrcxgJIAEoCFIOYXV0aG9yZWRCcmVha3M=');

@$core.Deprecated('Use checkLyricsDescriptor instead')
const CheckLyrics$json = {
  '1': 'CheckLyrics',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'skip_wording', '3': 2, '4': 1, '5': 8, '10': 'skipWording'},
    {'1': 'skip_sections', '3': 3, '4': 1, '5': 8, '10': 'skipSections'},
    {
      '1': 'draft',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Presentation',
      '10': 'draft'
    },
  ],
};

/// Descriptor for `CheckLyrics`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkLyricsDescriptor = $convert.base64Decode(
    'CgtDaGVja0x5cmljcxInCg9wcmVzZW50YXRpb25faWQYASABKAlSDnByZXNlbnRhdGlvbklkEi'
    'EKDHNraXBfd29yZGluZxgCIAEoCFILc2tpcFdvcmRpbmcSIwoNc2tpcF9zZWN0aW9ucxgDIAEo'
    'CFIMc2tpcFNlY3Rpb25zEjYKBWRyYWZ0GAQgASgLMiAubXlwcmVzZW50ZXIuYXBpLnYxLlByZX'
    'NlbnRhdGlvblIFZHJhZnQ=');

@$core.Deprecated('Use lyricReviewDescriptor instead')
const LyricReview$json = {
  '1': 'LyricReview',
  '2': [
    {
      '1': 'suggestions',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '10': 'suggestions'
    },
    {
      '1': 'status',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.LyricReferenceStatus',
      '10': 'status'
    },
    {'1': 'base_revision', '3': 3, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'section_renames',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricSectionRename',
      '10': 'sectionRenames'
    },
  ],
};

/// Descriptor for `LyricReview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricReviewDescriptor = $convert.base64Decode(
    'CgtMeXJpY1JldmlldxJACgtzdWdnZXN0aW9ucxgBIAMoCzIeLm15cHJlc2VudGVyLmFwaS52MS'
    '5Db3JyZWN0aW9uUgtzdWdnZXN0aW9ucxJACgZzdGF0dXMYAiABKA4yKC5teXByZXNlbnRlci5h'
    'cGkudjEuTHlyaWNSZWZlcmVuY2VTdGF0dXNSBnN0YXR1cxIjCg1iYXNlX3JldmlzaW9uGAMgAS'
    'gEUgxiYXNlUmV2aXNpb24STwoPc2VjdGlvbl9yZW5hbWVzGAQgAygLMiYubXlwcmVzZW50ZXIu'
    'YXBpLnYxLkx5cmljU2VjdGlvblJlbmFtZVIOc2VjdGlvblJlbmFtZXM=');

@$core.Deprecated('Use lyricSectionRenameDescriptor instead')
const LyricSectionRename$json = {
  '1': 'LyricSectionRename',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'before', '3': 2, '4': 1, '5': 9, '10': 'before'},
    {'1': 'after', '3': 3, '4': 1, '5': 9, '10': 'after'},
  ],
};

/// Descriptor for `LyricSectionRename`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricSectionRenameDescriptor = $convert.base64Decode(
    'ChJMeXJpY1NlY3Rpb25SZW5hbWUSGQoIZ3JvdXBfaWQYASABKAlSB2dyb3VwSWQSFgoGYmVmb3'
    'JlGAIgASgJUgZiZWZvcmUSFAoFYWZ0ZXIYAyABKAlSBWFmdGVy');

@$core.Deprecated('Use lyricFitIssueDescriptor instead')
const LyricFitIssue$json = {
  '1': 'LyricFitIssue',
  '2': [
    {'1': 'group_id', '3': 1, '4': 1, '5': 9, '10': 'groupId'},
    {'1': 'screen', '3': 2, '4': 1, '5': 9, '10': 'screen'},
  ],
};

/// Descriptor for `LyricFitIssue`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricFitIssueDescriptor = $convert.base64Decode(
    'Cg1MeXJpY0ZpdElzc3VlEhkKCGdyb3VwX2lkGAEgASgJUgdncm91cElkEhYKBnNjcmVlbhgCIA'
    'EoCVIGc2NyZWVu');

@$core.Deprecated('Use fitSavedLyricsDescriptor instead')
const FitSavedLyrics$json = {
  '1': 'FitSavedLyrics',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'base_revision', '3': 2, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'splits',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricSplit',
      '10': 'splits'
    },
    {
      '1': 'draft',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Presentation',
      '10': 'draft'
    },
  ],
};

/// Descriptor for `FitSavedLyrics`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fitSavedLyricsDescriptor = $convert.base64Decode(
    'Cg5GaXRTYXZlZEx5cmljcxInCg9wcmVzZW50YXRpb25faWQYASABKAlSDnByZXNlbnRhdGlvbk'
    'lkEiMKDWJhc2VfcmV2aXNpb24YAiABKARSDGJhc2VSZXZpc2lvbhI2CgZzcGxpdHMYAyADKAsy'
    'Hi5teXByZXNlbnRlci5hcGkudjEuTHlyaWNTcGxpdFIGc3BsaXRzEjYKBWRyYWZ0GAQgASgLMi'
    'AubXlwcmVzZW50ZXIuYXBpLnYxLlByZXNlbnRhdGlvblIFZHJhZnQ=');

@$core.Deprecated('Use lyricSplitDescriptor instead')
const LyricSplit$json = {
  '1': 'LyricSplit',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'offsets', '3': 2, '4': 3, '5': 13, '10': 'offsets'},
  ],
};

/// Descriptor for `LyricSplit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricSplitDescriptor = $convert.base64Decode(
    'CgpMeXJpY1NwbGl0EhkKCHNsaWRlX2lkGAEgASgJUgdzbGlkZUlkEhgKB29mZnNldHMYAiADKA'
    '1SB29mZnNldHM=');

@$core.Deprecated('Use songSectionIssueDescriptor instead')
const SongSectionIssue$json = {
  '1': 'SongSectionIssue',
  '2': [
    {'1': 'line', '3': 1, '4': 1, '5': 13, '10': 'line'},
    {'1': 'heading', '3': 2, '4': 1, '5': 9, '10': 'heading'},
    {'1': 'ambiguous', '3': 3, '4': 1, '5': 8, '10': 'ambiguous'},
    {'1': 'too_many_repeats', '3': 4, '4': 1, '5': 8, '10': 'tooManyRepeats'},
    {'1': 'times', '3': 5, '4': 1, '5': 13, '10': 'times'},
    {
      '1': 'choices',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongSectionChoice',
      '10': 'choices'
    },
  ],
};

/// Descriptor for `SongSectionIssue`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songSectionIssueDescriptor = $convert.base64Decode(
    'ChBTb25nU2VjdGlvbklzc3VlEhIKBGxpbmUYASABKA1SBGxpbmUSGAoHaGVhZGluZxgCIAEoCV'
    'IHaGVhZGluZxIcCglhbWJpZ3VvdXMYAyABKAhSCWFtYmlndW91cxIoChB0b29fbWFueV9yZXBl'
    'YXRzGAQgASgIUg50b29NYW55UmVwZWF0cxIUCgV0aW1lcxgFIAEoDVIFdGltZXMSPwoHY2hvaW'
    'NlcxgGIAMoCzIlLm15cHJlc2VudGVyLmFwaS52MS5Tb25nU2VjdGlvbkNob2ljZVIHY2hvaWNl'
    'cw==');

@$core.Deprecated('Use songSectionChoiceDescriptor instead')
const SongSectionChoice$json = {
  '1': 'SongSectionChoice',
  '2': [
    {'1': 'reference', '3': 1, '4': 1, '5': 9, '10': 'reference'},
    {'1': 'first_line', '3': 2, '4': 1, '5': 9, '10': 'firstLine'},
  ],
};

/// Descriptor for `SongSectionChoice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songSectionChoiceDescriptor = $convert.base64Decode(
    'ChFTb25nU2VjdGlvbkNob2ljZRIcCglyZWZlcmVuY2UYASABKAlSCXJlZmVyZW5jZRIdCgpmaX'
    'JzdF9saW5lGAIgASgJUglmaXJzdExpbmU=');

@$core.Deprecated('Use searchLibraryDescriptor instead')
const SearchLibrary$json = {
  '1': 'SearchLibrary',
  '2': [
    {'1': 'query', '3': 1, '4': 1, '5': 9, '10': 'query'},
    {'1': 'library', '3': 2, '4': 1, '5': 9, '10': 'library'},
    {'1': 'limit', '3': 3, '4': 1, '5': 13, '10': 'limit'},
  ],
};

/// Descriptor for `SearchLibrary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List searchLibraryDescriptor = $convert.base64Decode(
    'Cg1TZWFyY2hMaWJyYXJ5EhQKBXF1ZXJ5GAEgASgJUgVxdWVyeRIYCgdsaWJyYXJ5GAIgASgJUg'
    'dsaWJyYXJ5EhQKBWxpbWl0GAMgASgNUgVsaW1pdA==');

@$core.Deprecated('Use libraryHitDescriptor instead')
const LibraryHit$json = {
  '1': 'LibraryHit',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'library', '3': 3, '4': 1, '5': 9, '10': 'library'},
    {'1': 'slides', '3': 4, '4': 1, '5': 13, '10': 'slides'},
    {'1': 'line', '3': 5, '4': 1, '5': 9, '10': 'line'},
    {'1': 'title', '3': 6, '4': 1, '5': 8, '10': 'title'},
    {'1': 'rank', '3': 7, '4': 1, '5': 13, '10': 'rank'},
  ],
};

/// Descriptor for `LibraryHit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List libraryHitDescriptor = $convert.base64Decode(
    'CgpMaWJyYXJ5SGl0Eg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEhgKB2xpYn'
    'JhcnkYAyABKAlSB2xpYnJhcnkSFgoGc2xpZGVzGAQgASgNUgZzbGlkZXMSEgoEbGluZRgFIAEo'
    'CVIEbGluZRIUCgV0aXRsZRgGIAEoCFIFdGl0bGUSEgoEcmFuaxgHIAEoDVIEcmFuaw==');

@$core.Deprecated('Use libraryHitsDescriptor instead')
const LibraryHits$json = {
  '1': 'LibraryHits',
  '2': [
    {
      '1': 'hits',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LibraryHit',
      '10': 'hits'
    },
    {'1': 'total', '3': 2, '4': 1, '5': 13, '10': 'total'},
  ],
};

/// Descriptor for `LibraryHits`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List libraryHitsDescriptor = $convert.base64Decode(
    'CgtMaWJyYXJ5SGl0cxIyCgRoaXRzGAEgAygLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLkxpYnJhcn'
    'lIaXRSBGhpdHMSFAoFdG90YWwYAiABKA1SBXRvdGFs');

@$core.Deprecated('Use askHelpDescriptor instead')
const AskHelp$json = {
  '1': 'AskHelp',
  '2': [
    {'1': 'ask_id', '3': 1, '4': 1, '5': 4, '10': 'askId'},
    {'1': 'question', '3': 2, '4': 1, '5': 9, '10': 'question'},
    {
      '1': 'history',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpTurn',
      '10': 'history'
    },
    {'1': 'language', '3': 4, '4': 1, '5': 9, '10': 'language'},
    {'1': 'workspace', '3': 5, '4': 1, '5': 9, '10': 'workspace'},
    {'1': 'status_line', '3': 6, '4': 1, '5': 9, '10': 'statusLine'},
    {'1': 'symptom', '3': 7, '4': 1, '5': 9, '10': 'symptom'},
  ],
};

/// Descriptor for `AskHelp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List askHelpDescriptor = $convert.base64Decode(
    'CgdBc2tIZWxwEhUKBmFza19pZBgBIAEoBFIFYXNrSWQSGgoIcXVlc3Rpb24YAiABKAlSCHF1ZX'
    'N0aW9uEjYKB2hpc3RvcnkYAyADKAsyHC5teXByZXNlbnRlci5hcGkudjEuSGVscFR1cm5SB2hp'
    'c3RvcnkSGgoIbGFuZ3VhZ2UYBCABKAlSCGxhbmd1YWdlEhwKCXdvcmtzcGFjZRgFIAEoCVIJd2'
    '9ya3NwYWNlEh8KC3N0YXR1c19saW5lGAYgASgJUgpzdGF0dXNMaW5lEhgKB3N5bXB0b20YByAB'
    'KAlSB3N5bXB0b20=');

@$core.Deprecated('Use helpTurnDescriptor instead')
const HelpTurn$json = {
  '1': 'HelpTurn',
  '2': [
    {'1': 'assistant', '3': 1, '4': 1, '5': 8, '10': 'assistant'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `HelpTurn`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpTurnDescriptor = $convert.base64Decode(
    'CghIZWxwVHVybhIcCglhc3Npc3RhbnQYASABKAhSCWFzc2lzdGFudBISCgR0ZXh0GAIgASgJUg'
    'R0ZXh0');

@$core.Deprecated('Use helpAnswerDescriptor instead')
const HelpAnswer$json = {
  '1': 'HelpAnswer',
  '2': [
    {'1': 'ask_id', '3': 1, '4': 1, '5': 4, '10': 'askId'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'restart', '3': 3, '4': 1, '5': 8, '10': 'restart'},
    {'1': 'done', '3': 4, '4': 1, '5': 8, '10': 'done'},
    {
      '1': 'proposal',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpProposal',
      '10': 'proposal'
    },
    {
      '1': 'problem',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HelpProblem',
      '10': 'problem'
    },
    {
      '1': 'usage',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpUsage',
      '10': 'usage'
    },
  ],
};

/// Descriptor for `HelpAnswer`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpAnswerDescriptor = $convert.base64Decode(
    'CgpIZWxwQW5zd2VyEhUKBmFza19pZBgBIAEoBFIFYXNrSWQSEgoEdGV4dBgCIAEoCVIEdGV4dB'
    'IYCgdyZXN0YXJ0GAMgASgIUgdyZXN0YXJ0EhIKBGRvbmUYBCABKAhSBGRvbmUSPAoIcHJvcG9z'
    'YWwYBSABKAsyIC5teXByZXNlbnRlci5hcGkudjEuSGVscFByb3Bvc2FsUghwcm9wb3NhbBI5Cg'
    'dwcm9ibGVtGAYgASgOMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkhlbHBQcm9ibGVtUgdwcm9ibGVt'
    'EjMKBXVzYWdlGAcgASgLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkhlbHBVc2FnZVIFdXNhZ2U=');

@$core.Deprecated('Use helpUsageDescriptor instead')
const HelpUsage$json = {
  '1': 'HelpUsage',
  '2': [
    {'1': 'first_text_ms', '3': 1, '4': 1, '5': 13, '10': 'firstTextMs'},
    {'1': 'total_ms', '3': 2, '4': 1, '5': 13, '10': 'totalMs'},
    {'1': 'input_tokens', '3': 3, '4': 1, '5': 13, '10': 'inputTokens'},
    {
      '1': 'cache_read_tokens',
      '3': 4,
      '4': 1,
      '5': 13,
      '10': 'cacheReadTokens'
    },
    {
      '1': 'cache_write_tokens',
      '3': 5,
      '4': 1,
      '5': 13,
      '10': 'cacheWriteTokens'
    },
    {'1': 'output_tokens', '3': 6, '4': 1, '5': 13, '10': 'outputTokens'},
    {'1': 'cost_usd', '3': 7, '4': 1, '5': 1, '10': 'costUsd'},
    {'1': 'rounds', '3': 8, '4': 1, '5': 13, '10': 'rounds'},
    {'1': 'rewritten', '3': 9, '4': 1, '5': 8, '10': 'rewritten'},
  ],
};

/// Descriptor for `HelpUsage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpUsageDescriptor = $convert.base64Decode(
    'CglIZWxwVXNhZ2USIgoNZmlyc3RfdGV4dF9tcxgBIAEoDVILZmlyc3RUZXh0TXMSGQoIdG90YW'
    'xfbXMYAiABKA1SB3RvdGFsTXMSIQoMaW5wdXRfdG9rZW5zGAMgASgNUgtpbnB1dFRva2VucxIq'
    'ChFjYWNoZV9yZWFkX3Rva2VucxgEIAEoDVIPY2FjaGVSZWFkVG9rZW5zEiwKEmNhY2hlX3dyaX'
    'RlX3Rva2VucxgFIAEoDVIQY2FjaGVXcml0ZVRva2VucxIjCg1vdXRwdXRfdG9rZW5zGAYgASgN'
    'UgxvdXRwdXRUb2tlbnMSGQoIY29zdF91c2QYByABKAFSB2Nvc3RVc2QSFgoGcm91bmRzGAggAS'
    'gNUgZyb3VuZHMSHAoJcmV3cml0dGVuGAkgASgIUglyZXdyaXR0ZW4=');

@$core.Deprecated('Use helpProposalDescriptor instead')
const HelpProposal$json = {
  '1': 'HelpProposal',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'actions',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpAction',
      '10': 'actions'
    },
  ],
};

/// Descriptor for `HelpProposal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpProposalDescriptor = $convert.base64Decode(
    'CgxIZWxwUHJvcG9zYWwSDgoCaWQYASABKAlSAmlkEjgKB2FjdGlvbnMYAiADKAsyHi5teXByZX'
    'NlbnRlci5hcGkudjEuSGVscEFjdGlvblIHYWN0aW9ucw==');

@$core.Deprecated('Use helpActionDescriptor instead')
const HelpAction$json = {
  '1': 'HelpAction',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HelpActionKind',
      '10': 'kind'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'target', '3': 3, '4': 1, '5': 9, '10': 'target'},
    {'1': 'text', '3': 4, '4': 1, '5': 9, '10': 'text'},
    {'1': 'position', '3': 5, '4': 1, '5': 13, '10': 'position'},
    {'1': 'live', '3': 6, '4': 1, '5': 8, '10': 'live'},
    {'1': 'destructive', '3': 7, '4': 1, '5': 8, '10': 'destructive'},
    {'1': 'restart', '3': 8, '4': 1, '5': 8, '10': 'restart'},
    {
      '1': 'live_command',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveCommand',
      '10': 'liveCommand'
    },
    {
      '1': 'edit_playlist',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditPlaylist',
      '10': 'editPlaylist'
    },
    {
      '1': 'edit_presentation',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditPresentation',
      '10': 'editPresentation'
    },
    {
      '1': 'settings',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Settings',
      '10': 'settings'
    },
    {'1': 'scripture', '3': 14, '4': 1, '5': 9, '10': 'scripture'},
    {
      '1': 'edit_rundown',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.EditRundown',
      '10': 'editRundown'
    },
  ],
};

/// Descriptor for `HelpAction`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpActionDescriptor = $convert.base64Decode(
    'CgpIZWxwQWN0aW9uEjYKBGtpbmQYASABKA4yIi5teXByZXNlbnRlci5hcGkudjEuSGVscEFjdG'
    'lvbktpbmRSBGtpbmQSEgoEbmFtZRgCIAEoCVIEbmFtZRIWCgZ0YXJnZXQYAyABKAlSBnRhcmdl'
    'dBISCgR0ZXh0GAQgASgJUgR0ZXh0EhoKCHBvc2l0aW9uGAUgASgNUghwb3NpdGlvbhISCgRsaX'
    'ZlGAYgASgIUgRsaXZlEiAKC2Rlc3RydWN0aXZlGAcgASgIUgtkZXN0cnVjdGl2ZRIYCgdyZXN0'
    'YXJ0GAggASgIUgdyZXN0YXJ0EkIKDGxpdmVfY29tbWFuZBgKIAEoCzIfLm15cHJlc2VudGVyLm'
    'FwaS52MS5MaXZlQ29tbWFuZFILbGl2ZUNvbW1hbmQSRQoNZWRpdF9wbGF5bGlzdBgLIAEoCzIg'
    'Lm15cHJlc2VudGVyLmFwaS52MS5FZGl0UGxheWxpc3RSDGVkaXRQbGF5bGlzdBJRChFlZGl0X3'
    'ByZXNlbnRhdGlvbhgMIAEoCzIkLm15cHJlc2VudGVyLmFwaS52MS5FZGl0UHJlc2VudGF0aW9u'
    'UhBlZGl0UHJlc2VudGF0aW9uEjgKCHNldHRpbmdzGA0gASgLMhwubXlwcmVzZW50ZXIuYXBpLn'
    'YxLlNldHRpbmdzUghzZXR0aW5ncxIcCglzY3JpcHR1cmUYDiABKAlSCXNjcmlwdHVyZRJCCgxl'
    'ZGl0X3J1bmRvd24YDyABKAsyHy5teXByZXNlbnRlci5hcGkudjEuRWRpdFJ1bmRvd25SC2VkaX'
    'RSdW5kb3du');

@$core.Deprecated('Use diagnoseDescriptor instead')
const Diagnose$json = {
  '1': 'Diagnose',
  '2': [
    {
      '1': 'symptom',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HelpSymptom',
      '10': 'symptom'
    },
  ],
};

/// Descriptor for `Diagnose`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List diagnoseDescriptor = $convert.base64Decode(
    'CghEaWFnbm9zZRI5CgdzeW1wdG9tGAEgASgOMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkhlbHBTeW'
    '1wdG9tUgdzeW1wdG9t');

@$core.Deprecated('Use diagnosisDescriptor instead')
const Diagnosis$json = {
  '1': 'Diagnosis',
  '2': [
    {
      '1': 'causes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpCause',
      '10': 'causes'
    },
  ],
};

/// Descriptor for `Diagnosis`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List diagnosisDescriptor = $convert.base64Decode(
    'CglEaWFnbm9zaXMSNQoGY2F1c2VzGAEgAygLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkhlbHBDYX'
    'VzZVIGY2F1c2Vz');

@$core.Deprecated('Use helpCauseDescriptor instead')
const HelpCause$json = {
  '1': 'HelpCause',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HelpCauseKind',
      '10': 'kind'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'detail', '3': 3, '4': 1, '5': 9, '10': 'detail'},
    {'1': 'number', '3': 4, '4': 1, '5': 5, '10': 'number'},
    {
      '1': 'fix',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HelpProposal',
      '10': 'fix'
    },
  ],
};

/// Descriptor for `HelpCause`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List helpCauseDescriptor = $convert.base64Decode(
    'CglIZWxwQ2F1c2USNQoEa2luZBgBIAEoDjIhLm15cHJlc2VudGVyLmFwaS52MS5IZWxwQ2F1c2'
    'VLaW5kUgRraW5kEhIKBG5hbWUYAiABKAlSBG5hbWUSFgoGZGV0YWlsGAMgASgJUgZkZXRhaWwS'
    'FgoGbnVtYmVyGAQgASgFUgZudW1iZXISMgoDZml4GAUgASgLMiAubXlwcmVzZW50ZXIuYXBpLn'
    'YxLkhlbHBQcm9wb3NhbFIDZml4');

@$core.Deprecated('Use checkPlaylistDescriptor instead')
const CheckPlaylist$json = {
  '1': 'CheckPlaylist',
  '2': [
    {'1': 'playlist_id', '3': 1, '4': 1, '5': 9, '10': 'playlistId'},
    {'1': 'background', '3': 2, '4': 1, '5': 8, '10': 'background'},
  ],
};

/// Descriptor for `CheckPlaylist`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkPlaylistDescriptor = $convert.base64Decode(
    'Cg1DaGVja1BsYXlsaXN0Eh8KC3BsYXlsaXN0X2lkGAEgASgJUgpwbGF5bGlzdElkEh4KCmJhY2'
    'tncm91bmQYAiABKAhSCmJhY2tncm91bmQ=');

@$core.Deprecated('Use playlistCheckDescriptor instead')
const PlaylistCheck$json = {
  '1': 'PlaylistCheck',
  '2': [
    {'1': 'playlist_id', '3': 1, '4': 1, '5': 9, '10': 'playlistId'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'findings',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.CheckFinding',
      '10': 'findings'
    },
    {'1': 'slides', '3': 4, '4': 1, '5': 13, '10': 'slides'},
    {'1': 'milliseconds', '3': 5, '4': 1, '5': 13, '10': 'milliseconds'},
  ],
};

/// Descriptor for `PlaylistCheck`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistCheckDescriptor = $convert.base64Decode(
    'Cg1QbGF5bGlzdENoZWNrEh8KC3BsYXlsaXN0X2lkGAEgASgJUgpwbGF5bGlzdElkEhoKCHJldm'
    'lzaW9uGAIgASgEUghyZXZpc2lvbhI8CghmaW5kaW5ncxgDIAMoCzIgLm15cHJlc2VudGVyLmFw'
    'aS52MS5DaGVja0ZpbmRpbmdSCGZpbmRpbmdzEhYKBnNsaWRlcxgEIAEoDVIGc2xpZGVzEiIKDG'
    '1pbGxpc2Vjb25kcxgFIAEoDVIMbWlsbGlzZWNvbmRz');

@$core.Deprecated('Use checkFindingDescriptor instead')
const CheckFinding$json = {
  '1': 'CheckFinding',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.CheckKind',
      '10': 'kind'
    },
    {'1': 'item', '3': 2, '4': 1, '5': 13, '10': 'item'},
    {'1': 'presentation_id', '3': 3, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'slide_id', '3': 4, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'slide', '3': 5, '4': 1, '5': 13, '10': 'slide'},
    {'1': 'screen', '3': 6, '4': 1, '5': 9, '10': 'screen'},
    {'1': 'text', '3': 7, '4': 1, '5': 9, '10': 'text'},
    {'1': 'value', '3': 8, '4': 1, '5': 2, '10': 'value'},
    {'1': 'limit', '3': 9, '4': 1, '5': 2, '10': 'limit'},
    {'1': 'at', '3': 10, '4': 1, '5': 1, '10': 'at'},
    {'1': 'segment_id', '3': 12, '4': 1, '5': 9, '10': 'segmentId'},
    {'1': 'slides', '3': 11, '4': 3, '5': 13, '10': 'slides'},
  ],
};

/// Descriptor for `CheckFinding`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkFindingDescriptor = $convert.base64Decode(
    'CgxDaGVja0ZpbmRpbmcSMQoEa2luZBgBIAEoDjIdLm15cHJlc2VudGVyLmFwaS52MS5DaGVja0'
    'tpbmRSBGtpbmQSEgoEaXRlbRgCIAEoDVIEaXRlbRInCg9wcmVzZW50YXRpb25faWQYAyABKAlS'
    'DnByZXNlbnRhdGlvbklkEhkKCHNsaWRlX2lkGAQgASgJUgdzbGlkZUlkEhQKBXNsaWRlGAUgAS'
    'gNUgVzbGlkZRIWCgZzY3JlZW4YBiABKAlSBnNjcmVlbhISCgR0ZXh0GAcgASgJUgR0ZXh0EhQK'
    'BXZhbHVlGAggASgCUgV2YWx1ZRIUCgVsaW1pdBgJIAEoAlIFbGltaXQSDgoCYXQYCiABKAFSAm'
    'F0Eh0KCnNlZ21lbnRfaWQYDCABKAlSCXNlZ21lbnRJZBIWCgZzbGlkZXMYCyADKA1SBnNsaWRl'
    'cw==');

@$core.Deprecated('Use importDeckDescriptor instead')
const ImportDeck$json = {
  '1': 'ImportDeck',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'library', '3': 2, '4': 1, '5': 9, '10': 'library'},
    {'1': 'source_id', '3': 3, '4': 1, '5': 9, '10': 'sourceId'},
    {
      '1': 'fonts',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.FontChange',
      '10': 'fonts'
    },
    {
      '1': 'paragraphs',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.ParagraphChange',
      '10': 'paragraphs'
    },
    {'1': 'canva_url', '3': 6, '4': 1, '5': 9, '10': 'canvaUrl'},
    {'1': 'refresh_canva', '3': 7, '4': 1, '5': 8, '10': 'refreshCanva'},
    {
      '1': 'moves',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckMove',
      '10': 'moves'
    },
    {'1': 'source_revision', '3': 9, '4': 1, '5': 4, '10': 'sourceRevision'},
    {'1': 'edit_base', '3': 10, '4': 1, '5': 4, '10': 'editBase'},
    {
      '1': 'inserts',
      '3': 11,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckInsert',
      '10': 'inserts'
    },
    {
      '1': 'removals',
      '3': 12,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckRemoval',
      '10': 'removals'
    },
    {
      '1': 'edit_card',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanAttachmentCard',
      '10': 'editCard'
    },
    {
      '1': 'page_edits',
      '3': 15,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckPageEdit',
      '10': 'pageEdits'
    },
    {
      '1': 'styles',
      '3': 16,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckStyle',
      '10': 'styles'
    },
    {'1': 'edit_session', '3': 17, '4': 1, '5': 9, '10': 'editSession'},
    {'1': 'drive_url', '3': 14, '4': 1, '5': 9, '10': 'driveUrl'},
  ],
};

/// Descriptor for `ImportDeck`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importDeckDescriptor = $convert.base64Decode(
    'CgpJbXBvcnREZWNrEhIKBHBhdGgYASABKAlSBHBhdGgSGAoHbGlicmFyeRgCIAEoCVIHbGlicm'
    'FyeRIbCglzb3VyY2VfaWQYAyABKAlSCHNvdXJjZUlkEjQKBWZvbnRzGAQgAygLMh4ubXlwcmVz'
    'ZW50ZXIuYXBpLnYxLkZvbnRDaGFuZ2VSBWZvbnRzEkMKCnBhcmFncmFwaHMYBSADKAsyIy5teX'
    'ByZXNlbnRlci5hcGkudjEuUGFyYWdyYXBoQ2hhbmdlUgpwYXJhZ3JhcGhzEhsKCWNhbnZhX3Vy'
    'bBgGIAEoCVIIY2FudmFVcmwSIwoNcmVmcmVzaF9jYW52YRgHIAEoCFIMcmVmcmVzaENhbnZhEj'
    'IKBW1vdmVzGAggAygLMhwubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2tNb3ZlUgVtb3ZlcxInCg9z'
    'b3VyY2VfcmV2aXNpb24YCSABKARSDnNvdXJjZVJldmlzaW9uEhsKCWVkaXRfYmFzZRgKIAEoBF'
    'IIZWRpdEJhc2USOAoHaW5zZXJ0cxgLIAMoCzIeLm15cHJlc2VudGVyLmFwaS52MS5EZWNrSW5z'
    'ZXJ0UgdpbnNlcnRzEjsKCHJlbW92YWxzGAwgAygLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2'
    'tSZW1vdmFsUghyZW1vdmFscxJDCgllZGl0X2NhcmQYDSABKAsyJi5teXByZXNlbnRlci5hcGku'
    'djEuUGxhbkF0dGFjaG1lbnRDYXJkUghlZGl0Q2FyZBI/CgpwYWdlX2VkaXRzGA8gAygLMiAubX'
    'lwcmVzZW50ZXIuYXBpLnYxLkRlY2tQYWdlRWRpdFIJcGFnZUVkaXRzEjUKBnN0eWxlcxgQIAMo'
    'CzIdLm15cHJlc2VudGVyLmFwaS52MS5EZWNrU3R5bGVSBnN0eWxlcxIhCgxlZGl0X3Nlc3Npb2'
    '4YESABKAlSC2VkaXRTZXNzaW9uEhsKCWRyaXZlX3VybBgOIAEoCVIIZHJpdmVVcmw=');

@$core.Deprecated('Use deckPageEditDescriptor instead')
const DeckPageEdit$json = {
  '1': 'DeckPageEdit',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'alpha', '3': 2, '4': 1, '5': 8, '9': 0, '10': 'alpha', '17': true},
    {'1': 'transition', '3': 3, '4': 1, '5': 9, '10': 'transition'},
    {'1': 'effect', '3': 4, '4': 1, '5': 9, '10': 'effect'},
  ],
  '8': [
    {'1': '_alpha'},
  ],
};

/// Descriptor for `DeckPageEdit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckPageEditDescriptor = $convert.base64Decode(
    'CgxEZWNrUGFnZUVkaXQSEgoEcGFnZRgBIAEoDVIEcGFnZRIZCgVhbHBoYRgCIAEoCEgAUgVhbH'
    'BoYYgBARIeCgp0cmFuc2l0aW9uGAMgASgJUgp0cmFuc2l0aW9uEhYKBmVmZmVjdBgEIAEoCVIG'
    'ZWZmZWN0QggKBl9hbHBoYQ==');

@$core.Deprecated('Use deckStyleDescriptor instead')
const DeckStyle$json = {
  '1': 'DeckStyle',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'element', '3': 2, '4': 1, '5': 13, '10': 'element'},
    {'1': 'bold', '3': 3, '4': 1, '5': 8, '9': 0, '10': 'bold', '17': true},
    {'1': 'italic', '3': 4, '4': 1, '5': 8, '9': 1, '10': 'italic', '17': true},
    {'1': 'rgb', '3': 5, '4': 1, '5': 13, '9': 2, '10': 'rgb', '17': true},
    {'1': 'size', '3': 6, '4': 1, '5': 2, '9': 3, '10': 'size', '17': true},
  ],
  '8': [
    {'1': '_bold'},
    {'1': '_italic'},
    {'1': '_rgb'},
    {'1': '_size'},
  ],
};

/// Descriptor for `DeckStyle`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckStyleDescriptor = $convert.base64Decode(
    'CglEZWNrU3R5bGUSEgoEcGFnZRgBIAEoDVIEcGFnZRIYCgdlbGVtZW50GAIgASgNUgdlbGVtZW'
    '50EhcKBGJvbGQYAyABKAhIAFIEYm9sZIgBARIbCgZpdGFsaWMYBCABKAhIAVIGaXRhbGljiAEB'
    'EhUKA3JnYhgFIAEoDUgCUgNyZ2KIAQESFwoEc2l6ZRgGIAEoAkgDUgRzaXpliAEBQgcKBV9ib2'
    'xkQgkKB19pdGFsaWNCBgoEX3JnYkIHCgVfc2l6ZQ==');

@$core.Deprecated('Use deckInsertDescriptor instead')
const DeckInsert$json = {
  '1': 'DeckInsert',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'rect', '3': 3, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'size', '3': 4, '4': 1, '5': 2, '10': 'size'},
    {'1': 'light', '3': 5, '4': 1, '5': 8, '10': 'light'},
    {
      '1': 'rectangle_rgb',
      '3': 6,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'rectangleRgb',
      '17': true
    },
  ],
  '8': [
    {'1': '_rectangle_rgb'},
  ],
};

/// Descriptor for `DeckInsert`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckInsertDescriptor = $convert.base64Decode(
    'CgpEZWNrSW5zZXJ0EhIKBHBhZ2UYASABKA1SBHBhZ2USEgoEdGV4dBgCIAEoCVIEdGV4dBISCg'
    'RyZWN0GAMgAygCUgRyZWN0EhIKBHNpemUYBCABKAJSBHNpemUSFAoFbGlnaHQYBSABKAhSBWxp'
    'Z2h0EigKDXJlY3RhbmdsZV9yZ2IYBiABKA1IAFIMcmVjdGFuZ2xlUmdiiAEBQhAKDl9yZWN0YW'
    '5nbGVfcmdi');

@$core.Deprecated('Use deckRemovalDescriptor instead')
const DeckRemoval$json = {
  '1': 'DeckRemoval',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'element', '3': 2, '4': 1, '5': 13, '10': 'element'},
  ],
};

/// Descriptor for `DeckRemoval`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckRemovalDescriptor = $convert.base64Decode(
    'CgtEZWNrUmVtb3ZhbBISCgRwYWdlGAEgASgNUgRwYWdlEhgKB2VsZW1lbnQYAiABKA1SB2VsZW'
    '1lbnQ=');

@$core.Deprecated('Use deckMoveDescriptor instead')
const DeckMove$json = {
  '1': 'DeckMove',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'element', '3': 2, '4': 1, '5': 13, '10': 'element'},
    {'1': 'rect', '3': 3, '4': 3, '5': 2, '10': 'rect'},
  ],
};

/// Descriptor for `DeckMove`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckMoveDescriptor = $convert.base64Decode(
    'CghEZWNrTW92ZRISCgRwYWdlGAEgASgNUgRwYWdlEhgKB2VsZW1lbnQYAiABKA1SB2VsZW1lbn'
    'QSEgoEcmVjdBgDIAMoAlIEcmVjdA==');

@$core.Deprecated('Use getDeckPageDescriptor instead')
const GetDeckPage$json = {
  '1': 'GetDeckPage',
  '2': [
    {
      '1': 'changes',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ImportDeck',
      '10': 'changes'
    },
    {'1': 'page', '3': 2, '4': 1, '5': 13, '10': 'page'},
  ],
};

/// Descriptor for `GetDeckPage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getDeckPageDescriptor = $convert.base64Decode(
    'CgtHZXREZWNrUGFnZRI4CgdjaGFuZ2VzGAEgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLkltcG'
    '9ydERlY2tSB2NoYW5nZXMSEgoEcGFnZRgCIAEoDVIEcGFnZQ==');

@$core.Deprecated('Use deckPagePreviewDescriptor instead')
const DeckPagePreview$json = {
  '1': 'DeckPagePreview',
  '2': [
    {'1': 'size', '3': 1, '4': 3, '5': 2, '10': 'size'},
    {'1': 'background', '3': 2, '4': 3, '5': 2, '10': 'background'},
    {
      '1': 'layers',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckLayer',
      '10': 'layers'
    },
    {'1': 'alpha', '3': 4, '4': 1, '5': 8, '10': 'alpha'},
    {'1': 'animations', '3': 5, '4': 1, '5': 13, '10': 'animations'},
    {'1': 'videos', '3': 6, '4': 1, '5': 13, '10': 'videos'},
    {'1': 'audio', '3': 7, '4': 1, '5': 13, '10': 'audio'},
    {'1': 'issues', '3': 8, '4': 3, '5': 9, '10': 'issues'},
    {'1': 'transition', '3': 9, '4': 1, '5': 9, '10': 'transition'},
  ],
};

/// Descriptor for `DeckPagePreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckPagePreviewDescriptor = $convert.base64Decode(
    'Cg9EZWNrUGFnZVByZXZpZXcSEgoEc2l6ZRgBIAMoAlIEc2l6ZRIeCgpiYWNrZ3JvdW5kGAIgAy'
    'gCUgpiYWNrZ3JvdW5kEjUKBmxheWVycxgDIAMoCzIdLm15cHJlc2VudGVyLmFwaS52MS5EZWNr'
    'TGF5ZXJSBmxheWVycxIUCgVhbHBoYRgEIAEoCFIFYWxwaGESHgoKYW5pbWF0aW9ucxgFIAEoDV'
    'IKYW5pbWF0aW9ucxIWCgZ2aWRlb3MYBiABKA1SBnZpZGVvcxIUCgVhdWRpbxgHIAEoDVIFYXVk'
    'aW8SFgoGaXNzdWVzGAggAygJUgZpc3N1ZXMSHgoKdHJhbnNpdGlvbhgJIAEoCVIKdHJhbnNpdG'
    'lvbg==');

@$core.Deprecated('Use deckLayerDescriptor instead')
const DeckLayer$json = {
  '1': 'DeckLayer',
  '2': [
    {'1': 'element', '3': 1, '4': 1, '5': 13, '10': 'element'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
    {'1': 'rect', '3': 3, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'png', '3': 4, '4': 1, '5': 12, '10': 'png'},
    {
      '1': 'kind',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.DeckLayer.Kind',
      '10': 'kind'
    },
    {'1': 'removable', '3': 6, '4': 1, '5': 8, '10': 'removable'},
    {'1': 'bold', '3': 7, '4': 1, '5': 8, '10': 'bold'},
    {'1': 'italic', '3': 8, '4': 1, '5': 8, '10': 'italic'},
    {'1': 'rgb', '3': 9, '4': 1, '5': 13, '10': 'rgb'},
    {'1': 'font_size', '3': 10, '4': 1, '5': 2, '10': 'fontSize'},
    {'1': 'paragraphs', '3': 11, '4': 3, '5': 13, '10': 'paragraphs'},
  ],
  '4': [DeckLayer_Kind$json],
};

@$core.Deprecated('Use deckLayerDescriptor instead')
const DeckLayer_Kind$json = {
  '1': 'Kind',
  '2': [
    {'1': 'TEXT', '2': 0},
    {'1': 'PICTURE', '2': 1},
    {'1': 'SHAPE', '2': 2},
    {'1': 'BACKGROUND', '2': 3},
  ],
};

/// Descriptor for `DeckLayer`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckLayerDescriptor = $convert.base64Decode(
    'CglEZWNrTGF5ZXISGAoHZWxlbWVudBgBIAEoDVIHZWxlbWVudBIUCgVsYWJlbBgCIAEoCVIFbG'
    'FiZWwSEgoEcmVjdBgDIAMoAlIEcmVjdBIQCgNwbmcYBCABKAxSA3BuZxI2CgRraW5kGAUgASgO'
    'MiIubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2tMYXllci5LaW5kUgRraW5kEhwKCXJlbW92YWJsZR'
    'gGIAEoCFIJcmVtb3ZhYmxlEhIKBGJvbGQYByABKAhSBGJvbGQSFgoGaXRhbGljGAggASgIUgZp'
    'dGFsaWMSEAoDcmdiGAkgASgNUgNyZ2ISGwoJZm9udF9zaXplGAogASgCUghmb250U2l6ZRIeCg'
    'pwYXJhZ3JhcGhzGAsgAygNUgpwYXJhZ3JhcGhzIjgKBEtpbmQSCAoEVEVYVBAAEgsKB1BJQ1RV'
    'UkUQARIJCgVTSEFQRRACEg4KCkJBQ0tHUk9VTkQQAw==');

@$core.Deprecated('Use fontChangeDescriptor instead')
const FontChange$json = {
  '1': 'FontChange',
  '2': [
    {'1': 'family', '3': 1, '4': 1, '5': 9, '10': 'family'},
    {'1': 'replacement', '3': 2, '4': 1, '5': 9, '10': 'replacement'},
  ],
};

/// Descriptor for `FontChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fontChangeDescriptor = $convert.base64Decode(
    'CgpGb250Q2hhbmdlEhYKBmZhbWlseRgBIAEoCVIGZmFtaWx5EiAKC3JlcGxhY2VtZW50GAIgAS'
    'gJUgtyZXBsYWNlbWVudA==');

@$core.Deprecated('Use paragraphChangeDescriptor instead')
const ParagraphChange$json = {
  '1': 'ParagraphChange',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'paragraph', '3': 2, '4': 1, '5': 13, '10': 'paragraph'},
    {'1': 'original', '3': 3, '4': 1, '5': 9, '10': 'original'},
    {'1': 'replacement', '3': 4, '4': 1, '5': 9, '10': 'replacement'},
  ],
};

/// Descriptor for `ParagraphChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List paragraphChangeDescriptor = $convert.base64Decode(
    'Cg9QYXJhZ3JhcGhDaGFuZ2USEgoEcGFnZRgBIAEoDVIEcGFnZRIcCglwYXJhZ3JhcGgYAiABKA'
    '1SCXBhcmFncmFwaBIaCghvcmlnaW5hbBgDIAEoCVIIb3JpZ2luYWwSIAoLcmVwbGFjZW1lbnQY'
    'BCABKAlSC3JlcGxhY2VtZW50');

@$core.Deprecated('Use importMediaDescriptor instead')
const ImportMedia$json = {
  '1': 'ImportMedia',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'background', '3': 2, '4': 1, '5': 8, '10': 'background'},
    {'1': 'music', '3': 3, '4': 1, '5': 8, '10': 'music'},
    {'1': 'drive_url', '3': 4, '4': 1, '5': 9, '10': 'driveUrl'},
    {'1': 'drive_kind', '3': 5, '4': 1, '5': 9, '10': 'driveKind'},
    {'1': 'canva_url', '3': 6, '4': 1, '5': 9, '10': 'canvaUrl'},
    {'1': 'canva_package', '3': 7, '4': 1, '5': 9, '10': 'canvaPackage'},
    {'1': 'canva_page', '3': 8, '4': 1, '5': 13, '10': 'canvaPage'},
    {'1': 'canva_video', '3': 9, '4': 1, '5': 8, '10': 'canvaVideo'},
    {'1': 'upload', '3': 10, '4': 1, '5': 9, '10': 'upload'},
  ],
};

/// Descriptor for `ImportMedia`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importMediaDescriptor = $convert.base64Decode(
    'CgtJbXBvcnRNZWRpYRISCgRwYXRoGAEgASgJUgRwYXRoEh4KCmJhY2tncm91bmQYAiABKAhSCm'
    'JhY2tncm91bmQSFAoFbXVzaWMYAyABKAhSBW11c2ljEhsKCWRyaXZlX3VybBgEIAEoCVIIZHJp'
    'dmVVcmwSHQoKZHJpdmVfa2luZBgFIAEoCVIJZHJpdmVLaW5kEhsKCWNhbnZhX3VybBgGIAEoCV'
    'IIY2FudmFVcmwSIwoNY2FudmFfcGFja2FnZRgHIAEoCVIMY2FudmFQYWNrYWdlEh0KCmNhbnZh'
    'X3BhZ2UYCCABKA1SCWNhbnZhUGFnZRIfCgtjYW52YV92aWRlbxgJIAEoCFIKY2FudmFWaWRlbx'
    'IWCgZ1cGxvYWQYCiABKAlSBnVwbG9hZA==');

@$core.Deprecated('Use canvaMediaPreviewDescriptor instead')
const CanvaMediaPreview$json = {
  '1': 'CanvaMediaPreview',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'pages',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.CanvaMediaPage',
      '10': 'pages'
    },
  ],
};

/// Descriptor for `CanvaMediaPreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List canvaMediaPreviewDescriptor = $convert.base64Decode(
    'ChFDYW52YU1lZGlhUHJldmlldxIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZR'
    'I4CgVwYWdlcxgDIAMoCzIiLm15cHJlc2VudGVyLmFwaS52MS5DYW52YU1lZGlhUGFnZVIFcGFn'
    'ZXM=');

@$core.Deprecated('Use canvaMediaPageDescriptor instead')
const CanvaMediaPage$json = {
  '1': 'CanvaMediaPage',
  '2': [
    {'1': 'thumbnail', '3': 1, '4': 1, '5': 12, '10': 'thumbnail'},
    {'1': 'motion', '3': 2, '4': 1, '5': 8, '10': 'motion'},
    {'1': 'audio', '3': 3, '4': 1, '5': 8, '10': 'audio'},
    {'1': 'millis', '3': 4, '4': 1, '5': 13, '10': 'millis'},
  ],
};

/// Descriptor for `CanvaMediaPage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List canvaMediaPageDescriptor = $convert.base64Decode(
    'Cg5DYW52YU1lZGlhUGFnZRIcCgl0aHVtYm5haWwYASABKAxSCXRodW1ibmFpbBIWCgZtb3Rpb2'
    '4YAiABKAhSBm1vdGlvbhIUCgVhdWRpbxgDIAEoCFIFYXVkaW8SFgoGbWlsbGlzGAQgASgNUgZt'
    'aWxsaXM=');

@$core.Deprecated('Use deckImportedDescriptor instead')
const DeckImported$json = {
  '1': 'DeckImported',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {'1': 'slides', '3': 3, '4': 1, '5': 13, '10': 'slides'},
    {
      '1': 'deck',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckImport',
      '10': 'deck'
    },
    {'1': 'embedded_fonts', '3': 5, '4': 3, '5': 9, '10': 'embeddedFonts'},
    {'1': 'canva_pages', '3': 6, '4': 1, '5': 13, '10': 'canvaPages'},
    {'1': 'canva_clips', '3': 7, '4': 1, '5': 13, '10': 'canvaClips'},
    {'1': 'plan_pending', '3': 8, '4': 1, '5': 8, '10': 'planPending'},
    {'1': 'plan_conflict', '3': 9, '4': 1, '5': 8, '10': 'planConflict'},
    {'1': 'pptx_pages', '3': 10, '4': 1, '5': 13, '10': 'pptxPages'},
    {
      '1': 'pptx_transitions',
      '3': 11,
      '4': 1,
      '5': 13,
      '10': 'pptxTransitions'
    },
  ],
};

/// Descriptor for `DeckImported`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckImportedDescriptor = $convert.base64Decode(
    'CgxEZWNrSW1wb3J0ZWQSJwoPcHJlc2VudGF0aW9uX2lkGAEgASgJUg5wcmVzZW50YXRpb25JZB'
    'IaCghyZXZpc2lvbhgCIAEoBFIIcmV2aXNpb24SFgoGc2xpZGVzGAMgASgNUgZzbGlkZXMSMgoE'
    'ZGVjaxgEIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5EZWNrSW1wb3J0UgRkZWNrEiUKDmVtYm'
    'VkZGVkX2ZvbnRzGAUgAygJUg1lbWJlZGRlZEZvbnRzEh8KC2NhbnZhX3BhZ2VzGAYgASgNUgpj'
    'YW52YVBhZ2VzEh8KC2NhbnZhX2NsaXBzGAcgASgNUgpjYW52YUNsaXBzEiEKDHBsYW5fcGVuZG'
    'luZxgIIAEoCFILcGxhblBlbmRpbmcSIwoNcGxhbl9jb25mbGljdBgJIAEoCFIMcGxhbkNvbmZs'
    'aWN0Eh0KCnBwdHhfcGFnZXMYCiABKA1SCXBwdHhQYWdlcxIpChBwcHR4X3RyYW5zaXRpb25zGA'
    'sgASgNUg9wcHR4VHJhbnNpdGlvbnM=');

@$core.Deprecated('Use getSetupDescriptor instead')
const GetSetup$json = {
  '1': 'GetSetup',
};

/// Descriptor for `GetSetup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSetupDescriptor =
    $convert.base64Decode('CghHZXRTZXR1cA==');

@$core.Deprecated('Use setSettingsDescriptor instead')
const SetSettings$json = {
  '1': 'SetSettings',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Settings',
      '10': 'settings'
    },
  ],
};

/// Descriptor for `SetSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setSettingsDescriptor = $convert.base64Decode(
    'CgtTZXRTZXR0aW5ncxI4CghzZXR0aW5ncxgBIAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS5TZX'
    'R0aW5nc1IIc2V0dGluZ3M=');

@$core.Deprecated('Use newTokenDescriptor instead')
const NewToken$json = {
  '1': 'NewToken',
};

/// Descriptor for `NewToken`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List newTokenDescriptor =
    $convert.base64Decode('CghOZXdUb2tlbg==');

@$core.Deprecated('Use playTestToneDescriptor instead')
const PlayTestTone$json = {
  '1': 'PlayTestTone',
};

/// Descriptor for `PlayTestTone`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playTestToneDescriptor =
    $convert.base64Decode('CgxQbGF5VGVzdFRvbmU=');

@$core.Deprecated('Use setupInfoDescriptor instead')
const SetupInfo$json = {
  '1': 'SetupInfo',
  '2': [
    {
      '1': 'settings',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Settings',
      '10': 'settings'
    },
    {
      '1': 'audio_devices',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioDeviceInfo',
      '10': 'audioDevices'
    },
    {
      '1': 'displays',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayInfo',
      '10': 'displays'
    },
    {'1': 'ndi_available', '3': 4, '4': 1, '5': 8, '10': 'ndiAvailable'},
    {'1': 'restart_needed', '3': 5, '4': 3, '5': 9, '10': 'restartNeeded'},
    {'1': 'help_key', '3': 6, '4': 1, '5': 8, '10': 'helpKey'},
    {
      '1': 'auto_learned',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.KindChoice',
      '10': 'autoLearned'
    },
    {'1': 'propresenter', '3': 8, '4': 1, '5': 9, '10': 'propresenter'},
    {
      '1': 'propresenter_presentations',
      '3': 9,
      '4': 1,
      '5': 13,
      '10': 'propresenterPresentations'
    },
    {
      '1': 'screens_in_use',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.OutputScreen',
      '10': 'screensInUse'
    },
    {'1': 'listening', '3': 11, '4': 1, '5': 9, '10': 'listening'},
    {
      '1': 'backups',
      '3': 12,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BackupFile',
      '10': 'backups'
    },
    {
      '1': 'update',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.UpdateState',
      '10': 'update'
    },
    {'1': 'ndi_firewall', '3': 21, '4': 1, '5': 8, '10': 'ndiFirewall'},
    {
      '1': 'sdi_cards',
      '3': 23,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SdiCard',
      '10': 'sdiCards'
    },
    {
      '1': 'test_library_available',
      '3': 22,
      '4': 1,
      '5': 8,
      '10': 'testLibraryAvailable'
    },
    {
      '1': 'stage_fallback_screen',
      '3': 24,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'stageFallbackScreen',
      '17': true
    },
  ],
  '8': [
    {'1': '_stage_fallback_screen'},
  ],
};

/// Descriptor for `SetupInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setupInfoDescriptor = $convert.base64Decode(
    'CglTZXR1cEluZm8SOAoIc2V0dGluZ3MYASABKAsyHC5teXByZXNlbnRlci5hcGkudjEuU2V0dG'
    'luZ3NSCHNldHRpbmdzEkgKDWF1ZGlvX2RldmljZXMYAiADKAsyIy5teXByZXNlbnRlci5hcGku'
    'djEuQXVkaW9EZXZpY2VJbmZvUgxhdWRpb0RldmljZXMSOwoIZGlzcGxheXMYAyADKAsyHy5teX'
    'ByZXNlbnRlci5hcGkudjEuRGlzcGxheUluZm9SCGRpc3BsYXlzEiMKDW5kaV9hdmFpbGFibGUY'
    'BCABKAhSDG5kaUF2YWlsYWJsZRIlCg5yZXN0YXJ0X25lZWRlZBgFIAMoCVINcmVzdGFydE5lZW'
    'RlZBIZCghoZWxwX2tleRgGIAEoCFIHaGVscEtleRJBCgxhdXRvX2xlYXJuZWQYByADKAsyHi5t'
    'eXByZXNlbnRlci5hcGkudjEuS2luZENob2ljZVILYXV0b0xlYXJuZWQSIgoMcHJvcHJlc2VudG'
    'VyGAggASgJUgxwcm9wcmVzZW50ZXISPQoacHJvcHJlc2VudGVyX3ByZXNlbnRhdGlvbnMYCSAB'
    'KA1SGXByb3ByZXNlbnRlclByZXNlbnRhdGlvbnMSRgoOc2NyZWVuc19pbl91c2UYCiADKAsyIC'
    '5teXByZXNlbnRlci5hcGkudjEuT3V0cHV0U2NyZWVuUgxzY3JlZW5zSW5Vc2USHAoJbGlzdGVu'
    'aW5nGAsgASgJUglsaXN0ZW5pbmcSOAoHYmFja3VwcxgMIAMoCzIeLm15cHJlc2VudGVyLmFwaS'
    '52MS5CYWNrdXBGaWxlUgdiYWNrdXBzEjcKBnVwZGF0ZRgUIAEoCzIfLm15cHJlc2VudGVyLmFw'
    'aS52MS5VcGRhdGVTdGF0ZVIGdXBkYXRlEiEKDG5kaV9maXJld2FsbBgVIAEoCFILbmRpRmlyZX'
    'dhbGwSOAoJc2RpX2NhcmRzGBcgAygLMhsubXlwcmVzZW50ZXIuYXBpLnYxLlNkaUNhcmRSCHNk'
    'aUNhcmRzEjQKFnRlc3RfbGlicmFyeV9hdmFpbGFibGUYFiABKAhSFHRlc3RMaWJyYXJ5QXZhaW'
    'xhYmxlEjcKFXN0YWdlX2ZhbGxiYWNrX3NjcmVlbhgYIAEoCUgAUhNzdGFnZUZhbGxiYWNrU2Ny'
    'ZWVuiAEBQhgKFl9zdGFnZV9mYWxsYmFja19zY3JlZW4=');

@$core.Deprecated('Use backupFileDescriptor instead')
const BackupFile$json = {
  '1': 'BackupFile',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'bytes', '3': 2, '4': 1, '5': 4, '10': 'bytes'},
    {'1': 'time_ms', '3': 3, '4': 1, '5': 3, '10': 'timeMs'},
  ],
};

/// Descriptor for `BackupFile`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backupFileDescriptor = $convert.base64Decode(
    'CgpCYWNrdXBGaWxlEhIKBHBhdGgYASABKAlSBHBhdGgSFAoFYnl0ZXMYAiABKARSBWJ5dGVzEh'
    'cKB3RpbWVfbXMYAyABKANSBnRpbWVNcw==');

@$core.Deprecated('Use restoreBackupDescriptor instead')
const RestoreBackup$json = {
  '1': 'RestoreBackup',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'test_library', '3': 2, '4': 1, '5': 8, '10': 'testLibrary'},
  ],
};

/// Descriptor for `RestoreBackup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List restoreBackupDescriptor = $convert.base64Decode(
    'Cg1SZXN0b3JlQmFja3VwEhIKBHBhdGgYASABKAlSBHBhdGgSIQoMdGVzdF9saWJyYXJ5GAIgAS'
    'gIUgt0ZXN0TGlicmFyeQ==');

@$core.Deprecated('Use applyUpdateDescriptor instead')
const ApplyUpdate$json = {
  '1': 'ApplyUpdate',
  '2': [
    {'1': 'version', '3': 1, '4': 1, '5': 9, '10': 'version'},
    {
      '1': 'confirmed_position',
      '3': 2,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'confirmedPosition',
      '17': true
    },
  ],
  '8': [
    {'1': '_confirmed_position'},
  ],
};

/// Descriptor for `ApplyUpdate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyUpdateDescriptor = $convert.base64Decode(
    'CgtBcHBseVVwZGF0ZRIYCgd2ZXJzaW9uGAEgASgJUgd2ZXJzaW9uEjIKEmNvbmZpcm1lZF9wb3'
    'NpdGlvbhgCIAEoBEgAUhFjb25maXJtZWRQb3NpdGlvbogBAUIVChNfY29uZmlybWVkX3Bvc2l0'
    'aW9u');

@$core.Deprecated('Use allowNdiDescriptor instead')
const AllowNdi$json = {
  '1': 'AllowNdi',
};

/// Descriptor for `AllowNdi`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List allowNdiDescriptor =
    $convert.base64Decode('CghBbGxvd05kaQ==');

@$core.Deprecated('Use checkForUpdatesDescriptor instead')
const CheckForUpdates$json = {
  '1': 'CheckForUpdates',
};

/// Descriptor for `CheckForUpdates`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List checkForUpdatesDescriptor =
    $convert.base64Decode('Cg9DaGVja0ZvclVwZGF0ZXM=');

@$core.Deprecated('Use updateStateDescriptor instead')
const UpdateState$json = {
  '1': 'UpdateState',
  '2': [
    {'1': 'version', '3': 1, '4': 1, '5': 9, '10': 'version'},
    {'1': 'ready', '3': 2, '4': 1, '5': 9, '10': 'ready'},
    {'1': 'checked_ms', '3': 3, '4': 1, '5': 3, '10': 'checkedMs'},
    {'1': 'error', '3': 4, '4': 1, '5': 9, '10': 'error'},
    {'1': 'checking', '3': 5, '4': 1, '5': 8, '10': 'checking'},
  ],
};

/// Descriptor for `UpdateState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateStateDescriptor = $convert.base64Decode(
    'CgtVcGRhdGVTdGF0ZRIYCgd2ZXJzaW9uGAEgASgJUgd2ZXJzaW9uEhQKBXJlYWR5GAIgASgJUg'
    'VyZWFkeRIdCgpjaGVja2VkX21zGAMgASgDUgljaGVja2VkTXMSFAoFZXJyb3IYBCABKAlSBWVy'
    'cm9yEhoKCGNoZWNraW5nGAUgASgIUghjaGVja2luZw==');

@$core.Deprecated('Use settingsDescriptor instead')
const Settings$json = {
  '1': 'Settings',
  '2': [
    {
      '1': 'api',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ApiSettings',
      '10': 'api'
    },
    {
      '1': 'audio',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioSettings',
      '10': 'audio'
    },
    {
      '1': 'backup',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BackupSettings',
      '10': 'backup'
    },
    {
      '1': 'screens',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.OutputScreen',
      '10': 'screens'
    },
    {
      '1': 'auto',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AutoSettings',
      '10': 'auto'
    },
    {
      '1': 'operator',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.OperatorSettings',
      '10': 'operator'
    },
    {'1': 'first_run', '3': 7, '4': 1, '5': 8, '10': 'firstRun'},
    {'1': 'frame_rate', '3': 8, '4': 1, '5': 9, '10': 'frameRate'},
    {
      '1': 'update',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.UpdateSettings',
      '10': 'update'
    },
    {'1': 'start_at_sign_in', '3': 21, '4': 1, '5': 8, '10': 'startAtSignIn'},
    {
      '1': 'studio',
      '3': 30,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StudioSettings',
      '10': 'studio'
    },
    {
      '1': 'standby_picture',
      '3': 31,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'standbyPicture',
      '17': true
    },
    {
      '1': 'cameras',
      '3': 32,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CameraSettings',
      '10': 'cameras'
    },
    {
      '1': 'controllers',
      '3': 33,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ControllerSettings',
      '10': 'controllers'
    },
  ],
  '8': [
    {'1': '_standby_picture'},
  ],
};

/// Descriptor for `Settings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List settingsDescriptor = $convert.base64Decode(
    'CghTZXR0aW5ncxIxCgNhcGkYASABKAsyHy5teXByZXNlbnRlci5hcGkudjEuQXBpU2V0dGluZ3'
    'NSA2FwaRI3CgVhdWRpbxgCIAEoCzIhLm15cHJlc2VudGVyLmFwaS52MS5BdWRpb1NldHRpbmdz'
    'UgVhdWRpbxI6CgZiYWNrdXAYAyABKAsyIi5teXByZXNlbnRlci5hcGkudjEuQmFja3VwU2V0dG'
    'luZ3NSBmJhY2t1cBI6CgdzY3JlZW5zGAQgAygLMiAubXlwcmVzZW50ZXIuYXBpLnYxLk91dHB1'
    'dFNjcmVlblIHc2NyZWVucxI0CgRhdXRvGAUgASgLMiAubXlwcmVzZW50ZXIuYXBpLnYxLkF1dG'
    '9TZXR0aW5nc1IEYXV0bxJACghvcGVyYXRvchgGIAEoCzIkLm15cHJlc2VudGVyLmFwaS52MS5P'
    'cGVyYXRvclNldHRpbmdzUghvcGVyYXRvchIbCglmaXJzdF9ydW4YByABKAhSCGZpcnN0UnVuEh'
    '0KCmZyYW1lX3JhdGUYCCABKAlSCWZyYW1lUmF0ZRI6CgZ1cGRhdGUYFCABKAsyIi5teXByZXNl'
    'bnRlci5hcGkudjEuVXBkYXRlU2V0dGluZ3NSBnVwZGF0ZRInChBzdGFydF9hdF9zaWduX2luGB'
    'UgASgIUg1zdGFydEF0U2lnbkluEjoKBnN0dWRpbxgeIAEoCzIiLm15cHJlc2VudGVyLmFwaS52'
    'MS5TdHVkaW9TZXR0aW5nc1IGc3R1ZGlvEiwKD3N0YW5kYnlfcGljdHVyZRgfIAEoCUgAUg5zdG'
    'FuZGJ5UGljdHVyZYgBARI8CgdjYW1lcmFzGCAgASgLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkNh'
    'bWVyYVNldHRpbmdzUgdjYW1lcmFzEkgKC2NvbnRyb2xsZXJzGCEgASgLMiYubXlwcmVzZW50ZX'
    'IuYXBpLnYxLkNvbnRyb2xsZXJTZXR0aW5nc1ILY29udHJvbGxlcnNCEgoQX3N0YW5kYnlfcGlj'
    'dHVyZQ==');

@$core.Deprecated('Use controllerSettingsDescriptor instead')
const ControllerSettings$json = {
  '1': 'ControllerSettings',
  '2': [
    {'1': 'midi_device', '3': 1, '4': 1, '5': 9, '10': 'midiDevice'},
    {
      '1': 'keys',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.ControllerKey',
      '10': 'keys'
    },
    {'1': 'osc_port', '3': 3, '4': 1, '5': 13, '10': 'oscPort'},
    {'1': 'osc', '3': 4, '4': 1, '5': 8, '10': 'osc'},
  ],
};

/// Descriptor for `ControllerSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List controllerSettingsDescriptor = $convert.base64Decode(
    'ChJDb250cm9sbGVyU2V0dGluZ3MSHwoLbWlkaV9kZXZpY2UYASABKAlSCm1pZGlEZXZpY2USNQ'
    'oEa2V5cxgCIAMoCzIhLm15cHJlc2VudGVyLmFwaS52MS5Db250cm9sbGVyS2V5UgRrZXlzEhkK'
    'CG9zY19wb3J0GAMgASgNUgdvc2NQb3J0EhAKA29zYxgEIAEoCFIDb3Nj');

@$core.Deprecated('Use controllerKeyDescriptor instead')
const ControllerKey$json = {
  '1': 'ControllerKey',
  '2': [
    {'1': 'input', '3': 1, '4': 1, '5': 9, '10': 'input'},
    {'1': 'action', '3': 2, '4': 1, '5': 9, '10': 'action'},
  ],
};

/// Descriptor for `ControllerKey`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List controllerKeyDescriptor = $convert.base64Decode(
    'Cg1Db250cm9sbGVyS2V5EhQKBWlucHV0GAEgASgJUgVpbnB1dBIWCgZhY3Rpb24YAiABKAlSBm'
    'FjdGlvbg==');

@$core.Deprecated('Use findControllersDescriptor instead')
const FindControllers$json = {
  '1': 'FindControllers',
  '2': [
    {'1': 'learn', '3': 1, '4': 1, '5': 8, '10': 'learn'},
  ],
};

/// Descriptor for `FindControllers`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List findControllersDescriptor = $convert
    .base64Decode('Cg9GaW5kQ29udHJvbGxlcnMSFAoFbGVhcm4YASABKAhSBWxlYXJu');

@$core.Deprecated('Use controllerListDescriptor instead')
const ControllerList$json = {
  '1': 'ControllerList',
  '2': [
    {'1': 'midi_available', '3': 1, '4': 1, '5': 8, '10': 'midiAvailable'},
    {'1': 'devices', '3': 2, '4': 3, '5': 9, '10': 'devices'},
    {'1': 'last_input', '3': 3, '4': 1, '5': 9, '10': 'lastInput'},
    {'1': 'count', '3': 4, '4': 1, '5': 13, '10': 'count'},
    {'1': 'osc_error', '3': 5, '4': 1, '5': 9, '10': 'oscError'},
    {'1': 'last_message', '3': 6, '4': 1, '5': 9, '10': 'lastMessage'},
    {'1': 'message_known', '3': 7, '4': 1, '5': 8, '10': 'messageKnown'},
    {'1': 'address', '3': 8, '4': 1, '5': 9, '10': 'address'},
    {'1': 'last_action', '3': 9, '4': 1, '5': 9, '10': 'lastAction'},
  ],
};

/// Descriptor for `ControllerList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List controllerListDescriptor = $convert.base64Decode(
    'Cg5Db250cm9sbGVyTGlzdBIlCg5taWRpX2F2YWlsYWJsZRgBIAEoCFINbWlkaUF2YWlsYWJsZR'
    'IYCgdkZXZpY2VzGAIgAygJUgdkZXZpY2VzEh0KCmxhc3RfaW5wdXQYAyABKAlSCWxhc3RJbnB1'
    'dBIUCgVjb3VudBgEIAEoDVIFY291bnQSGwoJb3NjX2Vycm9yGAUgASgJUghvc2NFcnJvchIhCg'
    'xsYXN0X21lc3NhZ2UYBiABKAlSC2xhc3RNZXNzYWdlEiMKDW1lc3NhZ2Vfa25vd24YByABKAhS'
    'DG1lc3NhZ2VLbm93bhIYCgdhZGRyZXNzGAggASgJUgdhZGRyZXNzEh8KC2xhc3RfYWN0aW9uGA'
    'kgASgJUgpsYXN0QWN0aW9u');

@$core.Deprecated('Use cameraSettingsDescriptor instead')
const CameraSettings$json = {
  '1': 'CameraSettings',
  '2': [
    {
      '1': 'list',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Camera',
      '10': 'list'
    },
  ],
};

/// Descriptor for `CameraSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cameraSettingsDescriptor = $convert.base64Decode(
    'Cg5DYW1lcmFTZXR0aW5ncxIuCgRsaXN0GAEgAygLMhoubXlwcmVzZW50ZXIuYXBpLnYxLkNhbW'
    'VyYVIEbGlzdA==');

@$core.Deprecated('Use cameraDescriptor instead')
const Camera$json = {
  '1': 'Camera',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'source', '3': 3, '4': 1, '5': 9, '10': 'source'},
  ],
};

/// Descriptor for `Camera`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cameraDescriptor = $convert.base64Decode(
    'CgZDYW1lcmESDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSFgoGc291cmNlGA'
    'MgASgJUgZzb3VyY2U=');

@$core.Deprecated('Use cameraListDescriptor instead')
const CameraList$json = {
  '1': 'CameraList',
  '2': [
    {
      '1': 'found',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.FoundCamera',
      '10': 'found'
    },
    {'1': 'ndi_available', '3': 2, '4': 1, '5': 8, '10': 'ndiAvailable'},
    {
      '1': 'states',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.CameraState',
      '10': 'states'
    },
  ],
};

/// Descriptor for `CameraList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cameraListDescriptor = $convert.base64Decode(
    'CgpDYW1lcmFMaXN0EjUKBWZvdW5kGAEgAygLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkZvdW5kQ2'
    'FtZXJhUgVmb3VuZBIjCg1uZGlfYXZhaWxhYmxlGAIgASgIUgxuZGlBdmFpbGFibGUSNwoGc3Rh'
    'dGVzGAMgAygLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkNhbWVyYVN0YXRlUgZzdGF0ZXM=');

@$core.Deprecated('Use foundCameraDescriptor instead')
const FoundCamera$json = {
  '1': 'FoundCamera',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'ndi', '3': 3, '4': 1, '5': 8, '10': 'ndi'},
  ],
};

/// Descriptor for `FoundCamera`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List foundCameraDescriptor = $convert.base64Decode(
    'CgtGb3VuZENhbWVyYRIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRISCgRuYW1lGAIgASgJUgRuYW'
    '1lEhAKA25kaRgDIAEoCFIDbmRp');

@$core.Deprecated('Use cameraStateDescriptor instead')
const CameraState$json = {
  '1': 'CameraState',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'width', '3': 2, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 3, '4': 1, '5': 13, '10': 'height'},
    {'1': 'fps', '3': 4, '4': 1, '5': 1, '10': 'fps'},
  ],
};

/// Descriptor for `CameraState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cameraStateDescriptor = $convert.base64Decode(
    'CgtDYW1lcmFTdGF0ZRIOCgJpZBgBIAEoCVICaWQSFAoFd2lkdGgYAiABKA1SBXdpZHRoEhYKBm'
    'hlaWdodBgDIAEoDVIGaGVpZ2h0EhAKA2ZwcxgEIAEoAVIDZnBz');

@$core.Deprecated('Use updateSettingsDescriptor instead')
const UpdateSettings$json = {
  '1': 'UpdateSettings',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'channel', '3': 3, '4': 1, '5': 9, '10': 'channel'},
  ],
  '9': [
    {'1': 2, '2': 3},
  ],
  '10': ['token'],
};

/// Descriptor for `UpdateSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateSettingsDescriptor = $convert.base64Decode(
    'Cg5VcGRhdGVTZXR0aW5ncxIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRIYCgdjaGFubmVsGAMgAS'
    'gJUgdjaGFubmVsSgQIAhADUgV0b2tlbg==');

@$core.Deprecated('Use autoSettingsDescriptor instead')
const AutoSettings$json = {
  '1': 'AutoSettings',
  '2': [
    {'1': 'on', '3': 1, '4': 1, '5': 8, '10': 'on'},
    {
      '1': 'choices',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.KindChoice',
      '10': 'choices'
    },
  ],
};

/// Descriptor for `AutoSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List autoSettingsDescriptor = $convert.base64Decode(
    'CgxBdXRvU2V0dGluZ3MSDgoCb24YASABKAhSAm9uEjgKB2Nob2ljZXMYAiADKAsyHi5teXByZX'
    'NlbnRlci5hcGkudjEuS2luZENob2ljZVIHY2hvaWNlcw==');

@$core.Deprecated('Use kindChoiceDescriptor instead')
const KindChoice$json = {
  '1': 'KindChoice',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ContentKind',
      '10': 'kind'
    },
    {'1': 'screen_id', '3': 2, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `KindChoice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List kindChoiceDescriptor = $convert.base64Decode(
    'CgpLaW5kQ2hvaWNlEjMKBGtpbmQYASABKA4yHy5teXByZXNlbnRlci5hcGkudjEuQ29udGVudE'
    'tpbmRSBGtpbmQSGwoJc2NyZWVuX2lkGAIgASgJUghzY3JlZW5JZBISCgRuYW1lGAMgASgJUgRu'
    'YW1l');

@$core.Deprecated('Use operatorSettingsDescriptor instead')
const OperatorSettings$json = {
  '1': 'OperatorSettings',
  '2': [
    {'1': 'language', '3': 1, '4': 1, '5': 9, '10': 'language'},
    {'1': 'click_cues', '3': 2, '4': 1, '5': 8, '10': 'clickCues'},
    {'1': 'jump_letters', '3': 3, '4': 1, '5': 8, '10': 'jumpLetters'},
    {
      '1': 'ctrl_tab',
      '3': 4,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'ctrlTab',
      '17': true
    },
    {
      '1': 'text_percent',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'textPercent',
      '17': true
    },
    {
      '1': 'high_contrast',
      '3': 6,
      '4': 1,
      '5': 8,
      '9': 2,
      '10': 'highContrast',
      '17': true
    },
    {
      '1': 'reduce_motion',
      '3': 7,
      '4': 1,
      '5': 8,
      '9': 3,
      '10': 'reduceMotion',
      '17': true
    },
  ],
  '8': [
    {'1': '_ctrl_tab'},
    {'1': '_text_percent'},
    {'1': '_high_contrast'},
    {'1': '_reduce_motion'},
  ],
};

/// Descriptor for `OperatorSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List operatorSettingsDescriptor = $convert.base64Decode(
    'ChBPcGVyYXRvclNldHRpbmdzEhoKCGxhbmd1YWdlGAEgASgJUghsYW5ndWFnZRIdCgpjbGlja1'
    '9jdWVzGAIgASgIUgljbGlja0N1ZXMSIQoManVtcF9sZXR0ZXJzGAMgASgIUgtqdW1wTGV0dGVy'
    'cxIeCghjdHJsX3RhYhgEIAEoCEgAUgdjdHJsVGFiiAEBEiYKDHRleHRfcGVyY2VudBgFIAEoDU'
    'gBUgt0ZXh0UGVyY2VudIgBARIoCg1oaWdoX2NvbnRyYXN0GAYgASgISAJSDGhpZ2hDb250cmFz'
    'dIgBARIoCg1yZWR1Y2VfbW90aW9uGAcgASgISANSDHJlZHVjZU1vdGlvbogBAUILCglfY3RybF'
    '90YWJCDwoNX3RleHRfcGVyY2VudEIQCg5faGlnaF9jb250cmFzdEIQCg5fcmVkdWNlX21vdGlv'
    'bg==');

@$core.Deprecated('Use studioSettingsDescriptor instead')
const StudioSettings$json = {
  '1': 'StudioSettings',
  '2': [
    {'1': 'obs_host', '3': 1, '4': 1, '5': 9, '10': 'obsHost'},
    {'1': 'obs_port', '3': 2, '4': 1, '5': 13, '10': 'obsPort'},
    {'1': 'vmix_url', '3': 3, '4': 1, '5': 9, '10': 'vmixUrl'},
  ],
};

/// Descriptor for `StudioSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List studioSettingsDescriptor = $convert.base64Decode(
    'Cg5TdHVkaW9TZXR0aW5ncxIZCghvYnNfaG9zdBgBIAEoCVIHb2JzSG9zdBIZCghvYnNfcG9ydB'
    'gCIAEoDVIHb2JzUG9ydBIZCgh2bWl4X3VybBgDIAEoCVIHdm1peFVybA==');

@$core.Deprecated('Use outputScreenDescriptor instead')
const OutputScreen$json = {
  '1': 'OutputScreen',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'stage', '3': 3, '4': 1, '5': 8, '10': 'stage'},
    {'1': 'output', '3': 4, '4': 1, '5': 9, '10': 'output'},
    {'1': 'width', '3': 5, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 6, '4': 1, '5': 13, '10': 'height'},
    {'1': 'fps', '3': 7, '4': 1, '5': 1, '10': 'fps'},
    {
      '1': 'premultiplied_alpha',
      '3': 8,
      '4': 1,
      '5': 8,
      '10': 'premultipliedAlpha'
    },
    {'1': 'alpha', '3': 9, '4': 1, '5': 8, '10': 'alpha'},
    {'1': 'stage_layout', '3': 10, '4': 1, '5': 9, '10': 'stageLayout'},
    {
      '1': 'key',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.KeyColor',
      '10': 'key'
    },
  ],
};

/// Descriptor for `OutputScreen`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List outputScreenDescriptor = $convert.base64Decode(
    'CgxPdXRwdXRTY3JlZW4SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSFAoFc3'
    'RhZ2UYAyABKAhSBXN0YWdlEhYKBm91dHB1dBgEIAEoCVIGb3V0cHV0EhQKBXdpZHRoGAUgASgN'
    'UgV3aWR0aBIWCgZoZWlnaHQYBiABKA1SBmhlaWdodBIQCgNmcHMYByABKAFSA2ZwcxIvChNwcm'
    'VtdWx0aXBsaWVkX2FscGhhGAggASgIUhJwcmVtdWx0aXBsaWVkQWxwaGESFAoFYWxwaGEYCSAB'
    'KAhSBWFscGhhEiEKDHN0YWdlX2xheW91dBgKIAEoCVILc3RhZ2VMYXlvdXQSLgoDa2V5GAsgAS'
    'gOMhwubXlwcmVzZW50ZXIuYXBpLnYxLktleUNvbG9yUgNrZXk=');

@$core.Deprecated('Use apiSettingsDescriptor instead')
const ApiSettings$json = {
  '1': 'ApiSettings',
  '2': [
    {'1': 'listen', '3': 1, '4': 1, '5': 9, '10': 'listen'},
    {'1': 'token', '3': 2, '4': 1, '5': 9, '10': 'token'},
  ],
};

/// Descriptor for `ApiSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List apiSettingsDescriptor = $convert.base64Decode(
    'CgtBcGlTZXR0aW5ncxIWCgZsaXN0ZW4YASABKAlSBmxpc3RlbhIUCgV0b2tlbhgCIAEoCVIFdG'
    '9rZW4=');

@$core.Deprecated('Use audioSettingsDescriptor instead')
const AudioSettings$json = {
  '1': 'AudioSettings',
  '2': [
    {'1': 'output', '3': 1, '4': 1, '5': 9, '10': 'output'},
    {'1': 'channels', '3': 2, '4': 3, '5': 13, '10': 'channels'},
    {'1': 'delay_ms', '3': 3, '4': 1, '5': 1, '10': 'delayMs'},
    {'1': 'gain_db', '3': 4, '4': 1, '5': 2, '10': 'gainDb'},
    {'1': 'ndi', '3': 5, '4': 1, '5': 8, '10': 'ndi'},
  ],
};

/// Descriptor for `AudioSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioSettingsDescriptor = $convert.base64Decode(
    'Cg1BdWRpb1NldHRpbmdzEhYKBm91dHB1dBgBIAEoCVIGb3V0cHV0EhoKCGNoYW5uZWxzGAIgAy'
    'gNUghjaGFubmVscxIZCghkZWxheV9tcxgDIAEoAVIHZGVsYXlNcxIXCgdnYWluX2RiGAQgASgC'
    'UgZnYWluRGISEAoDbmRpGAUgASgIUgNuZGk=');

@$core.Deprecated('Use backupSettingsDescriptor instead')
const BackupSettings$json = {
  '1': 'BackupSettings',
  '2': [
    {'1': 'dir', '3': 1, '4': 1, '5': 9, '10': 'dir'},
    {'1': 'keep', '3': 2, '4': 1, '5': 13, '10': 'keep'},
  ],
};

/// Descriptor for `BackupSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backupSettingsDescriptor = $convert.base64Decode(
    'Cg5CYWNrdXBTZXR0aW5ncxIQCgNkaXIYASABKAlSA2RpchISCgRrZWVwGAIgASgNUgRrZWVw');

@$core.Deprecated('Use audioDeviceInfoDescriptor instead')
const AudioDeviceInfo$json = {
  '1': 'AudioDeviceInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'channels', '3': 3, '4': 1, '5': 13, '10': 'channels'},
    {'1': 'rate', '3': 4, '4': 1, '5': 13, '10': 'rate'},
    {'1': 'is_default', '3': 5, '4': 1, '5': 8, '10': 'isDefault'},
  ],
};

/// Descriptor for `AudioDeviceInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioDeviceInfoDescriptor = $convert.base64Decode(
    'Cg9BdWRpb0RldmljZUluZm8SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGg'
    'oIY2hhbm5lbHMYAyABKA1SCGNoYW5uZWxzEhIKBHJhdGUYBCABKA1SBHJhdGUSHQoKaXNfZGVm'
    'YXVsdBgFIAEoCFIJaXNEZWZhdWx0');

@$core.Deprecated('Use sdiCardDescriptor instead')
const SdiCard$json = {
  '1': 'SdiCard',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'key_and_fill', '3': 3, '4': 1, '5': 8, '10': 'keyAndFill'},
  ],
};

/// Descriptor for `SdiCard`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sdiCardDescriptor = $convert.base64Decode(
    'CgdTZGlDYXJkEg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEiAKDGtleV9hbm'
    'RfZmlsbBgDIAEoCFIKa2V5QW5kRmlsbA==');

@$core.Deprecated('Use displayInfoDescriptor instead')
const DisplayInfo$json = {
  '1': 'DisplayInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'device', '3': 3, '4': 1, '5': 9, '10': 'device'},
    {'1': 'x', '3': 4, '4': 1, '5': 5, '10': 'x'},
    {'1': 'y', '3': 5, '4': 1, '5': 5, '10': 'y'},
    {'1': 'width', '3': 6, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 7, '4': 1, '5': 13, '10': 'height'},
    {'1': 'primary', '3': 8, '4': 1, '5': 8, '10': 'primary'},
  ],
};

/// Descriptor for `DisplayInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List displayInfoDescriptor = $convert.base64Decode(
    'CgtEaXNwbGF5SW5mbxIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIWCgZkZX'
    'ZpY2UYAyABKAlSBmRldmljZRIMCgF4GAQgASgFUgF4EgwKAXkYBSABKAVSAXkSFAoFd2lkdGgY'
    'BiABKA1SBXdpZHRoEhYKBmhlaWdodBgHIAEoDVIGaGVpZ2h0EhgKB3ByaW1hcnkYCCABKAhSB3'
    'ByaW1hcnk=');

@$core.Deprecated('Use doneDescriptor instead')
const Done$json = {
  '1': 'Done',
  '2': [
    {'1': 'revision', '3': 1, '4': 1, '5': 4, '10': 'revision'},
    {'1': 'id', '3': 2, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'live_frame',
      '3': 3,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'liveFrame',
      '17': true
    },
  ],
  '8': [
    {'1': '_live_frame'},
  ],
};

/// Descriptor for `Done`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List doneDescriptor = $convert.base64Decode(
    'CgREb25lEhoKCHJldmlzaW9uGAEgASgEUghyZXZpc2lvbhIOCgJpZBgCIAEoCVICaWQSIgoKbG'
    'l2ZV9mcmFtZRgDIAEoBEgAUglsaXZlRnJhbWWIAQFCDQoLX2xpdmVfZnJhbWU=');

@$core.Deprecated('Use errorDescriptor instead')
const Error$json = {
  '1': 'Error',
  '2': [
    {
      '1': 'code',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ErrorCode',
      '10': 'code'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'current_revision', '3': 3, '4': 1, '5': 4, '10': 'currentRevision'},
    {
      '1': 'meaning_changes',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MeaningChange',
      '10': 'meaningChanges'
    },
  ],
};

/// Descriptor for `Error`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List errorDescriptor = $convert.base64Decode(
    'CgVFcnJvchIxCgRjb2RlGAEgASgOMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkVycm9yQ29kZVIEY2'
    '9kZRIYCgdtZXNzYWdlGAIgASgJUgdtZXNzYWdlEikKEGN1cnJlbnRfcmV2aXNpb24YAyABKARS'
    'D2N1cnJlbnRSZXZpc2lvbhJKCg9tZWFuaW5nX2NoYW5nZXMYBCADKAsyIS5teXByZXNlbnRlci'
    '5hcGkudjEuTWVhbmluZ0NoYW5nZVIObWVhbmluZ0NoYW5nZXM=');

@$core.Deprecated('Use meaningChangeDescriptor instead')
const MeaningChange$json = {
  '1': 'MeaningChange',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'element', '3': 2, '4': 1, '5': 13, '10': 'element'},
    {'1': 'before', '3': 3, '4': 1, '5': 9, '10': 'before'},
    {'1': 'after', '3': 4, '4': 1, '5': 9, '10': 'after'},
  ],
};

/// Descriptor for `MeaningChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List meaningChangeDescriptor = $convert.base64Decode(
    'Cg1NZWFuaW5nQ2hhbmdlEhkKCHNsaWRlX2lkGAEgASgJUgdzbGlkZUlkEhgKB2VsZW1lbnQYAi'
    'ABKA1SB2VsZW1lbnQSFgoGYmVmb3JlGAMgASgJUgZiZWZvcmUSFAoFYWZ0ZXIYBCABKAlSBWFm'
    'dGVy');

@$core.Deprecated('Use eventDescriptor instead')
const Event$json = {
  '1': 'Event',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
    {
      '1': 'presentation_changed',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationChanged',
      '9': 0,
      '10': 'presentationChanged'
    },
    {
      '1': 'presentation_removed',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationRemoved',
      '9': 0,
      '10': 'presentationRemoved'
    },
    {
      '1': 'playlist_changed',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistChanged',
      '9': 0,
      '10': 'playlistChanged'
    },
    {
      '1': 'look_renamed',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LookRenamed',
      '9': 0,
      '10': 'lookRenamed'
    },
    {
      '1': 'stage_layout_renamed',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutRenamed',
      '9': 0,
      '10': 'stageLayoutRenamed'
    },
    {
      '1': 'live',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveEvent',
      '9': 0,
      '10': 'live'
    },
    {
      '1': 'health',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.HealthReport',
      '9': 0,
      '10': 'health'
    },
    {
      '1': 'template_changed',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TemplateChanged',
      '9': 0,
      '10': 'templateChanged'
    },
    {
      '1': 'rundown_changed',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RundownChanged',
      '9': 0,
      '10': 'rundownChanged'
    },
    {
      '1': 'display_configuration_changed',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'displayConfigurationChanged'
    },
    {
      '1': 'media_shelf_changed',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'mediaShelfChanged'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Event`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventDescriptor = $convert.base64Decode(
    'CgVFdmVudBIQCgNzZXEYASABKARSA3NlcRJcChRwcmVzZW50YXRpb25fY2hhbmdlZBgCIAEoCz'
    'InLm15cHJlc2VudGVyLmFwaS52MS5QcmVzZW50YXRpb25DaGFuZ2VkSABSE3ByZXNlbnRhdGlv'
    'bkNoYW5nZWQSXAoUcHJlc2VudGF0aW9uX3JlbW92ZWQYAyABKAsyJy5teXByZXNlbnRlci5hcG'
    'kudjEuUHJlc2VudGF0aW9uUmVtb3ZlZEgAUhNwcmVzZW50YXRpb25SZW1vdmVkElAKEHBsYXls'
    'aXN0X2NoYW5nZWQYBCABKAsyIy5teXByZXNlbnRlci5hcGkudjEuUGxheWxpc3RDaGFuZ2VkSA'
    'BSD3BsYXlsaXN0Q2hhbmdlZBJECgxsb29rX3JlbmFtZWQYBSABKAsyHy5teXByZXNlbnRlci5h'
    'cGkudjEuTG9va1JlbmFtZWRIAFILbG9va1JlbmFtZWQSWgoUc3RhZ2VfbGF5b3V0X3JlbmFtZW'
    'QYBiABKAsyJi5teXByZXNlbnRlci5hcGkudjEuU3RhZ2VMYXlvdXRSZW5hbWVkSABSEnN0YWdl'
    'TGF5b3V0UmVuYW1lZBIzCgRsaXZlGAogASgLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLkxpdmVFdm'
    'VudEgAUgRsaXZlEjoKBmhlYWx0aBgLIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5IZWFsdGhS'
    'ZXBvcnRIAFIGaGVhbHRoElAKEHRlbXBsYXRlX2NoYW5nZWQYDCABKAsyIy5teXByZXNlbnRlci'
    '5hcGkudjEuVGVtcGxhdGVDaGFuZ2VkSABSD3RlbXBsYXRlQ2hhbmdlZBJNCg9ydW5kb3duX2No'
    'YW5nZWQYDSABKAsyIi5teXByZXNlbnRlci5hcGkudjEuUnVuZG93bkNoYW5nZWRIAFIOcnVuZG'
    '93bkNoYW5nZWQSXwodZGlzcGxheV9jb25maWd1cmF0aW9uX2NoYW5nZWQYDiABKAsyGS5teXBy'
    'ZXNlbnRlci5hcGkudjEuRW1wdHlIAFIbZGlzcGxheUNvbmZpZ3VyYXRpb25DaGFuZ2VkEksKE2'
    '1lZGlhX3NoZWxmX2NoYW5nZWQYDyABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdHlIAFIR'
    'bWVkaWFTaGVsZkNoYW5nZWRCBgoEa2luZA==');

@$core.Deprecated('Use identifyDisplaysDescriptor instead')
const IdentifyDisplays$json = {
  '1': 'IdentifyDisplays',
};

/// Descriptor for `IdentifyDisplays`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List identifyDisplaysDescriptor =
    $convert.base64Decode('ChBJZGVudGlmeURpc3BsYXlz');

@$core.Deprecated('Use importProPresenterDescriptor instead')
const ImportProPresenter$json = {
  '1': 'ImportProPresenter',
  '2': [
    {'1': 'folder', '3': 1, '4': 1, '5': 9, '10': 'folder'},
  ],
};

/// Descriptor for `ImportProPresenter`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importProPresenterDescriptor =
    $convert.base64Decode(
        'ChJJbXBvcnRQcm9QcmVzZW50ZXISFgoGZm9sZGVyGAEgASgJUgZmb2xkZXI=');

@$core.Deprecated('Use importReportDescriptor instead')
const ImportReport$json = {
  '1': 'ImportReport',
  '2': [
    {'1': 'presentations', '3': 1, '4': 1, '5': 13, '10': 'presentations'},
    {'1': 'skipped', '3': 2, '4': 1, '5': 13, '10': 'skipped'},
    {'1': 'already', '3': 3, '4': 1, '5': 13, '10': 'already'},
    {'1': 'unread', '3': 4, '4': 3, '5': 9, '10': 'unread'},
    {
      '1': 'sources',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongSource',
      '10': 'sources'
    },
  ],
};

/// Descriptor for `ImportReport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importReportDescriptor = $convert.base64Decode(
    'CgxJbXBvcnRSZXBvcnQSJAoNcHJlc2VudGF0aW9ucxgBIAEoDVINcHJlc2VudGF0aW9ucxIYCg'
    'dza2lwcGVkGAIgASgNUgdza2lwcGVkEhgKB2FscmVhZHkYAyABKA1SB2FscmVhZHkSFgoGdW5y'
    'ZWFkGAQgAygJUgZ1bnJlYWQSOAoHc291cmNlcxgFIAMoCzIeLm15cHJlc2VudGVyLmFwaS52MS'
    '5Tb25nU291cmNlUgdzb3VyY2Vz');

@$core.Deprecated('Use songSourceDescriptor instead')
const SongSource$json = {
  '1': 'SongSource',
  '2': [
    {'1': 'program', '3': 1, '4': 1, '5': 9, '10': 'program'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
    {'1': 'songs', '3': 3, '4': 1, '5': 13, '10': 'songs'},
    {'1': 'titles', '3': 4, '4': 3, '5': 9, '10': 'titles'},
  ],
};

/// Descriptor for `SongSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songSourceDescriptor = $convert.base64Decode(
    'CgpTb25nU291cmNlEhgKB3Byb2dyYW0YASABKAlSB3Byb2dyYW0SEgoEcGF0aBgCIAEoCVIEcG'
    'F0aBIUCgVzb25ncxgDIAEoDVIFc29uZ3MSFgoGdGl0bGVzGAQgAygJUgZ0aXRsZXM=');

@$core.Deprecated('Use importSongsDescriptor instead')
const ImportSongs$json = {
  '1': 'ImportSongs',
  '2': [
    {'1': 'paths', '3': 1, '4': 3, '5': 9, '10': 'paths'},
  ],
};

/// Descriptor for `ImportSongs`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importSongsDescriptor =
    $convert.base64Decode('CgtJbXBvcnRTb25ncxIUCgVwYXRocxgBIAMoCVIFcGF0aHM=');

@$core.Deprecated('Use importBibleDescriptor instead')
const ImportBible$json = {
  '1': 'ImportBible',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'info',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BibleInfo',
      '10': 'info'
    },
    {'1': 'remove', '3': 3, '4': 1, '5': 9, '10': 'remove'},
    {'1': 'download', '3': 4, '4': 1, '5': 9, '10': 'download'},
  ],
};

/// Descriptor for `ImportBible`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importBibleDescriptor = $convert.base64Decode(
    'CgtJbXBvcnRCaWJsZRISCgRwYXRoGAEgASgJUgRwYXRoEjEKBGluZm8YAiABKAsyHS5teXByZX'
    'NlbnRlci5hcGkudjEuQmlibGVJbmZvUgRpbmZvEhYKBnJlbW92ZRgDIAEoCVIGcmVtb3ZlEhoK'
    'CGRvd25sb2FkGAQgASgJUghkb3dubG9hZA==');

@$core.Deprecated('Use getLooksDescriptor instead')
const GetLooks$json = {
  '1': 'GetLooks',
};

/// Descriptor for `GetLooks`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getLooksDescriptor =
    $convert.base64Decode('CghHZXRMb29rcw==');

@$core.Deprecated('Use lookListDescriptor instead')
const LookList$json = {
  '1': 'LookList',
  '2': [
    {
      '1': 'looks',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LookInfo',
      '10': 'looks'
    },
    {
      '1': 'backgrounds',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BackgroundChoice',
      '10': 'backgrounds'
    },
    {
      '1': 'stage_layouts',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutInfo',
      '10': 'stageLayouts'
    },
    {
      '1': 'effective_auto',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AutoSettings',
      '10': 'effectiveAuto'
    },
    {
      '1': 'stage_start',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutAction',
      '10': 'stageStart'
    },
  ],
};

/// Descriptor for `LookList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lookListDescriptor = $convert.base64Decode(
    'CghMb29rTGlzdBIyCgVsb29rcxgBIAMoCzIcLm15cHJlc2VudGVyLmFwaS52MS5Mb29rSW5mb1'
    'IFbG9va3MSRgoLYmFja2dyb3VuZHMYAiADKAsyJC5teXByZXNlbnRlci5hcGkudjEuQmFja2dy'
    'b3VuZENob2ljZVILYmFja2dyb3VuZHMSSAoNc3RhZ2VfbGF5b3V0cxgDIAMoCzIjLm15cHJlc2'
    'VudGVyLmFwaS52MS5TdGFnZUxheW91dEluZm9SDHN0YWdlTGF5b3V0cxJHCg5lZmZlY3RpdmVf'
    'YXV0bxgEIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5BdXRvU2V0dGluZ3NSDWVmZmVjdGl2ZU'
    'F1dG8SRgoLc3RhZ2Vfc3RhcnQYBSADKAsyJS5teXByZXNlbnRlci5hcGkudjEuU3RhZ2VMYXlv'
    'dXRBY3Rpb25SCnN0YWdlU3RhcnQ=');

@$core.Deprecated('Use backgroundChoiceDescriptor instead')
const BackgroundChoice$json = {
  '1': 'BackgroundChoice',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'recipe', '3': 3, '4': 1, '5': 9, '10': 'recipe'},
  ],
};

/// Descriptor for `BackgroundChoice`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backgroundChoiceDescriptor = $convert.base64Decode(
    'ChBCYWNrZ3JvdW5kQ2hvaWNlEhIKBHBhdGgYASABKAlSBHBhdGgSEgoEbmFtZRgCIAEoCVIEbm'
    'FtZRIWCgZyZWNpcGUYAyABKAlSBnJlY2lwZQ==');

@$core.Deprecated('Use editBackgroundDescriptor instead')
const EditBackground$json = {
  '1': 'EditBackground',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'recipe', '3': 3, '4': 1, '5': 9, '10': 'recipe'},
    {'1': 'delete', '3': 4, '4': 1, '5': 8, '10': 'delete'},
  ],
};

/// Descriptor for `EditBackground`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editBackgroundDescriptor = $convert.base64Decode(
    'Cg5FZGl0QmFja2dyb3VuZBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIWCg'
    'ZyZWNpcGUYAyABKAlSBnJlY2lwZRIWCgZkZWxldGUYBCABKAhSBmRlbGV0ZQ==');

@$core.Deprecated('Use renderBackgroundDescriptor instead')
const RenderBackground$json = {
  '1': 'RenderBackground',
  '2': [
    {'1': 'session', '3': 1, '4': 1, '5': 9, '10': 'session'},
    {'1': 'recipe', '3': 2, '4': 1, '5': 9, '10': 'recipe'},
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
    {'1': 'width', '3': 4, '4': 1, '5': 13, '10': 'width'},
    {'1': 'words', '3': 5, '4': 1, '5': 9, '10': 'words'},
    {'1': 'part', '3': 6, '4': 1, '5': 13, '10': 'part'},
    {'1': 'paused', '3': 7, '4': 1, '5': 8, '10': 'paused'},
    {
      '1': 'card',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RenderOutput',
      '10': 'card'
    },
  ],
};

/// Descriptor for `RenderBackground`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renderBackgroundDescriptor = $convert.base64Decode(
    'ChBSZW5kZXJCYWNrZ3JvdW5kEhgKB3Nlc3Npb24YASABKAlSB3Nlc3Npb24SFgoGcmVjaXBlGA'
    'IgASgJUgZyZWNpcGUSEgoEcGF0aBgDIAEoCVIEcGF0aBIUCgV3aWR0aBgEIAEoDVIFd2lkdGgS'
    'FAoFd29yZHMYBSABKAlSBXdvcmRzEhIKBHBhcnQYBiABKA1SBHBhcnQSFgoGcGF1c2VkGAcgAS'
    'gIUgZwYXVzZWQSNAoEY2FyZBgIIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5SZW5kZXJPdXRw'
    'dXRSBGNhcmQ=');

@$core.Deprecated('Use backgroundPictureDescriptor instead')
const BackgroundPicture$json = {
  '1': 'BackgroundPicture',
  '2': [
    {'1': 'jpeg', '3': 1, '4': 1, '5': 12, '10': 'jpeg'},
    {'1': 'pending', '3': 2, '4': 1, '5': 8, '10': 'pending'},
    {'1': 'on_air', '3': 3, '4': 1, '5': 8, '10': 'onAir'},
    {'1': 'hard_to_read', '3': 4, '4': 1, '5': 8, '10': 'hardToRead'},
  ],
};

/// Descriptor for `BackgroundPicture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backgroundPictureDescriptor = $convert.base64Decode(
    'ChFCYWNrZ3JvdW5kUGljdHVyZRISCgRqcGVnGAEgASgMUgRqcGVnEhgKB3BlbmRpbmcYAiABKA'
    'hSB3BlbmRpbmcSFQoGb25fYWlyGAMgASgIUgVvbkFpchIgCgxoYXJkX3RvX3JlYWQYBCABKAhS'
    'CmhhcmRUb1JlYWQ=');

@$core.Deprecated('Use lookInfoDescriptor instead')
const LookInfo$json = {
  '1': 'LookInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'screens',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.ScreenLookInfo',
      '10': 'screens'
    },
    {
      '1': 'text_backdrop',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextBackdrop',
      '10': 'textBackdrop'
    },
    {
      '1': 'entrance',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Entrance',
      '10': 'entrance'
    },
    {'1': 'background', '3': 6, '4': 1, '5': 9, '10': 'background'},
    {'1': 'archived', '3': 7, '4': 1, '5': 8, '10': 'archived'},
    {
      '1': 'entrance_duration_ms',
      '3': 8,
      '4': 1,
      '5': 13,
      '10': 'entranceDurationMs'
    },
    {
      '1': 'reveal_direction',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.RevealDirection',
      '10': 'revealDirection'
    },
    {
      '1': 'after_motion',
      '3': 10,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.AfterMotion',
      '10': 'afterMotion'
    },
    {
      '1': 'motion_amount',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.MotionAmount',
      '10': 'motionAmount'
    },
    {'1': 'lyric_default', '3': 12, '4': 1, '5': 8, '10': 'lyricDefault'},
    {
      '1': 'poster_dissolve',
      '3': 13,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'posterDissolve',
      '17': true
    },
    {
      '1': 'directions',
      '3': 15,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongDirection',
      '10': 'directions'
    },
    {
      '1': 'around_opacity',
      '3': 16,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'aroundOpacity',
      '17': true
    },
    {
      '1': 'slide_motions',
      '3': 14,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideMotion',
      '10': 'slideMotions'
    },
  ],
  '8': [
    {'1': '_poster_dissolve'},
    {'1': '_around_opacity'},
  ],
};

/// Descriptor for `LookInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lookInfoDescriptor = $convert.base64Decode(
    'CghMb29rSW5mbxIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRI8CgdzY3JlZW'
    '5zGAMgAygLMiIubXlwcmVzZW50ZXIuYXBpLnYxLlNjcmVlbkxvb2tJbmZvUgdzY3JlZW5zEkUK'
    'DXRleHRfYmFja2Ryb3AYBCABKA4yIC5teXByZXNlbnRlci5hcGkudjEuVGV4dEJhY2tkcm9wUg'
    'x0ZXh0QmFja2Ryb3ASOAoIZW50cmFuY2UYBSABKA4yHC5teXByZXNlbnRlci5hcGkudjEuRW50'
    'cmFuY2VSCGVudHJhbmNlEh4KCmJhY2tncm91bmQYBiABKAlSCmJhY2tncm91bmQSGgoIYXJjaG'
    'l2ZWQYByABKAhSCGFyY2hpdmVkEjAKFGVudHJhbmNlX2R1cmF0aW9uX21zGAggASgNUhJlbnRy'
    'YW5jZUR1cmF0aW9uTXMSTgoQcmV2ZWFsX2RpcmVjdGlvbhgJIAEoDjIjLm15cHJlc2VudGVyLm'
    'FwaS52MS5SZXZlYWxEaXJlY3Rpb25SD3JldmVhbERpcmVjdGlvbhJCCgxhZnRlcl9tb3Rpb24Y'
    'CiABKA4yHy5teXByZXNlbnRlci5hcGkudjEuQWZ0ZXJNb3Rpb25SC2FmdGVyTW90aW9uEkUKDW'
    '1vdGlvbl9hbW91bnQYCyABKA4yIC5teXByZXNlbnRlci5hcGkudjEuTW90aW9uQW1vdW50Ugxt'
    'b3Rpb25BbW91bnQSIwoNbHlyaWNfZGVmYXVsdBgMIAEoCFIMbHlyaWNEZWZhdWx0EiwKD3Bvc3'
    'Rlcl9kaXNzb2x2ZRgNIAEoCEgAUg5wb3N0ZXJEaXNzb2x2ZYgBARJBCgpkaXJlY3Rpb25zGA8g'
    'AygLMiEubXlwcmVzZW50ZXIuYXBpLnYxLlNvbmdEaXJlY3Rpb25SCmRpcmVjdGlvbnMSKgoOYX'
    'JvdW5kX29wYWNpdHkYECABKA1IAVINYXJvdW5kT3BhY2l0eYgBARJECg1zbGlkZV9tb3Rpb25z'
    'GA4gAygLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLlNsaWRlTW90aW9uUgxzbGlkZU1vdGlvbnNCEg'
    'oQX3Bvc3Rlcl9kaXNzb2x2ZUIRCg9fYXJvdW5kX29wYWNpdHk=');

@$core.Deprecated('Use songDirectionDescriptor instead')
const SongDirection$json = {
  '1': 'SongDirection',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'slide_id', '3': 2, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'occurrence', '3': 3, '4': 1, '5': 13, '10': 'occurrence'},
    {'1': 'profile', '3': 4, '4': 1, '5': 13, '10': 'profile'},
    {'1': 'scene', '3': 5, '4': 1, '5': 9, '10': 'scene'},
    {'1': 'phrase', '3': 6, '4': 1, '5': 9, '10': 'phrase'},
    {
      '1': 'accent',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'accent',
      '17': true
    },
    {
      '1': 'continuity',
      '3': 8,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'continuity',
      '17': true
    },
    {
      '1': 'motion',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextMotion',
      '10': 'motion'
    },
  ],
  '8': [
    {'1': '_accent'},
    {'1': '_continuity'},
  ],
};

/// Descriptor for `SongDirection`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songDirectionDescriptor = $convert.base64Decode(
    'Cg1Tb25nRGlyZWN0aW9uEhsKCXNjcmVlbl9pZBgBIAEoCVIIc2NyZWVuSWQSGQoIc2xpZGVfaW'
    'QYAiABKAlSB3NsaWRlSWQSHgoKb2NjdXJyZW5jZRgDIAEoDVIKb2NjdXJyZW5jZRIYCgdwcm9m'
    'aWxlGAQgASgNUgdwcm9maWxlEhQKBXNjZW5lGAUgASgJUgVzY2VuZRIWCgZwaHJhc2UYBiABKA'
    'lSBnBocmFzZRIbCgZhY2NlbnQYByABKA1IAFIGYWNjZW50iAEBEiMKCmNvbnRpbnVpdHkYCCAB'
    'KA1IAVIKY29udGludWl0eYgBARI2CgZtb3Rpb24YCSABKAsyHi5teXByZXNlbnRlci5hcGkudj'
    'EuVGV4dE1vdGlvblIGbW90aW9uQgkKB19hY2NlbnRCDQoLX2NvbnRpbnVpdHk=');

@$core.Deprecated('Use slideMotionDescriptor instead')
const SlideMotion$json = {
  '1': 'SlideMotion',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'screen_id', '3': 2, '4': 1, '5': 9, '10': 'screenId'},
    {
      '1': 'motion',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextMotion',
      '10': 'motion'
    },
  ],
};

/// Descriptor for `SlideMotion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideMotionDescriptor = $convert.base64Decode(
    'CgtTbGlkZU1vdGlvbhIZCghzbGlkZV9pZBgBIAEoCVIHc2xpZGVJZBIbCglzY3JlZW5faWQYAi'
    'ABKAlSCHNjcmVlbklkEjYKBm1vdGlvbhgDIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5UZXh0'
    'TW90aW9uUgZtb3Rpb24=');

@$core.Deprecated('Use screenLookInfoDescriptor instead')
const ScreenLookInfo$json = {
  '1': 'ScreenLookInfo',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'foreground', '3': 2, '4': 1, '5': 8, '10': 'foreground'},
    {'1': 'background', '3': 3, '4': 1, '5': 8, '10': 'background'},
    {'1': 'props', '3': 4, '4': 1, '5': 8, '10': 'props'},
    {'1': 'messages', '3': 5, '4': 1, '5': 8, '10': 'messages'},
    {'1': 'announcements', '3': 6, '4': 1, '5': 8, '10': 'announcements'},
    {'1': 'live_video', '3': 7, '4': 1, '5': 8, '10': 'liveVideo'},
    {'1': 'themed', '3': 8, '4': 1, '5': 8, '10': 'themed'},
    {
      '1': 'template',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'template'
    },
    {
      '1': 'band',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Band',
      '10': 'band'
    },
    {
      '1': 'design',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ScreenDesign',
      '10': 'design'
    },
  ],
};

/// Descriptor for `ScreenLookInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List screenLookInfoDescriptor = $convert.base64Decode(
    'Cg5TY3JlZW5Mb29rSW5mbxIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEh4KCmZvcmVncm'
    '91bmQYAiABKAhSCmZvcmVncm91bmQSHgoKYmFja2dyb3VuZBgDIAEoCFIKYmFja2dyb3VuZBIU'
    'CgVwcm9wcxgEIAEoCFIFcHJvcHMSGgoIbWVzc2FnZXMYBSABKAhSCG1lc3NhZ2VzEiQKDWFubm'
    '91bmNlbWVudHMYBiABKAhSDWFubm91bmNlbWVudHMSHQoKbGl2ZV92aWRlbxgHIAEoCFIJbGl2'
    'ZVZpZGVvEhYKBnRoZW1lZBgIIAEoCFIGdGhlbWVkEjUKCHRlbXBsYXRlGAkgASgLMhkubXlwcm'
    'VzZW50ZXIuYXBpLnYxLlNsaWRlUgh0ZW1wbGF0ZRIsCgRiYW5kGAogASgLMhgubXlwcmVzZW50'
    'ZXIuYXBpLnYxLkJhbmRSBGJhbmQSOAoGZGVzaWduGAsgASgLMiAubXlwcmVzZW50ZXIuYXBpLn'
    'YxLlNjcmVlbkRlc2lnblIGZGVzaWdu');

@$core.Deprecated('Use screenDesignDescriptor instead')
const ScreenDesign$json = {
  '1': 'ScreenDesign',
  '2': [
    {'1': 'picture_rect', '3': 1, '4': 3, '5': 2, '10': 'pictureRect'},
    {'1': 'background_color', '3': 2, '4': 3, '5': 2, '10': 'backgroundColor'},
    {'1': 'background_path', '3': 3, '4': 1, '5': 9, '10': 'backgroundPath'},
    {
      '1': 'text_backdrop',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextBackdrop',
      '9': 0,
      '10': 'textBackdrop',
      '17': true
    },
    {
      '1': 'layers',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LayerSettings',
      '10': 'layers'
    },
    {
      '1': 'picture_overlay',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'pictureOverlay'
    },
    {
      '1': 'picture_layers',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LayerSettings',
      '10': 'pictureLayers'
    },
    {'1': 'hide_segment_logo', '3': 8, '4': 1, '5': 8, '10': 'hideSegmentLogo'},
    {
      '1': 'hide_segment_countdown',
      '3': 9,
      '4': 1,
      '5': 8,
      '10': 'hideSegmentCountdown'
    },
    {
      '1': 'picture_fill',
      '3': 10,
      '4': 1,
      '5': 8,
      '9': 1,
      '10': 'pictureFill',
      '17': true
    },
    {
      '1': 'lyric_main',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricStyle',
      '10': 'lyricMain'
    },
    {
      '1': 'lyric_translation',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricStyle',
      '10': 'lyricTranslation'
    },
    {'1': 'safe_margins', '3': 13, '4': 3, '5': 2, '10': 'safeMargins'},
    {
      '1': 'minimum_text_percent',
      '3': 14,
      '4': 1,
      '5': 13,
      '10': 'minimumTextPercent'
    },
    {
      '1': 'motion',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextMotion',
      '10': 'motion'
    },
    {
      '1': 'translation_above',
      '3': 16,
      '4': 1,
      '5': 8,
      '10': 'translationAbove'
    },
  ],
  '8': [
    {'1': '_text_backdrop'},
    {'1': '_picture_fill'},
  ],
};

/// Descriptor for `ScreenDesign`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List screenDesignDescriptor = $convert.base64Decode(
    'CgxTY3JlZW5EZXNpZ24SIQoMcGljdHVyZV9yZWN0GAEgAygCUgtwaWN0dXJlUmVjdBIpChBiYW'
    'NrZ3JvdW5kX2NvbG9yGAIgAygCUg9iYWNrZ3JvdW5kQ29sb3ISJwoPYmFja2dyb3VuZF9wYXRo'
    'GAMgASgJUg5iYWNrZ3JvdW5kUGF0aBJKCg10ZXh0X2JhY2tkcm9wGAQgASgOMiAubXlwcmVzZW'
    '50ZXIuYXBpLnYxLlRleHRCYWNrZHJvcEgAUgx0ZXh0QmFja2Ryb3CIAQESOQoGbGF5ZXJzGAUg'
    'ASgLMiEubXlwcmVzZW50ZXIuYXBpLnYxLkxheWVyU2V0dGluZ3NSBmxheWVycxJCCg9waWN0dX'
    'JlX292ZXJsYXkYBiABKAsyGS5teXByZXNlbnRlci5hcGkudjEuU2xpZGVSDnBpY3R1cmVPdmVy'
    'bGF5EkgKDnBpY3R1cmVfbGF5ZXJzGAcgASgLMiEubXlwcmVzZW50ZXIuYXBpLnYxLkxheWVyU2'
    'V0dGluZ3NSDXBpY3R1cmVMYXllcnMSKgoRaGlkZV9zZWdtZW50X2xvZ28YCCABKAhSD2hpZGVT'
    'ZWdtZW50TG9nbxI0ChZoaWRlX3NlZ21lbnRfY291bnRkb3duGAkgASgIUhRoaWRlU2VnbWVudE'
    'NvdW50ZG93bhImCgxwaWN0dXJlX2ZpbGwYCiABKAhIAVILcGljdHVyZUZpbGyIAQESPQoKbHly'
    'aWNfbWFpbhgLIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5MeXJpY1N0eWxlUglseXJpY01haW'
    '4SSwoRbHlyaWNfdHJhbnNsYXRpb24YDCABKAsyHi5teXByZXNlbnRlci5hcGkudjEuTHlyaWNT'
    'dHlsZVIQbHlyaWNUcmFuc2xhdGlvbhIhCgxzYWZlX21hcmdpbnMYDSADKAJSC3NhZmVNYXJnaW'
    '5zEjAKFG1pbmltdW1fdGV4dF9wZXJjZW50GA4gASgNUhJtaW5pbXVtVGV4dFBlcmNlbnQSNgoG'
    'bW90aW9uGA8gASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlRleHRNb3Rpb25SBm1vdGlvbhIrCh'
    'F0cmFuc2xhdGlvbl9hYm92ZRgQIAEoCFIQdHJhbnNsYXRpb25BYm92ZUIQCg5fdGV4dF9iYWNr'
    'ZHJvcEIPCg1fcGljdHVyZV9maWxs');

@$core.Deprecated('Use textMotionDescriptor instead')
const TextMotion$json = {
  '1': 'TextMotion',
  '2': [
    {
      '1': 'entrance',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Entrance',
      '10': 'entrance'
    },
    {'1': 'duration_ms', '3': 2, '4': 1, '5': 13, '10': 'durationMs'},
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.RevealDirection',
      '10': 'direction'
    },
    {
      '1': 'after',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.AfterMotion',
      '10': 'after'
    },
    {
      '1': 'amount',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.MotionAmount',
      '10': 'amount'
    },
    {'1': 'adaptive', '3': 6, '4': 1, '5': 8, '10': 'adaptive'},
    {
      '1': 'around_opacity',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'aroundOpacity',
      '17': true
    },
  ],
  '8': [
    {'1': '_around_opacity'},
  ],
};

/// Descriptor for `TextMotion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List textMotionDescriptor = $convert.base64Decode(
    'CgpUZXh0TW90aW9uEjgKCGVudHJhbmNlGAEgASgOMhwubXlwcmVzZW50ZXIuYXBpLnYxLkVudH'
    'JhbmNlUghlbnRyYW5jZRIfCgtkdXJhdGlvbl9tcxgCIAEoDVIKZHVyYXRpb25NcxJBCglkaXJl'
    'Y3Rpb24YAyABKA4yIy5teXByZXNlbnRlci5hcGkudjEuUmV2ZWFsRGlyZWN0aW9uUglkaXJlY3'
    'Rpb24SNQoFYWZ0ZXIYBCABKA4yHy5teXByZXNlbnRlci5hcGkudjEuQWZ0ZXJNb3Rpb25SBWFm'
    'dGVyEjgKBmFtb3VudBgFIAEoDjIgLm15cHJlc2VudGVyLmFwaS52MS5Nb3Rpb25BbW91bnRSBm'
    'Ftb3VudBIaCghhZGFwdGl2ZRgGIAEoCFIIYWRhcHRpdmUSKgoOYXJvdW5kX29wYWNpdHkYByAB'
    'KA1IAFINYXJvdW5kT3BhY2l0eYgBAUIRCg9fYXJvdW5kX29wYWNpdHk=');

@$core.Deprecated('Use layerSettingsDescriptor instead')
const LayerSettings$json = {
  '1': 'LayerSettings',
  '2': [
    {'1': 'hidden', '3': 1, '4': 3, '5': 13, '10': 'hidden'},
    {'1': 'locked', '3': 2, '4': 3, '5': 13, '10': 'locked'},
  ],
};

/// Descriptor for `LayerSettings`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List layerSettingsDescriptor = $convert.base64Decode(
    'Cg1MYXllclNldHRpbmdzEhYKBmhpZGRlbhgBIAMoDVIGaGlkZGVuEhYKBmxvY2tlZBgCIAMoDV'
    'IGbG9ja2Vk');

@$core.Deprecated('Use bandDescriptor instead')
const Band$json = {
  '1': 'Band',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.BandKind',
      '10': 'kind'
    },
    {'1': 'color', '3': 2, '4': 3, '5': 2, '10': 'color'},
    {'1': 'radius', '3': 3, '4': 1, '5': 2, '10': 'radius'},
    {'1': 'padding', '3': 4, '4': 3, '5': 2, '10': 'padding'},
  ],
};

/// Descriptor for `Band`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List bandDescriptor = $convert.base64Decode(
    'CgRCYW5kEjAKBGtpbmQYASABKA4yHC5teXByZXNlbnRlci5hcGkudjEuQmFuZEtpbmRSBGtpbm'
    'QSFAoFY29sb3IYAiADKAJSBWNvbG9yEhYKBnJhZGl1cxgDIAEoAlIGcmFkaXVzEhgKB3BhZGRp'
    'bmcYBCADKAJSB3BhZGRpbmc=');

@$core.Deprecated('Use stageLayoutInfoDescriptor instead')
const StageLayoutInfo$json = {
  '1': 'StageLayoutInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'size', '3': 3, '4': 3, '5': 2, '10': 'size'},
    {'1': 'background', '3': 4, '4': 3, '5': 2, '10': 'background'},
    {
      '1': 'elements',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageElementInfo',
      '10': 'elements'
    },
    {
      '1': 'layers',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LayerSettings',
      '10': 'layers'
    },
    {
      '1': 'screens',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageVariant',
      '10': 'screens'
    },
    {
      '1': 'speaker_monitor',
      '3': 8,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'speakerMonitor',
      '17': true
    },
  ],
  '8': [
    {'1': '_speaker_monitor'},
  ],
};

/// Descriptor for `StageLayoutInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageLayoutInfoDescriptor = $convert.base64Decode(
    'Cg9TdGFnZUxheW91dEluZm8SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSEg'
    'oEc2l6ZRgDIAMoAlIEc2l6ZRIeCgpiYWNrZ3JvdW5kGAQgAygCUgpiYWNrZ3JvdW5kEkAKCGVs'
    'ZW1lbnRzGAUgAygLMiQubXlwcmVzZW50ZXIuYXBpLnYxLlN0YWdlRWxlbWVudEluZm9SCGVsZW'
    '1lbnRzEjkKBmxheWVycxgGIAEoCzIhLm15cHJlc2VudGVyLmFwaS52MS5MYXllclNldHRpbmdz'
    'UgZsYXllcnMSOgoHc2NyZWVucxgHIAMoCzIgLm15cHJlc2VudGVyLmFwaS52MS5TdGFnZVZhcm'
    'lhbnRSB3NjcmVlbnMSLAoPc3BlYWtlcl9tb25pdG9yGAggASgISABSDnNwZWFrZXJNb25pdG9y'
    'iAEBQhIKEF9zcGVha2VyX21vbml0b3I=');

@$core.Deprecated('Use stageVariantDescriptor instead')
const StageVariant$json = {
  '1': 'StageVariant',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'background', '3': 2, '4': 3, '5': 2, '10': 'background'},
    {
      '1': 'elements',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageElementInfo',
      '10': 'elements'
    },
    {
      '1': 'layers',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LayerSettings',
      '10': 'layers'
    },
    {'1': 'speaker_monitor', '3': 5, '4': 1, '5': 8, '10': 'speakerMonitor'},
  ],
};

/// Descriptor for `StageVariant`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageVariantDescriptor = $convert.base64Decode(
    'CgxTdGFnZVZhcmlhbnQSGwoJc2NyZWVuX2lkGAEgASgJUghzY3JlZW5JZBIeCgpiYWNrZ3JvdW'
    '5kGAIgAygCUgpiYWNrZ3JvdW5kEkAKCGVsZW1lbnRzGAMgAygLMiQubXlwcmVzZW50ZXIuYXBp'
    'LnYxLlN0YWdlRWxlbWVudEluZm9SCGVsZW1lbnRzEjkKBmxheWVycxgEIAEoCzIhLm15cHJlc2'
    'VudGVyLmFwaS52MS5MYXllclNldHRpbmdzUgZsYXllcnMSJwoPc3BlYWtlcl9tb25pdG9yGAUg'
    'ASgIUg5zcGVha2VyTW9uaXRvcg==');

@$core.Deprecated('Use stageElementInfoDescriptor instead')
const StageElementInfo$json = {
  '1': 'StageElementInfo',
  '2': [
    {'1': 'rect', '3': 1, '4': 3, '5': 2, '10': 'rect'},
    {
      '1': 'element',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Element',
      '10': 'element'
    },
    {
      '1': 'link',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLink',
      '10': 'link'
    },
  ],
};

/// Descriptor for `StageElementInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageElementInfoDescriptor = $convert.base64Decode(
    'ChBTdGFnZUVsZW1lbnRJbmZvEhIKBHJlY3QYASADKAJSBHJlY3QSNQoHZWxlbWVudBgCIAEoCz'
    'IbLm15cHJlc2VudGVyLmFwaS52MS5FbGVtZW50UgdlbGVtZW50EjEKBGxpbmsYAyABKAsyHS5t'
    'eXByZXNlbnRlci5hcGkudjEuU3RhZ2VMaW5rUgRsaW5r');

@$core.Deprecated('Use stageLinkDescriptor instead')
const StageLink$json = {
  '1': 'StageLink',
  '2': [
    {
      '1': 'none',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'none'
    },
    {
      '1': 'slide_text',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideTextLink',
      '9': 0,
      '10': 'slideText'
    },
    {'1': 'slide_image', '3': 3, '4': 1, '5': 8, '9': 0, '10': 'slideImage'},
    {'1': 'timer', '3': 4, '4': 1, '5': 9, '9': 0, '10': 'timer'},
    {
      '1': 'clock',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'clock'
    },
    {
      '1': 'message',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'message'
    },
    {
      '1': 'output_screen',
      '3': 7,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'outputScreen'
    },
    {'1': 'other', '3': 8, '4': 1, '5': 9, '9': 0, '10': 'other'},
    {'1': 'section', '3': 9, '4': 1, '5': 8, '9': 0, '10': 'section'},
    {
      '1': 'title',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'title'
    },
    {
      '1': 'countdown',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'countdown'
    },
    {
      '1': 'video_remaining',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'videoRemaining'
    },
    {
      '1': 'next_title',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'nextTitle'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `StageLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageLinkDescriptor = $convert.base64Decode(
    'CglTdGFnZUxpbmsSLwoEbm9uZRgBIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUg'
    'Rub25lEkIKCnNsaWRlX3RleHQYAiABKAsyIS5teXByZXNlbnRlci5hcGkudjEuU2xpZGVUZXh0'
    'TGlua0gAUglzbGlkZVRleHQSIQoLc2xpZGVfaW1hZ2UYAyABKAhIAFIKc2xpZGVJbWFnZRIWCg'
    'V0aW1lchgEIAEoCUgAUgV0aW1lchIxCgVjbG9jaxgFIAEoCzIZLm15cHJlc2VudGVyLmFwaS52'
    'MS5FbXB0eUgAUgVjbG9jaxI1CgdtZXNzYWdlGAYgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLk'
    'VtcHR5SABSB21lc3NhZ2USJQoNb3V0cHV0X3NjcmVlbhgHIAEoCUgAUgxvdXRwdXRTY3JlZW4S'
    'FgoFb3RoZXIYCCABKAlIAFIFb3RoZXISGgoHc2VjdGlvbhgJIAEoCEgAUgdzZWN0aW9uEjEKBX'
    'RpdGxlGAogASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSBXRpdGxlEjkKCWNvdW50'
    'ZG93bhgLIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUgljb3VudGRvd24SRAoPdm'
    'lkZW9fcmVtYWluaW5nGAwgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSDnZpZGVv'
    'UmVtYWluaW5nEjoKCm5leHRfdGl0bGUYDSABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdH'
    'lIAFIJbmV4dFRpdGxlQgYKBGtpbmQ=');

@$core.Deprecated('Use slideTextLinkDescriptor instead')
const SlideTextLink$json = {
  '1': 'SlideTextLink',
  '2': [
    {'1': 'next', '3': 1, '4': 1, '5': 8, '10': 'next'},
    {'1': 'notes', '3': 2, '4': 1, '5': 8, '10': 'notes'},
  ],
};

/// Descriptor for `SlideTextLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideTextLinkDescriptor = $convert.base64Decode(
    'Cg1TbGlkZVRleHRMaW5rEhIKBG5leHQYASABKAhSBG5leHQSFAoFbm90ZXMYAiABKAhSBW5vdG'
    'Vz');

@$core.Deprecated('Use editStageLayoutDescriptor instead')
const EditStageLayout$json = {
  '1': 'EditStageLayout',
  '2': [
    {
      '1': 'layout',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutInfo',
      '10': 'layout'
    },
  ],
};

/// Descriptor for `EditStageLayout`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editStageLayoutDescriptor = $convert.base64Decode(
    'Cg9FZGl0U3RhZ2VMYXlvdXQSOwoGbGF5b3V0GAEgASgLMiMubXlwcmVzZW50ZXIuYXBpLnYxLl'
    'N0YWdlTGF5b3V0SW5mb1IGbGF5b3V0');

@$core.Deprecated('Use getDisplayPresetsDescriptor instead')
const GetDisplayPresets$json = {
  '1': 'GetDisplayPresets',
  '2': [
    {'1': 'history_for', '3': 1, '4': 1, '5': 9, '10': 'historyFor'},
  ],
};

/// Descriptor for `GetDisplayPresets`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getDisplayPresetsDescriptor = $convert.base64Decode(
    'ChFHZXREaXNwbGF5UHJlc2V0cxIfCgtoaXN0b3J5X2ZvchgBIAEoCVIKaGlzdG9yeUZvcg==');

@$core.Deprecated('Use displayPresetListDescriptor instead')
const DisplayPresetList$json = {
  '1': 'DisplayPresetList',
  '2': [
    {
      '1': 'presets',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'presets'
    },
    {
      '1': 'backgrounds',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.BackgroundChoice',
      '10': 'backgrounds'
    },
    {
      '1': 'stage_only',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutInfo',
      '10': 'stageOnly'
    },
    {
      '1': 'versions',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresetVersion',
      '10': 'versions'
    },
  ],
};

/// Descriptor for `DisplayPresetList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List displayPresetListDescriptor = $convert.base64Decode(
    'ChFEaXNwbGF5UHJlc2V0TGlzdBI7CgdwcmVzZXRzGAEgAygLMiEubXlwcmVzZW50ZXIuYXBpLn'
    'YxLkRpc3BsYXlQcmVzZXRSB3ByZXNldHMSRgoLYmFja2dyb3VuZHMYAiADKAsyJC5teXByZXNl'
    'bnRlci5hcGkudjEuQmFja2dyb3VuZENob2ljZVILYmFja2dyb3VuZHMSQgoKc3RhZ2Vfb25seR'
    'gDIAMoCzIjLm15cHJlc2VudGVyLmFwaS52MS5TdGFnZUxheW91dEluZm9SCXN0YWdlT25seRI9'
    'Cgh2ZXJzaW9ucxgEIAMoCzIhLm15cHJlc2VudGVyLmFwaS52MS5QcmVzZXRWZXJzaW9uUgh2ZX'
    'JzaW9ucw==');

@$core.Deprecated('Use presetVersionDescriptor instead')
const PresetVersion$json = {
  '1': 'PresetVersion',
  '2': [
    {'1': 'replaced_ms', '3': 1, '4': 1, '5': 4, '10': 'replacedMs'},
    {
      '1': 'preset',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'preset'
    },
    {
      '1': 'booth_offset_minutes',
      '3': 3,
      '4': 1,
      '5': 17,
      '9': 0,
      '10': 'boothOffsetMinutes',
      '17': true
    },
  ],
  '8': [
    {'1': '_booth_offset_minutes'},
  ],
};

/// Descriptor for `PresetVersion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presetVersionDescriptor = $convert.base64Decode(
    'Cg1QcmVzZXRWZXJzaW9uEh8KC3JlcGxhY2VkX21zGAEgASgEUgpyZXBsYWNlZE1zEjkKBnByZX'
    'NldBgCIAEoCzIhLm15cHJlc2VudGVyLmFwaS52MS5EaXNwbGF5UHJlc2V0UgZwcmVzZXQSNQoU'
    'Ym9vdGhfb2Zmc2V0X21pbnV0ZXMYAyABKBFIAFISYm9vdGhPZmZzZXRNaW51dGVziAEBQhcKFV'
    '9ib290aF9vZmZzZXRfbWludXRlcw==');

@$core.Deprecated('Use displayPresetDescriptor instead')
const DisplayPreset$json = {
  '1': 'DisplayPreset',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'look',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LookInfo',
      '10': 'look'
    },
    {
      '1': 'stage',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutInfo',
      '10': 'stage'
    },
    {
      '1': 'own',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CardOwn',
      '10': 'own'
    },
  ],
};

/// Descriptor for `DisplayPreset`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List displayPresetDescriptor = $convert.base64Decode(
    'Cg1EaXNwbGF5UHJlc2V0EhIKBG5hbWUYASABKAlSBG5hbWUSMAoEbG9vaxgCIAEoCzIcLm15cH'
    'Jlc2VudGVyLmFwaS52MS5Mb29rSW5mb1IEbG9vaxI5CgVzdGFnZRgDIAEoCzIjLm15cHJlc2Vu'
    'dGVyLmFwaS52MS5TdGFnZUxheW91dEluZm9SBXN0YWdlEi0KA293bhgEIAEoCzIbLm15cHJlc2'
    'VudGVyLmFwaS52MS5DYXJkT3duUgNvd24=');

@$core.Deprecated('Use cardOwnDescriptor instead')
const CardOwn$json = {
  '1': 'CardOwn',
  '2': [
    {'1': 'backgrounds', '3': 1, '4': 3, '5': 9, '10': 'backgrounds'},
  ],
};

/// Descriptor for `CardOwn`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cardOwnDescriptor = $convert.base64Decode(
    'CgdDYXJkT3duEiAKC2JhY2tncm91bmRzGAEgAygJUgtiYWNrZ3JvdW5kcw==');

@$core.Deprecated('Use songPlanRequestDescriptor instead')
const SongPlanRequest$json = {
  '1': 'SongPlanRequest',
  '2': [
    {
      '1': 'pages',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongPage',
      '10': 'pages'
    },
    {'1': 'profile', '3': 2, '4': 1, '5': 13, '10': 'profile'},
    {'1': 'page', '3': 3, '4': 1, '5': 13, '9': 0, '10': 'page', '17': true},
    {'1': 'occurrence', '3': 4, '4': 1, '5': 13, '10': 'occurrence'},
    {
      '1': 'defaults',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongDirection',
      '10': 'defaults'
    },
  ],
  '8': [
    {'1': '_page'},
  ],
};

/// Descriptor for `SongPlanRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songPlanRequestDescriptor = $convert.base64Decode(
    'Cg9Tb25nUGxhblJlcXVlc3QSMgoFcGFnZXMYASADKAsyHC5teXByZXNlbnRlci5hcGkudjEuU2'
    '9uZ1BhZ2VSBXBhZ2VzEhgKB3Byb2ZpbGUYAiABKA1SB3Byb2ZpbGUSFwoEcGFnZRgDIAEoDUgA'
    'UgRwYWdliAEBEh4KCm9jY3VycmVuY2UYBCABKA1SCm9jY3VycmVuY2USPQoIZGVmYXVsdHMYBS'
    'ADKAsyIS5teXByZXNlbnRlci5hcGkudjEuU29uZ0RpcmVjdGlvblIIZGVmYXVsdHNCBwoFX3Bh'
    'Z2U=');

@$core.Deprecated('Use songPageDescriptor instead')
const SongPage$json = {
  '1': 'SongPage',
  '2': [
    {'1': 'section', '3': 1, '4': 1, '5': 9, '10': 'section'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `SongPage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songPageDescriptor = $convert.base64Decode(
    'CghTb25nUGFnZRIYCgdzZWN0aW9uGAEgASgJUgdzZWN0aW9uEhIKBHRleHQYAiABKAlSBHRleH'
    'Q=');

@$core.Deprecated('Use songCueDescriptor instead')
const SongCue$json = {
  '1': 'SongCue',
  '2': [
    {'1': 'profile', '3': 1, '4': 1, '5': 13, '10': 'profile'},
    {'1': 'energy', '3': 2, '4': 1, '5': 2, '10': 'energy'},
    {
      '1': 'motion',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextMotion',
      '10': 'motion'
    },
    {
      '1': 'broadcast',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextMotion',
      '10': 'broadcast'
    },
    {'1': 'phrase', '3': 5, '4': 1, '5': 9, '10': 'phrase'},
    {'1': 'accent', '3': 6, '4': 1, '5': 13, '10': 'accent'},
    {'1': 'continuity', '3': 7, '4': 1, '5': 13, '10': 'continuity'},
    {'1': 'scene', '3': 8, '4': 1, '5': 9, '10': 'scene'},
  ],
};

/// Descriptor for `SongCue`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List songCueDescriptor = $convert.base64Decode(
    'CgdTb25nQ3VlEhgKB3Byb2ZpbGUYASABKA1SB3Byb2ZpbGUSFgoGZW5lcmd5GAIgASgCUgZlbm'
    'VyZ3kSNgoGbW90aW9uGAMgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlRleHRNb3Rpb25SBm1v'
    'dGlvbhI8Cglicm9hZGNhc3QYBCABKAsyHi5teXByZXNlbnRlci5hcGkudjEuVGV4dE1vdGlvbl'
    'IJYnJvYWRjYXN0EhYKBnBocmFzZRgFIAEoCVIGcGhyYXNlEhYKBmFjY2VudBgGIAEoDVIGYWNj'
    'ZW50Eh4KCmNvbnRpbnVpdHkYByABKA1SCmNvbnRpbnVpdHkSFAoFc2NlbmUYCCABKAlSBXNjZW'
    '5l');

@$core.Deprecated('Use renderOutputDescriptor instead')
const RenderOutput$json = {
  '1': 'RenderOutput',
  '2': [
    {
      '1': 'plan',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SongPlanRequest',
      '10': 'plan'
    },
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {
      '1': 'slide',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'slide'
    },
    {
      '1': 'next',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'next'
    },
    {
      '1': 'preset',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'preset'
    },
    {'1': 'background_path', '3': 5, '4': 1, '5': 9, '10': 'backgroundPath'},
    {
      '1': 'segment',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentMedia',
      '10': 'segment'
    },
    {'1': 'width', '3': 7, '4': 1, '5': 13, '10': 'width'},
    {
      '1': 'playback',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaPlayback',
      '10': 'playback'
    },
    {
      '1': 'next_playback',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaPlayback',
      '10': 'nextPlayback'
    },
    {'1': 'title', '3': 10, '4': 1, '5': 9, '10': 'title'},
    {'1': 'section', '3': 11, '4': 1, '5': 9, '10': 'section'},
    {'1': 'next_section', '3': 12, '4': 1, '5': 9, '10': 'nextSection'},
    {
      '1': 'countdown_finished',
      '3': 13,
      '4': 1,
      '5': 8,
      '10': 'countdownFinished'
    },
    {
      '1': 'next_preset',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'nextPreset'
    },
    {
      '1': 'background_sample',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BackgroundSample',
      '10': 'backgroundSample'
    },
    {'1': 'next_title', '3': 16, '4': 1, '5': 9, '10': 'nextTitle'},
    {
      '1': 'speaker_position',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SpeakerPosition',
      '10': 'speakerPosition'
    },
    {
      '1': 'previous',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'previous'
    },
  ],
};

/// Descriptor for `RenderOutput`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renderOutputDescriptor = $convert.base64Decode(
    'CgxSZW5kZXJPdXRwdXQSNwoEcGxhbhgSIAEoCzIjLm15cHJlc2VudGVyLmFwaS52MS5Tb25nUG'
    'xhblJlcXVlc3RSBHBsYW4SGwoJc2NyZWVuX2lkGAEgASgJUghzY3JlZW5JZBIvCgVzbGlkZRgC'
    'IAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5TbGlkZVIFc2xpZGUSLQoEbmV4dBgDIAEoCzIZLm'
    '15cHJlc2VudGVyLmFwaS52MS5TbGlkZVIEbmV4dBI5CgZwcmVzZXQYBCABKAsyIS5teXByZXNl'
    'bnRlci5hcGkudjEuRGlzcGxheVByZXNldFIGcHJlc2V0EicKD2JhY2tncm91bmRfcGF0aBgFIA'
    'EoCVIOYmFja2dyb3VuZFBhdGgSOgoHc2VnbWVudBgGIAEoCzIgLm15cHJlc2VudGVyLmFwaS52'
    'MS5TZWdtZW50TWVkaWFSB3NlZ21lbnQSFAoFd2lkdGgYByABKA1SBXdpZHRoEj0KCHBsYXliYW'
    'NrGAggASgLMiEubXlwcmVzZW50ZXIuYXBpLnYxLk1lZGlhUGxheWJhY2tSCHBsYXliYWNrEkYK'
    'DW5leHRfcGxheWJhY2sYCSABKAsyIS5teXByZXNlbnRlci5hcGkudjEuTWVkaWFQbGF5YmFja1'
    'IMbmV4dFBsYXliYWNrEhQKBXRpdGxlGAogASgJUgV0aXRsZRIYCgdzZWN0aW9uGAsgASgJUgdz'
    'ZWN0aW9uEiEKDG5leHRfc2VjdGlvbhgMIAEoCVILbmV4dFNlY3Rpb24SLQoSY291bnRkb3duX2'
    'ZpbmlzaGVkGA0gASgIUhFjb3VudGRvd25GaW5pc2hlZBJCCgtuZXh0X3ByZXNldBgOIAEoCzIh'
    'Lm15cHJlc2VudGVyLmFwaS52MS5EaXNwbGF5UHJlc2V0UgpuZXh0UHJlc2V0ElEKEWJhY2tncm'
    '91bmRfc2FtcGxlGA8gASgLMiQubXlwcmVzZW50ZXIuYXBpLnYxLkJhY2tncm91bmRTYW1wbGVS'
    'EGJhY2tncm91bmRTYW1wbGUSHQoKbmV4dF90aXRsZRgQIAEoCVIJbmV4dFRpdGxlEk4KEHNwZW'
    'FrZXJfcG9zaXRpb24YESABKAsyIy5teXByZXNlbnRlci5hcGkudjEuU3BlYWtlclBvc2l0aW9u'
    'Ug9zcGVha2VyUG9zaXRpb24SNQoIcHJldmlvdXMYEyABKAsyGS5teXByZXNlbnRlci5hcGkudj'
    'EuU2xpZGVSCHByZXZpb3Vz');

@$core.Deprecated('Use speakerPositionDescriptor instead')
const SpeakerPosition$json = {
  '1': 'SpeakerPosition',
  '2': [
    {'1': 'page', '3': 1, '4': 1, '5': 13, '10': 'page'},
    {'1': 'pages', '3': 2, '4': 1, '5': 13, '10': 'pages'},
    {'1': 'step', '3': 3, '4': 1, '5': 13, '10': 'step'},
    {'1': 'steps', '3': 4, '4': 1, '5': 13, '10': 'steps'},
    {'1': 'indonesian', '3': 5, '4': 1, '5': 8, '10': 'indonesian'},
  ],
};

/// Descriptor for `SpeakerPosition`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List speakerPositionDescriptor = $convert.base64Decode(
    'Cg9TcGVha2VyUG9zaXRpb24SEgoEcGFnZRgBIAEoDVIEcGFnZRIUCgVwYWdlcxgCIAEoDVIFcG'
    'FnZXMSEgoEc3RlcBgDIAEoDVIEc3RlcBIUCgVzdGVwcxgEIAEoDVIFc3RlcHMSHgoKaW5kb25l'
    'c2lhbhgFIAEoCFIKaW5kb25lc2lhbg==');

@$core.Deprecated('Use backgroundSampleDescriptor instead')
const BackgroundSample$json = {
  '1': 'BackgroundSample',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'at_ms', '3': 2, '4': 1, '5': 13, '10': 'atMs'},
  ],
};

/// Descriptor for `BackgroundSample`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backgroundSampleDescriptor = $convert.base64Decode(
    'ChBCYWNrZ3JvdW5kU2FtcGxlEhIKBHBhdGgYASABKAlSBHBhdGgSEwoFYXRfbXMYAiABKA1SBG'
    'F0TXM=');

@$core.Deprecated('Use outputPictureDescriptor instead')
const OutputPicture$json = {
  '1': 'OutputPicture',
  '2': [
    {
      '1': 'cues',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SongCue',
      '10': 'cues'
    },
    {'1': 'png', '3': 1, '4': 1, '5': 12, '10': 'png'},
    {'1': 'width', '3': 2, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 3, '4': 1, '5': 13, '10': 'height'},
    {'1': 'text_too_large', '3': 4, '4': 1, '5': 8, '10': 'textTooLarge'},
    {'1': 'missing_fonts', '3': 5, '4': 3, '5': 9, '10': 'missingFonts'},
    {'1': 'media_missing', '3': 6, '4': 1, '5': 8, '10': 'mediaMissing'},
    {
      '1': 'background_at_ms',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'backgroundAtMs',
      '17': true
    },
    {'1': 'outside_safe_px', '3': 8, '4': 1, '5': 13, '10': 'outsideSafePx'},
  ],
  '8': [
    {'1': '_background_at_ms'},
  ],
};

/// Descriptor for `OutputPicture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List outputPictureDescriptor = $convert.base64Decode(
    'Cg1PdXRwdXRQaWN0dXJlEi8KBGN1ZXMYCSADKAsyGy5teXByZXNlbnRlci5hcGkudjEuU29uZ0'
    'N1ZVIEY3VlcxIQCgNwbmcYASABKAxSA3BuZxIUCgV3aWR0aBgCIAEoDVIFd2lkdGgSFgoGaGVp'
    'Z2h0GAMgASgNUgZoZWlnaHQSJAoOdGV4dF90b29fbGFyZ2UYBCABKAhSDHRleHRUb29MYXJnZR'
    'IjCg1taXNzaW5nX2ZvbnRzGAUgAygJUgxtaXNzaW5nRm9udHMSIwoNbWVkaWFfbWlzc2luZxgG'
    'IAEoCFIMbWVkaWFNaXNzaW5nEi0KEGJhY2tncm91bmRfYXRfbXMYByABKA1IAFIOYmFja2dyb3'
    'VuZEF0TXOIAQESJgoPb3V0c2lkZV9zYWZlX3B4GAggASgNUg1vdXRzaWRlU2FmZVB4QhMKEV9i'
    'YWNrZ3JvdW5kX2F0X21z');

@$core.Deprecated('Use editDisplayPresetDescriptor instead')
const EditDisplayPreset$json = {
  '1': 'EditDisplayPreset',
  '2': [
    {
      '1': 'preset',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'preset'
    },
    {
      '1': 'expected',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'expected'
    },
  ],
};

/// Descriptor for `EditDisplayPreset`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editDisplayPresetDescriptor = $convert.base64Decode(
    'ChFFZGl0RGlzcGxheVByZXNldBI5CgZwcmVzZXQYASABKAsyIS5teXByZXNlbnRlci5hcGkudj'
    'EuRGlzcGxheVByZXNldFIGcHJlc2V0Ej0KCGV4cGVjdGVkGAIgASgLMiEubXlwcmVzZW50ZXIu'
    'YXBpLnYxLkRpc3BsYXlQcmVzZXRSCGV4cGVjdGVk');

@$core.Deprecated('Use renameDisplayPresetDescriptor instead')
const RenameDisplayPreset$json = {
  '1': 'RenameDisplayPreset',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameDisplayPreset`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameDisplayPresetDescriptor = $convert.base64Decode(
    'ChNSZW5hbWVEaXNwbGF5UHJlc2V0EhIKBGZyb20YASABKAlSBGZyb20SDgoCdG8YAiABKAlSAn'
    'Rv');

@$core.Deprecated('Use duplicateDisplayPresetDescriptor instead')
const DuplicateDisplayPreset$json = {
  '1': 'DuplicateDisplayPreset',
  '2': [
    {'1': 'source_id', '3': 1, '4': 1, '5': 9, '10': 'sourceId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `DuplicateDisplayPreset`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List duplicateDisplayPresetDescriptor =
    $convert.base64Decode(
        'ChZEdXBsaWNhdGVEaXNwbGF5UHJlc2V0EhsKCXNvdXJjZV9pZBgBIAEoCVIIc291cmNlSWQSEg'
        'oEbmFtZRgCIAEoCVIEbmFtZQ==');

@$core.Deprecated('Use getUsageDescriptor instead')
const GetUsage$json = {
  '1': 'GetUsage',
};

/// Descriptor for `GetUsage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getUsageDescriptor =
    $convert.base64Decode('CghHZXRVc2FnZQ==');

@$core.Deprecated('Use usageDescriptor instead')
const Usage$json = {
  '1': 'Usage',
  '2': [
    {
      '1': 'looks',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LookUsage',
      '10': 'looks'
    },
    {
      '1': 'kinds',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.KindCount',
      '10': 'kinds'
    },
    {
      '1': 'fonts',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.FontInfo',
      '10': 'fonts'
    },
    {
      '1': 'masks',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MaskInfo',
      '10': 'masks'
    },
  ],
};

/// Descriptor for `Usage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List usageDescriptor = $convert.base64Decode(
    'CgVVc2FnZRIzCgVsb29rcxgBIAMoCzIdLm15cHJlc2VudGVyLmFwaS52MS5Mb29rVXNhZ2VSBW'
    'xvb2tzEjMKBWtpbmRzGAIgAygLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLktpbmRDb3VudFIFa2lu'
    'ZHMSMgoFZm9udHMYAyADKAsyHC5teXByZXNlbnRlci5hcGkudjEuRm9udEluZm9SBWZvbnRzEj'
    'IKBW1hc2tzGAQgAygLMhwubXlwcmVzZW50ZXIuYXBpLnYxLk1hc2tJbmZvUgVtYXNrcw==');

@$core.Deprecated('Use maskInfoDescriptor instead')
const MaskInfo$json = {
  '1': 'MaskInfo',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
    {'1': 'half', '3': 3, '4': 3, '5': 2, '10': 'half'},
  ],
};

/// Descriptor for `MaskInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List maskInfoDescriptor = $convert.base64Decode(
    'CghNYXNrSW5mbxISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHBhdGgYAiABKAlSBHBhdGgSEgoEaG'
    'FsZhgDIAMoAlIEaGFsZg==');

@$core.Deprecated('Use lookUsageDescriptor instead')
const LookUsage$json = {
  '1': 'LookUsage',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'own', '3': 2, '4': 1, '5': 13, '10': 'own'},
    {'1': 'auto', '3': 3, '4': 1, '5': 13, '10': 'auto'},
    {'1': 'presentations', '3': 4, '4': 1, '5': 13, '10': 'presentations'},
    {
      '1': 'auto_kind',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ContentKind',
      '10': 'autoKind'
    },
    {'1': 'styles', '3': 6, '4': 1, '5': 13, '10': 'styles'},
    {'1': 'places', '3': 7, '4': 1, '5': 13, '10': 'places'},
    {
      '1': 'longest',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SampleText',
      '10': 'longest'
    },
    {
      '1': 'most_lines',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SampleText',
      '10': 'mostLines'
    },
    {'1': 'typical', '3': 10, '4': 1, '5': 9, '10': 'typical'},
  ],
};

/// Descriptor for `LookUsage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lookUsageDescriptor = $convert.base64Decode(
    'CglMb29rVXNhZ2USEgoEbmFtZRgBIAEoCVIEbmFtZRIQCgNvd24YAiABKA1SA293bhISCgRhdX'
    'RvGAMgASgNUgRhdXRvEiQKDXByZXNlbnRhdGlvbnMYBCABKA1SDXByZXNlbnRhdGlvbnMSPAoJ'
    'YXV0b19raW5kGAUgASgOMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkNvbnRlbnRLaW5kUghhdXRvS2'
    'luZBIWCgZzdHlsZXMYBiABKA1SBnN0eWxlcxIWCgZwbGFjZXMYByABKA1SBnBsYWNlcxI4Cgds'
    'b25nZXN0GAggASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlNhbXBsZVRleHRSB2xvbmdlc3QSPQ'
    'oKbW9zdF9saW5lcxgJIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5TYW1wbGVUZXh0Ugltb3N0'
    'TGluZXMSGAoHdHlwaWNhbBgKIAEoCVIHdHlwaWNhbA==');

@$core.Deprecated('Use sampleTextDescriptor instead')
const SampleText$json = {
  '1': 'SampleText',
  '2': [
    {'1': 'presentation', '3': 1, '4': 1, '5': 9, '10': 'presentation'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'count', '3': 3, '4': 1, '5': 13, '10': 'count'},
  ],
};

/// Descriptor for `SampleText`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sampleTextDescriptor = $convert.base64Decode(
    'CgpTYW1wbGVUZXh0EiIKDHByZXNlbnRhdGlvbhgBIAEoCVIMcHJlc2VudGF0aW9uEhIKBHRleH'
    'QYAiABKAlSBHRleHQSFAoFY291bnQYAyABKA1SBWNvdW50');

@$core.Deprecated('Use kindCountDescriptor instead')
const KindCount$json = {
  '1': 'KindCount',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ContentKind',
      '10': 'kind'
    },
    {'1': 'slides', '3': 2, '4': 1, '5': 13, '10': 'slides'},
  ],
};

/// Descriptor for `KindCount`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List kindCountDescriptor = $convert.base64Decode(
    'CglLaW5kQ291bnQSMwoEa2luZBgBIAEoDjIfLm15cHJlc2VudGVyLmFwaS52MS5Db250ZW50S2'
    'luZFIEa2luZBIWCgZzbGlkZXMYAiABKA1SBnNsaWRlcw==');

@$core.Deprecated('Use fontInfoDescriptor instead')
const FontInfo$json = {
  '1': 'FontInfo',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'installed', '3': 2, '4': 1, '5': 8, '10': 'installed'},
    {'1': 'used', '3': 3, '4': 1, '5': 8, '10': 'used'},
    {
      '1': 'group',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.FontGroup',
      '10': 'group'
    },
  ],
};

/// Descriptor for `FontInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fontInfoDescriptor = $convert.base64Decode(
    'CghGb250SW5mbxISCgRuYW1lGAEgASgJUgRuYW1lEhwKCWluc3RhbGxlZBgCIAEoCFIJaW5zdG'
    'FsbGVkEhIKBHVzZWQYAyABKAhSBHVzZWQSMwoFZ3JvdXAYBCABKA4yHS5teXByZXNlbnRlci5h'
    'cGkudjEuRm9udEdyb3VwUgVncm91cA==');

@$core.Deprecated('Use fontSamplesDescriptor instead')
const FontSamples$json = {
  '1': 'FontSamples',
  '2': [
    {'1': 'fonts', '3': 1, '4': 3, '5': 9, '10': 'fonts'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'bold', '3': 3, '4': 1, '5': 8, '10': 'bold'},
    {'1': 'italic', '3': 4, '4': 1, '5': 8, '10': 'italic'},
    {'1': 'height', '3': 5, '4': 1, '5': 13, '10': 'height'},
    {'1': 'max_width', '3': 6, '4': 1, '5': 13, '10': 'maxWidth'},
  ],
};

/// Descriptor for `FontSamples`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fontSamplesDescriptor = $convert.base64Decode(
    'CgtGb250U2FtcGxlcxIUCgVmb250cxgBIAMoCVIFZm9udHMSEgoEdGV4dBgCIAEoCVIEdGV4dB'
    'ISCgRib2xkGAMgASgIUgRib2xkEhYKBml0YWxpYxgEIAEoCFIGaXRhbGljEhYKBmhlaWdodBgF'
    'IAEoDVIGaGVpZ2h0EhsKCW1heF93aWR0aBgGIAEoDVIIbWF4V2lkdGg=');

@$core.Deprecated('Use fontSamplePicturesDescriptor instead')
const FontSamplePictures$json = {
  '1': 'FontSamplePictures',
  '2': [
    {
      '1': 'samples',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.FontSamplePicture',
      '10': 'samples'
    },
  ],
};

/// Descriptor for `FontSamplePictures`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fontSamplePicturesDescriptor = $convert.base64Decode(
    'ChJGb250U2FtcGxlUGljdHVyZXMSPwoHc2FtcGxlcxgBIAMoCzIlLm15cHJlc2VudGVyLmFwaS'
    '52MS5Gb250U2FtcGxlUGljdHVyZVIHc2FtcGxlcw==');

@$core.Deprecated('Use fontSamplePictureDescriptor instead')
const FontSamplePicture$json = {
  '1': 'FontSamplePicture',
  '2': [
    {'1': 'font', '3': 1, '4': 1, '5': 9, '10': 'font'},
    {'1': 'png', '3': 2, '4': 1, '5': 12, '10': 'png'},
  ],
};

/// Descriptor for `FontSamplePicture`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fontSamplePictureDescriptor = $convert.base64Decode(
    'ChFGb250U2FtcGxlUGljdHVyZRISCgRmb250GAEgASgJUgRmb250EhAKA3BuZxgCIAEoDFIDcG'
    '5n');

@$core.Deprecated('Use fitTextDescriptor instead')
const FitText$json = {
  '1': 'FitText',
  '2': [
    {'1': 'look', '3': 1, '4': 1, '5': 9, '10': 'look'},
    {
      '1': 'box',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextBox',
      '10': 'box'
    },
    {
      '1': 'verse',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'verse'
    },
    {
      '1': 'preset',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'preset'
    },
  ],
};

/// Descriptor for `FitText`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List fitTextDescriptor = $convert.base64Decode(
    'CgdGaXRUZXh0EhIKBGxvb2sYASABKAlSBGxvb2sSLQoDYm94GAIgASgLMhsubXlwcmVzZW50ZX'
    'IuYXBpLnYxLlRleHRCb3hSA2JveBIvCgV2ZXJzZRgDIAEoCzIZLm15cHJlc2VudGVyLmFwaS52'
    'MS5TbGlkZVIFdmVyc2USOQoGcHJlc2V0GAQgASgLMiEubXlwcmVzZW50ZXIuYXBpLnYxLkRpc3'
    'BsYXlQcmVzZXRSBnByZXNldA==');

@$core.Deprecated('Use textFitDescriptor instead')
const TextFit$json = {
  '1': 'TextFit',
  '2': [
    {'1': 'slides', '3': 1, '4': 1, '5': 13, '10': 'slides'},
    {'1': 'cut', '3': 2, '4': 1, '5': 13, '10': 'cut'},
    {'1': 'wrap', '3': 3, '4': 1, '5': 13, '10': 'wrap'},
    {'1': 'lines', '3': 4, '4': 1, '5': 13, '10': 'lines'},
    {'1': 'verse_parts', '3': 5, '4': 1, '5': 13, '10': 'verseParts'},
    {
      '1': 'constrained_screens',
      '3': 6,
      '4': 3,
      '5': 9,
      '10': 'constrainedScreens'
    },
  ],
};

/// Descriptor for `TextFit`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List textFitDescriptor = $convert.base64Decode(
    'CgdUZXh0Rml0EhYKBnNsaWRlcxgBIAEoDVIGc2xpZGVzEhAKA2N1dBgCIAEoDVIDY3V0EhIKBH'
    'dyYXAYAyABKA1SBHdyYXASFAoFbGluZXMYBCABKA1SBWxpbmVzEh8KC3ZlcnNlX3BhcnRzGAUg'
    'ASgNUgp2ZXJzZVBhcnRzEi8KE2NvbnN0cmFpbmVkX3NjcmVlbnMYBiADKAlSEmNvbnN0cmFpbm'
    'VkU2NyZWVucw==');

@$core.Deprecated('Use editLookDescriptor instead')
const EditLook$json = {
  '1': 'EditLook',
  '2': [
    {
      '1': 'look',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LookInfo',
      '10': 'look'
    },
  ],
};

/// Descriptor for `EditLook`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editLookDescriptor = $convert.base64Decode(
    'CghFZGl0TG9vaxIwCgRsb29rGAEgASgLMhwubXlwcmVzZW50ZXIuYXBpLnYxLkxvb2tJbmZvUg'
    'Rsb29r');

@$core.Deprecated('Use renameLookDescriptor instead')
const RenameLook$json = {
  '1': 'RenameLook',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameLook`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameLookDescriptor = $convert.base64Decode(
    'CgpSZW5hbWVMb29rEhIKBGZyb20YASABKAlSBGZyb20SDgoCdG8YAiABKAlSAnRv');

@$core.Deprecated('Use lookRenamedDescriptor instead')
const LookRenamed$json = {
  '1': 'LookRenamed',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
    {
      '1': 'presentations',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationRevision',
      '10': 'presentations'
    },
  ],
};

/// Descriptor for `LookRenamed`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lookRenamedDescriptor = $convert.base64Decode(
    'CgtMb29rUmVuYW1lZBISCgRmcm9tGAEgASgJUgRmcm9tEg4KAnRvGAIgASgJUgJ0bxJOCg1wcm'
    'VzZW50YXRpb25zGAMgAygLMigubXlwcmVzZW50ZXIuYXBpLnYxLlByZXNlbnRhdGlvblJldmlz'
    'aW9uUg1wcmVzZW50YXRpb25z');

@$core.Deprecated('Use renameStageLayoutDescriptor instead')
const RenameStageLayout$json = {
  '1': 'RenameStageLayout',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `RenameStageLayout`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List renameStageLayoutDescriptor = $convert.base64Decode(
    'ChFSZW5hbWVTdGFnZUxheW91dBISCgRmcm9tGAEgASgJUgRmcm9tEg4KAnRvGAIgASgJUgJ0bw'
    '==');

@$core.Deprecated('Use stageLayoutRenamedDescriptor instead')
const StageLayoutRenamed$json = {
  '1': 'StageLayoutRenamed',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
    {
      '1': 'presentations',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationRevision',
      '10': 'presentations'
    },
  ],
};

/// Descriptor for `StageLayoutRenamed`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageLayoutRenamedDescriptor = $convert.base64Decode(
    'ChJTdGFnZUxheW91dFJlbmFtZWQSEgoEZnJvbRgBIAEoCVIEZnJvbRIOCgJ0bxgCIAEoCVICdG'
    '8STgoNcHJlc2VudGF0aW9ucxgDIAMoCzIoLm15cHJlc2VudGVyLmFwaS52MS5QcmVzZW50YXRp'
    'b25SZXZpc2lvblINcHJlc2VudGF0aW9ucw==');

@$core.Deprecated('Use presentationRevisionDescriptor instead')
const PresentationRevision$json = {
  '1': 'PresentationRevision',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
  ],
};

/// Descriptor for `PresentationRevision`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationRevisionDescriptor = $convert.base64Decode(
    'ChRQcmVzZW50YXRpb25SZXZpc2lvbhIOCgJpZBgBIAEoCVICaWQSGgoIcmV2aXNpb24YAiABKA'
    'RSCHJldmlzaW9u');

@$core.Deprecated('Use presentationChangedDescriptor instead')
const PresentationChanged$json = {
  '1': 'PresentationChanged',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'ops',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationOp',
      '10': 'ops'
    },
    {
      '1': 'summary',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationSummary',
      '10': 'summary'
    },
    {
      '1': 'corrections',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '10': 'corrections'
    },
  ],
};

/// Descriptor for `PresentationChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationChangedDescriptor = $convert.base64Decode(
    'ChNQcmVzZW50YXRpb25DaGFuZ2VkEg4KAmlkGAEgASgJUgJpZBIaCghyZXZpc2lvbhgCIAEoBF'
    'IIcmV2aXNpb24SNAoDb3BzGAMgAygLMiIubXlwcmVzZW50ZXIuYXBpLnYxLlByZXNlbnRhdGlv'
    'bk9wUgNvcHMSQQoHc3VtbWFyeRgEIAEoCzInLm15cHJlc2VudGVyLmFwaS52MS5QcmVzZW50YX'
    'Rpb25TdW1tYXJ5UgdzdW1tYXJ5EkAKC2NvcnJlY3Rpb25zGAUgAygLMh4ubXlwcmVzZW50ZXIu'
    'YXBpLnYxLkNvcnJlY3Rpb25SC2NvcnJlY3Rpb25z');

@$core.Deprecated('Use presentationRemovedDescriptor instead')
const PresentationRemoved$json = {
  '1': 'PresentationRemoved',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
  ],
};

/// Descriptor for `PresentationRemoved`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationRemovedDescriptor = $convert.base64Decode(
    'ChNQcmVzZW50YXRpb25SZW1vdmVkEg4KAmlkGAEgASgJUgJpZBIaCghyZXZpc2lvbhgCIAEoBF'
    'IIcmV2aXNpb24=');

@$core.Deprecated('Use playlistChangedDescriptor instead')
const PlaylistChanged$json = {
  '1': 'PlaylistChanged',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'ops',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistOp',
      '10': 'ops'
    },
  ],
};

/// Descriptor for `PlaylistChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistChangedDescriptor = $convert.base64Decode(
    'Cg9QbGF5bGlzdENoYW5nZWQSDgoCaWQYASABKAlSAmlkEhoKCHJldmlzaW9uGAIgASgEUghyZX'
    'Zpc2lvbhIwCgNvcHMYAyADKAsyHi5teXByZXNlbnRlci5hcGkudjEuUGxheWxpc3RPcFIDb3Bz');

@$core.Deprecated('Use liveEventDescriptor instead')
const LiveEvent$json = {
  '1': 'LiveEvent',
  '2': [
    {
      '1': 'slide_changed',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GoSlide',
      '9': 0,
      '10': 'slideChanged'
    },
    {
      '1': 'playlist_selected',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'playlistSelected'
    },
    {
      '1': 'playlist_item_changed',
      '3': 3,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'playlistItemChanged'
    },
    {
      '1': 'background_changed',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BackgroundChanged',
      '9': 0,
      '10': 'backgroundChanged'
    },
    {
      '1': 'cleared',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Layer',
      '9': 0,
      '10': 'cleared'
    },
    {'1': 'look_changed', '3': 6, '4': 1, '5': 9, '9': 0, '10': 'lookChanged'},
    {
      '1': 'stage_layout_changed',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetStageLayout',
      '9': 0,
      '10': 'stageLayoutChanged'
    },
    {
      '1': 'timer_changed',
      '3': 8,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'timerChanged'
    },
    {
      '1': 'stage_message_changed',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageMessage',
      '9': 0,
      '10': 'stageMessageChanged'
    },
    {
      '1': 'prop_changed',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Prop',
      '9': 0,
      '10': 'propChanged'
    },
    {
      '1': 'audio_changed',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioChanged',
      '9': 0,
      '10': 'audioChanged'
    },
    {
      '1': 'rundown_selected',
      '3': 12,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'rundownSelected'
    },
    {'1': 'item_changed', '3': 13, '4': 1, '5': 9, '9': 0, '10': 'itemChanged'},
    {
      '1': 'started_over',
      '3': 14,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'startedOver'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `LiveEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveEventDescriptor = $convert.base64Decode(
    'CglMaXZlRXZlbnQSQgoNc2xpZGVfY2hhbmdlZBgBIAEoCzIbLm15cHJlc2VudGVyLmFwaS52MS'
    '5Hb1NsaWRlSABSDHNsaWRlQ2hhbmdlZBItChFwbGF5bGlzdF9zZWxlY3RlZBgCIAEoCUgAUhBw'
    'bGF5bGlzdFNlbGVjdGVkEjQKFXBsYXlsaXN0X2l0ZW1fY2hhbmdlZBgDIAEoDUgAUhNwbGF5bG'
    'lzdEl0ZW1DaGFuZ2VkElYKEmJhY2tncm91bmRfY2hhbmdlZBgEIAEoCzIlLm15cHJlc2VudGVy'
    'LmFwaS52MS5CYWNrZ3JvdW5kQ2hhbmdlZEgAUhFiYWNrZ3JvdW5kQ2hhbmdlZBI1CgdjbGVhcm'
    'VkGAUgASgOMhkubXlwcmVzZW50ZXIuYXBpLnYxLkxheWVySABSB2NsZWFyZWQSIwoMbG9va19j'
    'aGFuZ2VkGAYgASgJSABSC2xvb2tDaGFuZ2VkElYKFHN0YWdlX2xheW91dF9jaGFuZ2VkGAcgAS'
    'gLMiIubXlwcmVzZW50ZXIuYXBpLnYxLlNldFN0YWdlTGF5b3V0SABSEnN0YWdlTGF5b3V0Q2hh'
    'bmdlZBIlCg10aW1lcl9jaGFuZ2VkGAggASgJSABSDHRpbWVyQ2hhbmdlZBJWChVzdGFnZV9tZX'
    'NzYWdlX2NoYW5nZWQYCSABKAsyIC5teXByZXNlbnRlci5hcGkudjEuU3RhZ2VNZXNzYWdlSABS'
    'E3N0YWdlTWVzc2FnZUNoYW5nZWQSPQoMcHJvcF9jaGFuZ2VkGAogASgLMhgubXlwcmVzZW50ZX'
    'IuYXBpLnYxLlByb3BIAFILcHJvcENoYW5nZWQSRwoNYXVkaW9fY2hhbmdlZBgLIAEoCzIgLm15'
    'cHJlc2VudGVyLmFwaS52MS5BdWRpb0NoYW5nZWRIAFIMYXVkaW9DaGFuZ2VkEisKEHJ1bmRvd2'
    '5fc2VsZWN0ZWQYDCABKAlIAFIPcnVuZG93blNlbGVjdGVkEiMKDGl0ZW1fY2hhbmdlZBgNIAEo'
    'CUgAUgtpdGVtQ2hhbmdlZBIjCgxzdGFydGVkX292ZXIYDiABKA1IAFILc3RhcnRlZE92ZXJCBg'
    'oEa2luZA==');

@$core.Deprecated('Use backgroundChangedDescriptor instead')
const BackgroundChanged$json = {
  '1': 'BackgroundChanged',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'path', '17': true},
  ],
  '8': [
    {'1': '_path'},
  ],
};

/// Descriptor for `BackgroundChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backgroundChangedDescriptor = $convert.base64Decode(
    'ChFCYWNrZ3JvdW5kQ2hhbmdlZBIXCgRwYXRoGAEgASgJSABSBHBhdGiIAQFCBwoFX3BhdGg=');

@$core.Deprecated('Use snapshotDescriptor instead')
const Snapshot$json = {
  '1': 'Snapshot',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
    {
      '1': 'presentations',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationSummary',
      '10': 'presentations'
    },
    {
      '1': 'playlists',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistNode',
      '10': 'playlists'
    },
    {
      '1': 'screens',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.ScreenInfo',
      '10': 'screens'
    },
    {'1': 'looks', '3': 5, '4': 3, '5': 9, '10': 'looks'},
    {'1': 'timers', '3': 6, '4': 3, '5': 9, '10': 'timers'},
    {'1': 'stage_layouts', '3': 7, '4': 3, '5': 9, '10': 'stageLayouts'},
    {
      '1': 'audio_playlists',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistNode',
      '10': 'audioPlaylists'
    },
    {
      '1': 'templates',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Template',
      '10': 'templates'
    },
    {
      '1': 'rundowns',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Rundown',
      '10': 'rundowns'
    },
    {'1': 'song_languages', '3': 11, '4': 3, '5': 9, '10': 'songLanguages'},
  ],
};

/// Descriptor for `Snapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List snapshotDescriptor = $convert.base64Decode(
    'CghTbmFwc2hvdBIQCgNzZXEYASABKARSA3NlcRJNCg1wcmVzZW50YXRpb25zGAIgAygLMicubX'
    'lwcmVzZW50ZXIuYXBpLnYxLlByZXNlbnRhdGlvblN1bW1hcnlSDXByZXNlbnRhdGlvbnMSPgoJ'
    'cGxheWxpc3RzGAMgAygLMiAubXlwcmVzZW50ZXIuYXBpLnYxLlBsYXlsaXN0Tm9kZVIJcGxheW'
    'xpc3RzEjgKB3NjcmVlbnMYBCADKAsyHi5teXByZXNlbnRlci5hcGkudjEuU2NyZWVuSW5mb1IH'
    'c2NyZWVucxIUCgVsb29rcxgFIAMoCVIFbG9va3MSFgoGdGltZXJzGAYgAygJUgZ0aW1lcnMSIw'
    'oNc3RhZ2VfbGF5b3V0cxgHIAMoCVIMc3RhZ2VMYXlvdXRzEkkKD2F1ZGlvX3BsYXlsaXN0cxgI'
    'IAMoCzIgLm15cHJlc2VudGVyLmFwaS52MS5QbGF5bGlzdE5vZGVSDmF1ZGlvUGxheWxpc3RzEj'
    'oKCXRlbXBsYXRlcxgJIAMoCzIcLm15cHJlc2VudGVyLmFwaS52MS5UZW1wbGF0ZVIJdGVtcGxh'
    'dGVzEjcKCHJ1bmRvd25zGAogAygLMhsubXlwcmVzZW50ZXIuYXBpLnYxLlJ1bmRvd25SCHJ1bm'
    'Rvd25zEiUKDnNvbmdfbGFuZ3VhZ2VzGAsgAygJUg1zb25nTGFuZ3VhZ2Vz');

@$core.Deprecated('Use screenInfoDescriptor instead')
const ScreenInfo$json = {
  '1': 'ScreenInfo',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'stage', '3': 3, '4': 1, '5': 8, '10': 'stage'},
    {'1': 'alpha', '3': 6, '4': 1, '5': 8, '10': 'alpha'},
    {'1': 'width', '3': 4, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 5, '4': 1, '5': 13, '10': 'height'},
  ],
};

/// Descriptor for `ScreenInfo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List screenInfoDescriptor = $convert.base64Decode(
    'CgpTY3JlZW5JbmZvEg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEhQKBXN0YW'
    'dlGAMgASgIUgVzdGFnZRIUCgVhbHBoYRgGIAEoCFIFYWxwaGESFAoFd2lkdGgYBCABKA1SBXdp'
    'ZHRoEhYKBmhlaWdodBgFIAEoDVIGaGVpZ2h0');

@$core.Deprecated('Use telemetryDescriptor instead')
const Telemetry$json = {
  '1': 'Telemetry',
  '2': [
    {'1': 'frame', '3': 1, '4': 1, '5': 4, '10': 'frame'},
    {'1': 'time', '3': 2, '4': 1, '5': 1, '10': 'time'},
    {'1': 'wall_clock_ms', '3': 3, '4': 1, '5': 3, '10': 'wallClockMs'},
    {'1': 'presentation_id', '3': 4, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'slide', '3': 5, '4': 1, '5': 13, '9': 0, '10': 'slide', '17': true},
    {'1': 'slides', '3': 6, '4': 1, '5': 13, '10': 'slides'},
    {
      '1': 'transition_progress',
      '3': 7,
      '4': 1,
      '5': 2,
      '10': 'transitionProgress'
    },
    {'1': 'look', '3': 8, '4': 1, '5': 9, '9': 1, '10': 'look', '17': true},
    {
      '1': 'timers',
      '3': 9,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.TimerState',
      '10': 'timers'
    },
    {
      '1': 'stage_message',
      '3': 10,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'stageMessage',
      '17': true
    },
    {'1': 'props', '3': 11, '4': 3, '5': 9, '10': 'props'},
    {
      '1': 'background',
      '3': 12,
      '4': 1,
      '5': 9,
      '9': 3,
      '10': 'background',
      '17': true
    },
    {
      '1': 'stage_layouts',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutState',
      '10': 'stageLayouts'
    },
    {
      '1': 'playlist',
      '3': 14,
      '4': 1,
      '5': 9,
      '9': 4,
      '10': 'playlist',
      '17': true
    },
    {
      '1': 'playlist_item',
      '3': 15,
      '4': 1,
      '5': 13,
      '9': 5,
      '10': 'playlistItem',
      '17': true
    },
    {'1': 'audio', '3': 16, '4': 1, '5': 9, '9': 6, '10': 'audio', '17': true},
    {
      '1': 'outputs',
      '3': 17,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.OutputState',
      '10': 'outputs'
    },
    {
      '1': 'audio_state',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioState',
      '10': 'audioState'
    },
    {
      '1': 'arrangement',
      '3': 19,
      '4': 1,
      '5': 9,
      '9': 7,
      '10': 'arrangement',
      '17': true
    },
    {
      '1': 'advance_at',
      '3': 20,
      '4': 1,
      '5': 1,
      '9': 8,
      '10': 'advanceAt',
      '17': true
    },
    {
      '1': 'advance_after_video',
      '3': 21,
      '4': 1,
      '5': 8,
      '10': 'advanceAfterVideo'
    },
    {'1': 'look_auto', '3': 22, '4': 1, '5': 8, '10': 'lookAuto'},
    {
      '1': 'kind',
      '3': 23,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ContentKind',
      '10': 'kind'
    },
    {'1': 'look_picked', '3': 24, '4': 1, '5': 8, '10': 'lookPicked'},
    {
      '1': 'text_backdrop',
      '3': 25,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextBackdrop',
      '10': 'textBackdrop'
    },
    {
      '1': 'entrance',
      '3': 26,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Entrance',
      '10': 'entrance'
    },
    {
      '1': 'rundown',
      '3': 27,
      '4': 1,
      '5': 9,
      '9': 9,
      '10': 'rundown',
      '17': true
    },
    {
      '1': 'progress',
      '3': 28,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RundownProgress',
      '10': 'progress'
    },
    {'1': 'update_ready', '3': 30, '4': 1, '5': 9, '10': 'updateReady'},
    {
      '1': 'video_start',
      '3': 31,
      '4': 1,
      '5': 1,
      '9': 10,
      '10': 'videoStart',
      '17': true
    },
    {
      '1': 'video_end',
      '3': 32,
      '4': 1,
      '5': 1,
      '9': 11,
      '10': 'videoEnd',
      '17': true
    },
    {'1': 'group_order', '3': 33, '4': 3, '5': 9, '10': 'groupOrder'},
    {'1': 'hidden_outputs', '3': 34, '4': 3, '5': 9, '10': 'hiddenOutputs'},
    {
      '1': 'slide_range',
      '3': 35,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideRange',
      '10': 'slideRange'
    },
    {
      '1': 'playing_media',
      '3': 36,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaItem',
      '10': 'playingMedia'
    },
    {'1': 'media_failed', '3': 37, '4': 1, '5': 8, '10': 'mediaFailed'},
    {
      '1': 'segment',
      '3': 38,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentState',
      '10': 'segment'
    },
    {
      '1': 'stage_after_clear',
      '3': 39,
      '4': 1,
      '5': 8,
      '10': 'stageAfterClear'
    },
    {
      '1': 'stage_timer',
      '3': 40,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageTimerState',
      '10': 'stageTimer'
    },
    {
      '1': 'deck_navigation',
      '3': 41,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckNavigation',
      '10': 'deckNavigation'
    },
    {'1': 'deck_boundary', '3': 42, '4': 1, '5': 8, '10': 'deckBoundary'},
    {
      '1': 'booth_second',
      '3': 43,
      '4': 1,
      '5': 13,
      '9': 12,
      '10': 'boothSecond',
      '17': true
    },
    {
      '1': 'graphic',
      '3': 44,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveGraphic',
      '10': 'graphic'
    },
    {'1': 'deck_copy_id', '3': 45, '4': 1, '5': 9, '10': 'deckCopyId'},
    {
      '1': 'revised_slide',
      '3': 46,
      '4': 1,
      '5': 13,
      '9': 13,
      '10': 'revisedSlide',
      '17': true
    },
    {
      '1': 'on_air_revision',
      '3': 47,
      '4': 1,
      '5': 4,
      '9': 14,
      '10': 'onAirRevision',
      '17': true
    },
    {
      '1': 'canva_sync',
      '3': 48,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CanvaSync',
      '10': 'canvaSync'
    },
    {
      '1': 'cue_preview',
      '3': 49,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CuePreview',
      '10': 'cuePreview'
    },
    {
      '1': 'update_checking',
      '3': 50,
      '4': 1,
      '5': 8,
      '9': 15,
      '10': 'updateChecking',
      '17': true
    },
    {
      '1': 'update_download_percent',
      '3': 51,
      '4': 1,
      '5': 13,
      '9': 16,
      '10': 'updateDownloadPercent',
      '17': true
    },
    {'1': 'standby', '3': 52, '4': 1, '5': 8, '10': 'standby'},
    {'1': 'standby_logo', '3': 53, '4': 1, '5': 8, '10': 'standbyLogo'},
    {
      '1': 'laptop',
      '3': 54,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LaptopStatus',
      '10': 'laptop'
    },
    {
      '1': 'background_hidden',
      '3': 56,
      '4': 1,
      '5': 8,
      '10': 'backgroundHidden'
    },
    {'1': 'music_downloads', '3': 55, '4': 1, '5': 13, '10': 'musicDownloads'},
  ],
  '8': [
    {'1': '_slide'},
    {'1': '_look'},
    {'1': '_stage_message'},
    {'1': '_background'},
    {'1': '_playlist'},
    {'1': '_playlist_item'},
    {'1': '_audio'},
    {'1': '_arrangement'},
    {'1': '_advance_at'},
    {'1': '_rundown'},
    {'1': '_video_start'},
    {'1': '_video_end'},
    {'1': '_booth_second'},
    {'1': '_revised_slide'},
    {'1': '_on_air_revision'},
    {'1': '_update_checking'},
    {'1': '_update_download_percent'},
  ],
};

/// Descriptor for `Telemetry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List telemetryDescriptor = $convert.base64Decode(
    'CglUZWxlbWV0cnkSFAoFZnJhbWUYASABKARSBWZyYW1lEhIKBHRpbWUYAiABKAFSBHRpbWUSIg'
    'oNd2FsbF9jbG9ja19tcxgDIAEoA1ILd2FsbENsb2NrTXMSJwoPcHJlc2VudGF0aW9uX2lkGAQg'
    'ASgJUg5wcmVzZW50YXRpb25JZBIZCgVzbGlkZRgFIAEoDUgAUgVzbGlkZYgBARIWCgZzbGlkZX'
    'MYBiABKA1SBnNsaWRlcxIvChN0cmFuc2l0aW9uX3Byb2dyZXNzGAcgASgCUhJ0cmFuc2l0aW9u'
    'UHJvZ3Jlc3MSFwoEbG9vaxgIIAEoCUgBUgRsb29riAEBEjYKBnRpbWVycxgJIAMoCzIeLm15cH'
    'Jlc2VudGVyLmFwaS52MS5UaW1lclN0YXRlUgZ0aW1lcnMSKAoNc3RhZ2VfbWVzc2FnZRgKIAEo'
    'CUgCUgxzdGFnZU1lc3NhZ2WIAQESFAoFcHJvcHMYCyADKAlSBXByb3BzEiMKCmJhY2tncm91bm'
    'QYDCABKAlIA1IKYmFja2dyb3VuZIgBARJJCg1zdGFnZV9sYXlvdXRzGA0gAygLMiQubXlwcmVz'
    'ZW50ZXIuYXBpLnYxLlN0YWdlTGF5b3V0U3RhdGVSDHN0YWdlTGF5b3V0cxIfCghwbGF5bGlzdB'
    'gOIAEoCUgEUghwbGF5bGlzdIgBARIoCg1wbGF5bGlzdF9pdGVtGA8gASgNSAVSDHBsYXlsaXN0'
    'SXRlbYgBARIZCgVhdWRpbxgQIAEoCUgGUgVhdWRpb4gBARI5CgdvdXRwdXRzGBEgAygLMh8ubX'
    'lwcmVzZW50ZXIuYXBpLnYxLk91dHB1dFN0YXRlUgdvdXRwdXRzEj8KC2F1ZGlvX3N0YXRlGBIg'
    'ASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLkF1ZGlvU3RhdGVSCmF1ZGlvU3RhdGUSJQoLYXJyYW'
    '5nZW1lbnQYEyABKAlIB1ILYXJyYW5nZW1lbnSIAQESIgoKYWR2YW5jZV9hdBgUIAEoAUgIUglh'
    'ZHZhbmNlQXSIAQESLgoTYWR2YW5jZV9hZnRlcl92aWRlbxgVIAEoCFIRYWR2YW5jZUFmdGVyVm'
    'lkZW8SGwoJbG9va19hdXRvGBYgASgIUghsb29rQXV0bxIzCgRraW5kGBcgASgOMh8ubXlwcmVz'
    'ZW50ZXIuYXBpLnYxLkNvbnRlbnRLaW5kUgRraW5kEh8KC2xvb2tfcGlja2VkGBggASgIUgpsb2'
    '9rUGlja2VkEkUKDXRleHRfYmFja2Ryb3AYGSABKA4yIC5teXByZXNlbnRlci5hcGkudjEuVGV4'
    'dEJhY2tkcm9wUgx0ZXh0QmFja2Ryb3ASOAoIZW50cmFuY2UYGiABKA4yHC5teXByZXNlbnRlci'
    '5hcGkudjEuRW50cmFuY2VSCGVudHJhbmNlEh0KB3J1bmRvd24YGyABKAlICVIHcnVuZG93bogB'
    'ARI/Cghwcm9ncmVzcxgcIAEoCzIjLm15cHJlc2VudGVyLmFwaS52MS5SdW5kb3duUHJvZ3Jlc3'
    'NSCHByb2dyZXNzEiEKDHVwZGF0ZV9yZWFkeRgeIAEoCVILdXBkYXRlUmVhZHkSJAoLdmlkZW9f'
    'c3RhcnQYHyABKAFIClIKdmlkZW9TdGFydIgBARIgCgl2aWRlb19lbmQYICABKAFIC1IIdmlkZW'
    '9FbmSIAQESHwoLZ3JvdXBfb3JkZXIYISADKAlSCmdyb3VwT3JkZXISJQoOaGlkZGVuX291dHB1'
    'dHMYIiADKAlSDWhpZGRlbk91dHB1dHMSPwoLc2xpZGVfcmFuZ2UYIyABKAsyHi5teXByZXNlbn'
    'Rlci5hcGkudjEuU2xpZGVSYW5nZVIKc2xpZGVSYW5nZRJCCg1wbGF5aW5nX21lZGlhGCQgASgL'
    'Mh0ubXlwcmVzZW50ZXIuYXBpLnYxLk1lZGlhSXRlbVIMcGxheWluZ01lZGlhEiEKDG1lZGlhX2'
    'ZhaWxlZBglIAEoCFILbWVkaWFGYWlsZWQSOgoHc2VnbWVudBgmIAEoCzIgLm15cHJlc2VudGVy'
    'LmFwaS52MS5TZWdtZW50U3RhdGVSB3NlZ21lbnQSKgoRc3RhZ2VfYWZ0ZXJfY2xlYXIYJyABKA'
    'hSD3N0YWdlQWZ0ZXJDbGVhchJECgtzdGFnZV90aW1lchgoIAEoCzIjLm15cHJlc2VudGVyLmFw'
    'aS52MS5TdGFnZVRpbWVyU3RhdGVSCnN0YWdlVGltZXISSwoPZGVja19uYXZpZ2F0aW9uGCkgAS'
    'gLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2tOYXZpZ2F0aW9uUg5kZWNrTmF2aWdhdGlvbhIj'
    'Cg1kZWNrX2JvdW5kYXJ5GCogASgIUgxkZWNrQm91bmRhcnkSJgoMYm9vdGhfc2Vjb25kGCsgAS'
    'gNSAxSC2Jvb3RoU2Vjb25kiAEBEjkKB2dyYXBoaWMYLCABKAsyHy5teXByZXNlbnRlci5hcGku'
    'djEuTGl2ZUdyYXBoaWNSB2dyYXBoaWMSIAoMZGVja19jb3B5X2lkGC0gASgJUgpkZWNrQ29weU'
    'lkEigKDXJldmlzZWRfc2xpZGUYLiABKA1IDVIMcmV2aXNlZFNsaWRliAEBEisKD29uX2Fpcl9y'
    'ZXZpc2lvbhgvIAEoBEgOUg1vbkFpclJldmlzaW9uiAEBEjwKCmNhbnZhX3N5bmMYMCABKAsyHS'
    '5teXByZXNlbnRlci5hcGkudjEuQ2FudmFTeW5jUgljYW52YVN5bmMSPwoLY3VlX3ByZXZpZXcY'
    'MSABKAsyHi5teXByZXNlbnRlci5hcGkudjEuQ3VlUHJldmlld1IKY3VlUHJldmlldxIsCg91cG'
    'RhdGVfY2hlY2tpbmcYMiABKAhID1IOdXBkYXRlQ2hlY2tpbmeIAQESOwoXdXBkYXRlX2Rvd25s'
    'b2FkX3BlcmNlbnQYMyABKA1IEFIVdXBkYXRlRG93bmxvYWRQZXJjZW50iAEBEhgKB3N0YW5kYn'
    'kYNCABKAhSB3N0YW5kYnkSIQoMc3RhbmRieV9sb2dvGDUgASgIUgtzdGFuZGJ5TG9nbxI4CgZs'
    'YXB0b3AYNiABKAsyIC5teXByZXNlbnRlci5hcGkudjEuTGFwdG9wU3RhdHVzUgZsYXB0b3ASKw'
    'oRYmFja2dyb3VuZF9oaWRkZW4YOCABKAhSEGJhY2tncm91bmRIaWRkZW4SJwoPbXVzaWNfZG93'
    'bmxvYWRzGDcgASgNUg5tdXNpY0Rvd25sb2Fkc0IICgZfc2xpZGVCBwoFX2xvb2tCEAoOX3N0YW'
    'dlX21lc3NhZ2VCDQoLX2JhY2tncm91bmRCCwoJX3BsYXlsaXN0QhAKDl9wbGF5bGlzdF9pdGVt'
    'QggKBl9hdWRpb0IOCgxfYXJyYW5nZW1lbnRCDQoLX2FkdmFuY2VfYXRCCgoIX3J1bmRvd25CDg'
    'oMX3ZpZGVvX3N0YXJ0QgwKCl92aWRlb19lbmRCDwoNX2Jvb3RoX3NlY29uZEIQCg5fcmV2aXNl'
    'ZF9zbGlkZUISChBfb25fYWlyX3JldmlzaW9uQhIKEF91cGRhdGVfY2hlY2tpbmdCGgoYX3VwZG'
    'F0ZV9kb3dubG9hZF9wZXJjZW50');

@$core.Deprecated('Use laptopStatusDescriptor instead')
const LaptopStatus$json = {
  '1': 'LaptopStatus',
  '2': [
    {'1': 'code', '3': 1, '4': 1, '5': 9, '10': 'code'},
    {'1': 'url', '3': 2, '4': 1, '5': 9, '10': 'url'},
    {
      '1': 'state',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.LaptopState',
      '10': 'state'
    },
    {'1': 'width', '3': 4, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 5, '4': 1, '5': 13, '10': 'height'},
    {'1': 'fps', '3': 6, '4': 1, '5': 2, '10': 'fps'},
    {'1': 'sound', '3': 7, '4': 1, '5': 8, '10': 'sound'},
    {'1': 'holding_previous', '3': 8, '4': 1, '5': 8, '10': 'holdingPrevious'},
  ],
};

/// Descriptor for `LaptopStatus`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List laptopStatusDescriptor = $convert.base64Decode(
    'CgxMYXB0b3BTdGF0dXMSEgoEY29kZRgBIAEoCVIEY29kZRIQCgN1cmwYAiABKAlSA3VybBI1Cg'
    'VzdGF0ZRgDIAEoDjIfLm15cHJlc2VudGVyLmFwaS52MS5MYXB0b3BTdGF0ZVIFc3RhdGUSFAoF'
    'd2lkdGgYBCABKA1SBXdpZHRoEhYKBmhlaWdodBgFIAEoDVIGaGVpZ2h0EhAKA2ZwcxgGIAEoAl'
    'IDZnBzEhQKBXNvdW5kGAcgASgIUgVzb3VuZBIpChBob2xkaW5nX3ByZXZpb3VzGAggASgIUg9o'
    'b2xkaW5nUHJldmlvdXM=');

@$core.Deprecated('Use cuePreviewDescriptor instead')
const CuePreview$json = {
  '1': 'CuePreview',
  '2': [
    {'1': 'position', '3': 1, '4': 1, '5': 4, '10': 'position'},
    {'1': 'item_id', '3': 2, '4': 1, '5': 9, '10': 'itemId'},
    {'1': 'presentation_id', '3': 3, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'slide', '3': 4, '4': 1, '5': 13, '9': 0, '10': 'slide', '17': true},
    {'1': 'restore', '3': 5, '4': 1, '5': 8, '10': 'restore'},
    {'1': 'video', '3': 6, '4': 1, '5': 8, '10': 'video'},
    {
      '1': 'seconds',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'seconds',
      '17': true
    },
    {'1': 'muted', '3': 8, '4': 1, '5': 8, '10': 'muted'},
    {'1': 'revision', '3': 9, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'presentation_revision',
      '3': 10,
      '4': 1,
      '5': 4,
      '10': 'presentationRevision'
    },
    {'1': 'returning', '3': 11, '4': 1, '5': 8, '10': 'returning'},
    {'1': 'return_item_id', '3': 12, '4': 1, '5': 9, '10': 'returnItemId'},
    {
      '1': 'return_slide',
      '3': 13,
      '4': 1,
      '5': 13,
      '9': 2,
      '10': 'returnSlide',
      '17': true
    },
    {'1': 'restarts_music', '3': 14, '4': 1, '5': 8, '10': 'restartsMusic'},
  ],
  '8': [
    {'1': '_slide'},
    {'1': '_seconds'},
    {'1': '_return_slide'},
  ],
};

/// Descriptor for `CuePreview`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cuePreviewDescriptor = $convert.base64Decode(
    'CgpDdWVQcmV2aWV3EhoKCHBvc2l0aW9uGAEgASgEUghwb3NpdGlvbhIXCgdpdGVtX2lkGAIgAS'
    'gJUgZpdGVtSWQSJwoPcHJlc2VudGF0aW9uX2lkGAMgASgJUg5wcmVzZW50YXRpb25JZBIZCgVz'
    'bGlkZRgEIAEoDUgAUgVzbGlkZYgBARIYCgdyZXN0b3JlGAUgASgIUgdyZXN0b3JlEhQKBXZpZG'
    'VvGAYgASgIUgV2aWRlbxIdCgdzZWNvbmRzGAcgASgNSAFSB3NlY29uZHOIAQESFAoFbXV0ZWQY'
    'CCABKAhSBW11dGVkEhoKCHJldmlzaW9uGAkgASgEUghyZXZpc2lvbhIzChVwcmVzZW50YXRpb2'
    '5fcmV2aXNpb24YCiABKARSFHByZXNlbnRhdGlvblJldmlzaW9uEhwKCXJldHVybmluZxgLIAEo'
    'CFIJcmV0dXJuaW5nEiQKDnJldHVybl9pdGVtX2lkGAwgASgJUgxyZXR1cm5JdGVtSWQSJgoMcm'
    'V0dXJuX3NsaWRlGA0gASgNSAJSC3JldHVyblNsaWRliAEBEiUKDnJlc3RhcnRzX211c2ljGA4g'
    'ASgIUg1yZXN0YXJ0c011c2ljQggKBl9zbGlkZUIKCghfc2Vjb25kc0IPCg1fcmV0dXJuX3NsaW'
    'Rl');

@$core.Deprecated('Use canvaSyncDescriptor instead')
const CanvaSync$json = {
  '1': 'CanvaSync',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'busy', '3': 2, '4': 1, '5': 8, '10': 'busy'},
    {'1': 'checked_at', '3': 3, '4': 1, '5': 4, '10': 'checkedAt'},
    {'1': 'updated', '3': 4, '4': 1, '5': 8, '10': 'updated'},
    {'1': 'error', '3': 5, '4': 1, '5': 9, '10': 'error'},
    {
      '1': 'transfer_percent',
      '3': 6,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'transferPercent',
      '17': true
    },
  ],
  '8': [
    {'1': '_transfer_percent'},
  ],
};

/// Descriptor for `CanvaSync`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List canvaSyncDescriptor = $convert.base64Decode(
    'CglDYW52YVN5bmMSJwoPcHJlc2VudGF0aW9uX2lkGAEgASgJUg5wcmVzZW50YXRpb25JZBISCg'
    'RidXN5GAIgASgIUgRidXN5Eh0KCmNoZWNrZWRfYXQYAyABKARSCWNoZWNrZWRBdBIYCgd1cGRh'
    'dGVkGAQgASgIUgd1cGRhdGVkEhQKBWVycm9yGAUgASgJUgVlcnJvchIuChB0cmFuc2Zlcl9wZX'
    'JjZW50GAYgASgNSABSD3RyYW5zZmVyUGVyY2VudIgBAUITChFfdHJhbnNmZXJfcGVyY2VudA==');

@$core.Deprecated('Use deckNavigationDescriptor instead')
const DeckNavigation$json = {
  '1': 'DeckNavigation',
  '2': [
    {'1': 'token', '3': 1, '4': 1, '5': 9, '10': 'token'},
    {
      '1': 'previous',
      '3': 2,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'previous',
      '17': true
    },
    {'1': 'next', '3': 3, '4': 1, '5': 13, '9': 1, '10': 'next', '17': true},
    {'1': 'page', '3': 4, '4': 1, '5': 13, '10': 'page'},
    {'1': 'pages', '3': 5, '4': 1, '5': 13, '10': 'pages'},
    {'1': 'phone_connected', '3': 6, '4': 1, '5': 8, '10': 'phoneConnected'},
    {'1': 'phone_waiting', '3': 7, '4': 1, '5': 8, '10': 'phoneWaiting'},
  ],
  '8': [
    {'1': '_previous'},
    {'1': '_next'},
  ],
};

/// Descriptor for `DeckNavigation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckNavigationDescriptor = $convert.base64Decode(
    'Cg5EZWNrTmF2aWdhdGlvbhIUCgV0b2tlbhgBIAEoCVIFdG9rZW4SHwoIcHJldmlvdXMYAiABKA'
    '1IAFIIcHJldmlvdXOIAQESFwoEbmV4dBgDIAEoDUgBUgRuZXh0iAEBEhIKBHBhZ2UYBCABKA1S'
    'BHBhZ2USFAoFcGFnZXMYBSABKA1SBXBhZ2VzEicKD3Bob25lX2Nvbm5lY3RlZBgGIAEoCFIOcG'
    'hvbmVDb25uZWN0ZWQSIwoNcGhvbmVfd2FpdGluZxgHIAEoCFIMcGhvbmVXYWl0aW5nQgsKCV9w'
    'cmV2aW91c0IHCgVfbmV4dA==');

@$core.Deprecated('Use deckPhoneDescriptor instead')
const DeckPhone$json = {
  '1': 'DeckPhone',
  '2': [
    {'1': 'token', '3': 1, '4': 1, '5': 9, '10': 'token'},
    {'1': 'stop', '3': 2, '4': 1, '5': 8, '10': 'stop'},
    {'1': 'presentation_id', '3': 4, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'local_only', '3': 3, '4': 1, '5': 8, '10': 'localOnly'},
  ],
};

/// Descriptor for `DeckPhone`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckPhoneDescriptor = $convert.base64Decode(
    'CglEZWNrUGhvbmUSFAoFdG9rZW4YASABKAlSBXRva2VuEhIKBHN0b3AYAiABKAhSBHN0b3ASJw'
    'oPcHJlc2VudGF0aW9uX2lkGAQgASgJUg5wcmVzZW50YXRpb25JZBIdCgpsb2NhbF9vbmx5GAMg'
    'ASgIUglsb2NhbE9ubHk=');

@$core.Deprecated('Use audioStateDescriptor instead')
const AudioState$json = {
  '1': 'AudioState',
  '2': [
    {'1': 'track_elapsed', '3': 1, '4': 1, '5': 1, '10': 'trackElapsed'},
    {'1': 'track_duration', '3': 2, '4': 1, '5': 1, '10': 'trackDuration'},
    {'1': 'video_sounds', '3': 3, '4': 3, '5': 9, '10': 'videoSounds'},
    {'1': 'peak_left', '3': 4, '4': 1, '5': 2, '10': 'peakLeft'},
    {'1': 'peak_right', '3': 5, '4': 1, '5': 2, '10': 'peakRight'},
    {'1': 'clip', '3': 6, '4': 1, '5': 8, '10': 'clip'},
    {'1': 'device', '3': 7, '4': 1, '5': 9, '10': 'device'},
    {'1': 'device_ok', '3': 8, '4': 1, '5': 8, '10': 'deviceOk'},
    {'1': 'device_status', '3': 9, '4': 1, '5': 9, '10': 'deviceStatus'},
    {'1': 'unheard', '3': 10, '4': 1, '5': 8, '10': 'unheard'},
  ],
};

/// Descriptor for `AudioState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioStateDescriptor = $convert.base64Decode(
    'CgpBdWRpb1N0YXRlEiMKDXRyYWNrX2VsYXBzZWQYASABKAFSDHRyYWNrRWxhcHNlZBIlCg50cm'
    'Fja19kdXJhdGlvbhgCIAEoAVINdHJhY2tEdXJhdGlvbhIhCgx2aWRlb19zb3VuZHMYAyADKAlS'
    'C3ZpZGVvU291bmRzEhsKCXBlYWtfbGVmdBgEIAEoAlIIcGVha0xlZnQSHQoKcGVha19yaWdodB'
    'gFIAEoAlIJcGVha1JpZ2h0EhIKBGNsaXAYBiABKAhSBGNsaXASFgoGZGV2aWNlGAcgASgJUgZk'
    'ZXZpY2USGwoJZGV2aWNlX29rGAggASgIUghkZXZpY2VPaxIjCg1kZXZpY2Vfc3RhdHVzGAkgAS'
    'gJUgxkZXZpY2VTdGF0dXMSGAoHdW5oZWFyZBgKIAEoCFIHdW5oZWFyZA==');

@$core.Deprecated('Use outputStateDescriptor instead')
const OutputState$json = {
  '1': 'OutputState',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'receivers', '3': 2, '4': 1, '5': 13, '10': 'receivers'},
    {'1': 'program', '3': 3, '4': 1, '5': 8, '10': 'program'},
    {'1': 'preview', '3': 4, '4': 1, '5': 8, '10': 'preview'},
    {'1': 'dropped', '3': 5, '4': 1, '5': 4, '10': 'dropped'},
    {'1': 'recent_audio_gap', '3': 6, '4': 1, '5': 4, '10': 'recentAudioGap'},
    {
      '1': 'video_overrun_permille',
      '3': 7,
      '4': 1,
      '5': 13,
      '10': 'videoOverrunPermille'
    },
    {
      '1': 'last_video_ms',
      '3': 8,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'lastVideoMs',
      '17': true
    },
    {
      '1': 'pending_video_ms',
      '3': 9,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'pendingVideoMs',
      '17': true
    },
  ],
  '8': [
    {'1': '_last_video_ms'},
    {'1': '_pending_video_ms'},
  ],
};

/// Descriptor for `OutputState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List outputStateDescriptor = $convert.base64Decode(
    'CgtPdXRwdXRTdGF0ZRIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEhwKCXJlY2VpdmVycx'
    'gCIAEoDVIJcmVjZWl2ZXJzEhgKB3Byb2dyYW0YAyABKAhSB3Byb2dyYW0SGAoHcHJldmlldxgE'
    'IAEoCFIHcHJldmlldxIYCgdkcm9wcGVkGAUgASgEUgdkcm9wcGVkEigKEHJlY2VudF9hdWRpb1'
    '9nYXAYBiABKARSDnJlY2VudEF1ZGlvR2FwEjQKFnZpZGVvX292ZXJydW5fcGVybWlsbGUYByAB'
    'KA1SFHZpZGVvT3ZlcnJ1blBlcm1pbGxlEicKDWxhc3RfdmlkZW9fbXMYCCABKA1IAFILbGFzdF'
    'ZpZGVvTXOIAQESLQoQcGVuZGluZ192aWRlb19tcxgJIAEoDUgBUg5wZW5kaW5nVmlkZW9Nc4gB'
    'AUIQCg5fbGFzdF92aWRlb19tc0ITChFfcGVuZGluZ192aWRlb19tcw==');

@$core.Deprecated('Use timerStateDescriptor instead')
const TimerState$json = {
  '1': 'TimerState',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'remaining', '3': 2, '4': 1, '5': 1, '10': 'remaining'},
    {'1': 'running', '3': 3, '4': 1, '5': 8, '10': 'running'},
  ],
};

/// Descriptor for `TimerState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List timerStateDescriptor = $convert.base64Decode(
    'CgpUaW1lclN0YXRlEhIKBG5hbWUYASABKAlSBG5hbWUSHAoJcmVtYWluaW5nGAIgASgBUglyZW'
    '1haW5pbmcSGAoHcnVubmluZxgDIAEoCFIHcnVubmluZw==');

@$core.Deprecated('Use stageLayoutStateDescriptor instead')
const StageLayoutState$json = {
  '1': 'StageLayoutState',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'layout', '3': 2, '4': 1, '5': 9, '10': 'layout'},
    {'1': 'auto', '3': 3, '4': 1, '5': 8, '10': 'auto'},
    {'1': 'picked', '3': 4, '4': 1, '5': 8, '10': 'picked'},
  ],
};

/// Descriptor for `StageLayoutState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageLayoutStateDescriptor = $convert.base64Decode(
    'ChBTdGFnZUxheW91dFN0YXRlEhsKCXNjcmVlbl9pZBgBIAEoCVIIc2NyZWVuSWQSFgoGbGF5b3'
    'V0GAIgASgJUgZsYXlvdXQSEgoEYXV0bxgDIAEoCFIEYXV0bxIWCgZwaWNrZWQYBCABKAhSBnBp'
    'Y2tlZA==');

@$core.Deprecated('Use liveCommandDescriptor instead')
const LiveCommand$json = {
  '1': 'LiveCommand',
  '2': [
    {
      '1': 'go_slide',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.GoSlide',
      '9': 0,
      '10': 'goSlide'
    },
    {
      '1': 'next',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'next'
    },
    {
      '1': 'previous',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'previous'
    },
    {
      '1': 'select_playlist',
      '3': 4,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'selectPlaylist'
    },
    {'1': 'go_item', '3': 5, '4': 1, '5': 13, '9': 0, '10': 'goItem'},
    {
      '1': 'next_item',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'nextItem'
    },
    {
      '1': 'previous_item',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'previousItem'
    },
    {
      '1': 'clear',
      '3': 8,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Layer',
      '9': 0,
      '10': 'clear'
    },
    {'1': 'set_look', '3': 9, '4': 1, '5': 9, '9': 0, '10': 'setLook'},
    {
      '1': 'set_stage_layout',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetStageLayout',
      '9': 0,
      '10': 'setStageLayout'
    },
    {
      '1': 'timer',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TimerCommand',
      '9': 0,
      '10': 'timer'
    },
    {
      '1': 'stage_message',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageMessage',
      '9': 0,
      '10': 'stageMessage'
    },
    {
      '1': 'prop',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Prop',
      '9': 0,
      '10': 'prop'
    },
    {
      '1': 'play_audio',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioItem',
      '9': 0,
      '10': 'playAudio'
    },
    {
      '1': 'undo',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'undo'
    },
    {
      '1': 'auto_look',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'autoLook'
    },
    {
      '1': 'auto_stage_layout',
      '3': 17,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'autoStageLayout'
    },
    {
      '1': 'select_rundown',
      '3': 18,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'selectRundown'
    },
    {'1': 'go_item_id', '3': 19, '4': 1, '5': 9, '9': 0, '10': 'goItemId'},
    {
      '1': 'start_over',
      '3': 20,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'startOver'
    },
    {
      '1': 'set_display_preset',
      '3': 21,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'setDisplayPreset'
    },
    {
      '1': 'auto_display_preset',
      '3': 22,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'autoDisplayPreset'
    },
    {
      '1': 'set_output_visible',
      '3': 23,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SetOutputVisible',
      '9': 0,
      '10': 'setOutputVisible'
    },
    {
      '1': 'segment_control',
      '3': 24,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentControl',
      '9': 0,
      '10': 'segmentControl'
    },
    {
      '1': 'stage_timer',
      '3': 25,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageTimerCommand',
      '9': 0,
      '10': 'stageTimer'
    },
    {
      '1': 'deck_step',
      '3': 26,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckStep',
      '9': 0,
      '10': 'deckStep'
    },
    {'1': 'standby', '3': 28, '4': 1, '5': 8, '9': 0, '10': 'standby'},
    {
      '1': 'show_background',
      '3': 29,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'showBackground'
    },
    {'1': 'go_section', '3': 30, '4': 1, '5': 9, '9': 0, '10': 'goSection'},
    {'1': 'go_number', '3': 31, '4': 1, '5': 13, '9': 0, '10': 'goNumber'},
    {
      '1': 'expected',
      '3': 27,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RundownTarget',
      '10': 'expected'
    },
  ],
  '8': [
    {'1': 'cmd'},
  ],
};

/// Descriptor for `LiveCommand`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveCommandDescriptor = $convert.base64Decode(
    'CgtMaXZlQ29tbWFuZBI4Cghnb19zbGlkZRgBIAEoCzIbLm15cHJlc2VudGVyLmFwaS52MS5Hb1'
    'NsaWRlSABSB2dvU2xpZGUSLwoEbmV4dBgCIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0'
    'eUgAUgRuZXh0EjcKCHByZXZpb3VzGAMgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SA'
    'BSCHByZXZpb3VzEikKD3NlbGVjdF9wbGF5bGlzdBgEIAEoCUgAUg5zZWxlY3RQbGF5bGlzdBIZ'
    'Cgdnb19pdGVtGAUgASgNSABSBmdvSXRlbRI4CgluZXh0X2l0ZW0YBiABKAsyGS5teXByZXNlbn'
    'Rlci5hcGkudjEuRW1wdHlIAFIIbmV4dEl0ZW0SQAoNcHJldmlvdXNfaXRlbRgHIAEoCzIZLm15'
    'cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUgxwcmV2aW91c0l0ZW0SMQoFY2xlYXIYCCABKA4yGS'
    '5teXByZXNlbnRlci5hcGkudjEuTGF5ZXJIAFIFY2xlYXISGwoIc2V0X2xvb2sYCSABKAlIAFIH'
    'c2V0TG9vaxJOChBzZXRfc3RhZ2VfbGF5b3V0GAogASgLMiIubXlwcmVzZW50ZXIuYXBpLnYxLl'
    'NldFN0YWdlTGF5b3V0SABSDnNldFN0YWdlTGF5b3V0EjgKBXRpbWVyGAsgASgLMiAubXlwcmVz'
    'ZW50ZXIuYXBpLnYxLlRpbWVyQ29tbWFuZEgAUgV0aW1lchJHCg1zdGFnZV9tZXNzYWdlGAwgAS'
    'gLMiAubXlwcmVzZW50ZXIuYXBpLnYxLlN0YWdlTWVzc2FnZUgAUgxzdGFnZU1lc3NhZ2USLgoE'
    'cHJvcBgNIAEoCzIYLm15cHJlc2VudGVyLmFwaS52MS5Qcm9wSABSBHByb3ASPgoKcGxheV9hdW'
    'RpbxgOIAEoCzIdLm15cHJlc2VudGVyLmFwaS52MS5BdWRpb0l0ZW1IAFIJcGxheUF1ZGlvEi8K'
    'BHVuZG8YDyABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdHlIAFIEdW5kbxI4CglhdXRvX2'
    'xvb2sYECABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdHlIAFIIYXV0b0xvb2sSLAoRYXV0'
    'b19zdGFnZV9sYXlvdXQYESABKAlIAFIPYXV0b1N0YWdlTGF5b3V0EicKDnNlbGVjdF9ydW5kb3'
    'duGBIgASgJSABSDXNlbGVjdFJ1bmRvd24SHgoKZ29faXRlbV9pZBgTIAEoCUgAUghnb0l0ZW1J'
    'ZBI6CgpzdGFydF9vdmVyGBQgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSCXN0YX'
    'J0T3ZlchIuChJzZXRfZGlzcGxheV9wcmVzZXQYFSABKAlIAFIQc2V0RGlzcGxheVByZXNldBJL'
    'ChNhdXRvX2Rpc3BsYXlfcHJlc2V0GBYgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SA'
    'BSEWF1dG9EaXNwbGF5UHJlc2V0ElQKEnNldF9vdXRwdXRfdmlzaWJsZRgXIAEoCzIkLm15cHJl'
    'c2VudGVyLmFwaS52MS5TZXRPdXRwdXRWaXNpYmxlSABSEHNldE91dHB1dFZpc2libGUSTQoPc2'
    'VnbWVudF9jb250cm9sGBggASgLMiIubXlwcmVzZW50ZXIuYXBpLnYxLlNlZ21lbnRDb250cm9s'
    'SABSDnNlZ21lbnRDb250cm9sEkgKC3N0YWdlX3RpbWVyGBkgASgLMiUubXlwcmVzZW50ZXIuYX'
    'BpLnYxLlN0YWdlVGltZXJDb21tYW5kSABSCnN0YWdlVGltZXISOwoJZGVja19zdGVwGBogASgL'
    'MhwubXlwcmVzZW50ZXIuYXBpLnYxLkRlY2tTdGVwSABSCGRlY2tTdGVwEhoKB3N0YW5kYnkYHC'
    'ABKAhIAFIHc3RhbmRieRJECg9zaG93X2JhY2tncm91bmQYHSABKAsyGS5teXByZXNlbnRlci5h'
    'cGkudjEuRW1wdHlIAFIOc2hvd0JhY2tncm91bmQSHwoKZ29fc2VjdGlvbhgeIAEoCUgAUglnb1'
    'NlY3Rpb24SHQoJZ29fbnVtYmVyGB8gASgNSABSCGdvTnVtYmVyEj0KCGV4cGVjdGVkGBsgASgL'
    'MiEubXlwcmVzZW50ZXIuYXBpLnYxLlJ1bmRvd25UYXJnZXRSCGV4cGVjdGVkQgUKA2NtZA==');

@$core.Deprecated('Use rundownTargetDescriptor instead')
const RundownTarget$json = {
  '1': 'RundownTarget',
  '2': [
    {'1': 'rundown_id', '3': 1, '4': 1, '5': 9, '10': 'rundownId'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {'1': 'run', '3': 3, '4': 1, '5': 13, '10': 'run'},
    {'1': 'presentation_id', '3': 4, '4': 1, '5': 9, '10': 'presentationId'},
    {
      '1': 'presentation_revision',
      '3': 5,
      '4': 1,
      '5': 4,
      '10': 'presentationRevision'
    },
    {
      '1': 'temporary_reading',
      '3': 7,
      '4': 1,
      '5': 8,
      '10': 'temporaryReading'
    },
    {
      '1': 'from_position',
      '3': 6,
      '4': 1,
      '5': 4,
      '9': 0,
      '10': 'fromPosition',
      '17': true
    },
  ],
  '8': [
    {'1': '_from_position'},
  ],
};

/// Descriptor for `RundownTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rundownTargetDescriptor = $convert.base64Decode(
    'Cg1SdW5kb3duVGFyZ2V0Eh0KCnJ1bmRvd25faWQYASABKAlSCXJ1bmRvd25JZBIaCghyZXZpc2'
    'lvbhgCIAEoBFIIcmV2aXNpb24SEAoDcnVuGAMgASgNUgNydW4SJwoPcHJlc2VudGF0aW9uX2lk'
    'GAQgASgJUg5wcmVzZW50YXRpb25JZBIzChVwcmVzZW50YXRpb25fcmV2aXNpb24YBSABKARSFH'
    'ByZXNlbnRhdGlvblJldmlzaW9uEisKEXRlbXBvcmFyeV9yZWFkaW5nGAcgASgIUhB0ZW1wb3Jh'
    'cnlSZWFkaW5nEigKDWZyb21fcG9zaXRpb24YBiABKARIAFIMZnJvbVBvc2l0aW9uiAEBQhAKDl'
    '9mcm9tX3Bvc2l0aW9u');

@$core.Deprecated('Use deckStepDescriptor instead')
const DeckStep$json = {
  '1': 'DeckStep',
  '2': [
    {'1': 'token', '3': 1, '4': 1, '5': 9, '10': 'token'},
    {'1': 'from_slide', '3': 2, '4': 1, '5': 13, '10': 'fromSlide'},
    {'1': 'previous', '3': 3, '4': 1, '5': 8, '10': 'previous'},
  ],
};

/// Descriptor for `DeckStep`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckStepDescriptor = $convert.base64Decode(
    'CghEZWNrU3RlcBIUCgV0b2tlbhgBIAEoCVIFdG9rZW4SHQoKZnJvbV9zbGlkZRgCIAEoDVIJZn'
    'JvbVNsaWRlEhoKCHByZXZpb3VzGAMgASgIUghwcmV2aW91cw==');

@$core.Deprecated('Use setOutputVisibleDescriptor instead')
const SetOutputVisible$json = {
  '1': 'SetOutputVisible',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'visible', '3': 2, '4': 1, '5': 8, '10': 'visible'},
  ],
};

/// Descriptor for `SetOutputVisible`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setOutputVisibleDescriptor = $convert.base64Decode(
    'ChBTZXRPdXRwdXRWaXNpYmxlEhsKCXNjcmVlbl9pZBgBIAEoCVIIc2NyZWVuSWQSGAoHdmlzaW'
    'JsZRgCIAEoCFIHdmlzaWJsZQ==');

@$core.Deprecated('Use audioItemDescriptor instead')
const AudioItem$json = {
  '1': 'AudioItem',
  '2': [
    {'1': 'playlist_id', '3': 1, '4': 1, '5': 9, '10': 'playlistId'},
    {'1': 'index', '3': 2, '4': 1, '5': 13, '10': 'index'},
  ],
};

/// Descriptor for `AudioItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioItemDescriptor = $convert.base64Decode(
    'CglBdWRpb0l0ZW0SHwoLcGxheWxpc3RfaWQYASABKAlSCnBsYXlsaXN0SWQSFAoFaW5kZXgYAi'
    'ABKA1SBWluZGV4');

@$core.Deprecated('Use audioChangedDescriptor instead')
const AudioChanged$json = {
  '1': 'AudioChanged',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'path', '17': true},
  ],
  '8': [
    {'1': '_path'},
  ],
};

/// Descriptor for `AudioChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioChangedDescriptor = $convert.base64Decode(
    'CgxBdWRpb0NoYW5nZWQSFwoEcGF0aBgBIAEoCUgAUgRwYXRoiAEBQgcKBV9wYXRo');

@$core.Deprecated('Use emptyDescriptor instead')
const Empty$json = {
  '1': 'Empty',
};

/// Descriptor for `Empty`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List emptyDescriptor =
    $convert.base64Decode('CgVFbXB0eQ==');

@$core.Deprecated('Use goSlideDescriptor instead')
const GoSlide$json = {
  '1': 'GoSlide',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'index', '3': 2, '4': 1, '5': 13, '10': 'index'},
    {'1': 'item', '3': 3, '4': 1, '5': 13, '9': 0, '10': 'item', '17': true},
    {'1': 'item_id', '3': 4, '4': 1, '5': 9, '10': 'itemId'},
  ],
  '8': [
    {'1': '_item'},
  ],
};

/// Descriptor for `GoSlide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List goSlideDescriptor = $convert.base64Decode(
    'CgdHb1NsaWRlEicKD3ByZXNlbnRhdGlvbl9pZBgBIAEoCVIOcHJlc2VudGF0aW9uSWQSFAoFaW'
    '5kZXgYAiABKA1SBWluZGV4EhcKBGl0ZW0YAyABKA1IAFIEaXRlbYgBARIXCgdpdGVtX2lkGAQg'
    'ASgJUgZpdGVtSWRCBwoFX2l0ZW0=');

@$core.Deprecated('Use setStageLayoutDescriptor instead')
const SetStageLayout$json = {
  '1': 'SetStageLayout',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `SetStageLayout`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setStageLayoutDescriptor = $convert.base64Decode(
    'Cg5TZXRTdGFnZUxheW91dBIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEhIKBG5hbWUYAi'
    'ABKAlSBG5hbWU=');

@$core.Deprecated('Use stageTimerStateDescriptor instead')
const StageTimerState$json = {
  '1': 'StageTimerState',
  '2': [
    {'1': 'remaining', '3': 1, '4': 1, '5': 1, '10': 'remaining'},
    {'1': 'running', '3': 2, '4': 1, '5': 8, '10': 'running'},
    {'1': 'run_id', '3': 3, '4': 1, '5': 4, '10': 'runId'},
  ],
};

/// Descriptor for `StageTimerState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageTimerStateDescriptor = $convert.base64Decode(
    'Cg9TdGFnZVRpbWVyU3RhdGUSHAoJcmVtYWluaW5nGAEgASgBUglyZW1haW5pbmcSGAoHcnVubm'
    'luZxgCIAEoCFIHcnVubmluZxIVCgZydW5faWQYAyABKARSBXJ1bklk');

@$core.Deprecated('Use stageTimerCommandDescriptor instead')
const StageTimerCommand$json = {
  '1': 'StageTimerCommand',
  '2': [
    {
      '1': 'start_seconds',
      '3': 1,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'startSeconds'
    },
    {
      '1': 'pause',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'pause'
    },
    {
      '1': 'resume',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'resume'
    },
    {
      '1': 'end',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'end'
    },
    {'1': 'run_id', '3': 5, '4': 1, '5': 4, '10': 'runId'},
  ],
  '8': [
    {'1': 'action'},
  ],
};

/// Descriptor for `StageTimerCommand`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageTimerCommandDescriptor = $convert.base64Decode(
    'ChFTdGFnZVRpbWVyQ29tbWFuZBIlCg1zdGFydF9zZWNvbmRzGAEgASgNSABSDHN0YXJ0U2Vjb2'
    '5kcxIxCgVwYXVzZRgCIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUgVwYXVzZRIz'
    'CgZyZXN1bWUYAyABKAsyGS5teXByZXNlbnRlci5hcGkudjEuRW1wdHlIAFIGcmVzdW1lEi0KA2'
    'VuZBgEIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUgNlbmQSFQoGcnVuX2lkGAUg'
    'ASgEUgVydW5JZEIICgZhY3Rpb24=');

@$core.Deprecated('Use timerCommandDescriptor instead')
const TimerCommand$json = {
  '1': 'TimerCommand',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'op',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TimerOp',
      '10': 'op'
    },
    {'1': 'seconds', '3': 3, '4': 1, '5': 1, '10': 'seconds'},
  ],
};

/// Descriptor for `TimerCommand`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List timerCommandDescriptor = $convert.base64Decode(
    'CgxUaW1lckNvbW1hbmQSEgoEbmFtZRgBIAEoCVIEbmFtZRIrCgJvcBgCIAEoDjIbLm15cHJlc2'
    'VudGVyLmFwaS52MS5UaW1lck9wUgJvcBIYCgdzZWNvbmRzGAMgASgBUgdzZWNvbmRz');

@$core.Deprecated('Use stageMessageDescriptor instead')
const StageMessage$json = {
  '1': 'StageMessage',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'text', '17': true},
  ],
  '8': [
    {'1': '_text'},
  ],
};

/// Descriptor for `StageMessage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageMessageDescriptor = $convert.base64Decode(
    'CgxTdGFnZU1lc3NhZ2USFwoEdGV4dBgBIAEoCUgAUgR0ZXh0iAEBQgcKBV90ZXh0');

@$core.Deprecated('Use propDescriptor instead')
const Prop$json = {
  '1': 'Prop',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'on', '3': 2, '4': 1, '5': 8, '10': 'on'},
    {
      '1': 'graphic',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveGraphic',
      '10': 'graphic'
    },
  ],
};

/// Descriptor for `Prop`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List propDescriptor = $convert.base64Decode(
    'CgRQcm9wEhIKBG5hbWUYASABKAlSBG5hbWUSDgoCb24YAiABKAhSAm9uEjkKB2dyYXBoaWMYAy'
    'ABKAsyHy5teXByZXNlbnRlci5hcGkudjEuTGl2ZUdyYXBoaWNSB2dyYXBoaWM=');

@$core.Deprecated('Use liveGraphicDescriptor instead')
const LiveGraphic$json = {
  '1': 'LiveGraphic',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'headline', '3': 2, '4': 1, '5': 9, '10': 'headline'},
    {'1': 'detail', '3': 3, '4': 1, '5': 9, '10': 'detail'},
    {'1': 'sermon', '3': 4, '4': 1, '5': 8, '10': 'sermon'},
    {'1': 'seconds', '3': 5, '4': 1, '5': 13, '10': 'seconds'},
    {'1': 'take_id', '3': 6, '4': 1, '5': 9, '10': 'takeId'},
    {'1': 'top', '3': 7, '4': 1, '5': 8, '10': 'top'},
  ],
};

/// Descriptor for `LiveGraphic`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveGraphicDescriptor = $convert.base64Decode(
    'CgtMaXZlR3JhcGhpYxIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEhoKCGhlYWRsaW5lGA'
    'IgASgJUghoZWFkbGluZRIWCgZkZXRhaWwYAyABKAlSBmRldGFpbBIWCgZzZXJtb24YBCABKAhS'
    'BnNlcm1vbhIYCgdzZWNvbmRzGAUgASgNUgdzZWNvbmRzEhcKB3Rha2VfaWQYBiABKAlSBnRha2'
    'VJZBIQCgN0b3AYByABKAhSA3RvcA==');

@$core.Deprecated('Use listPresentationsDescriptor instead')
const ListPresentations$json = {
  '1': 'ListPresentations',
};

/// Descriptor for `ListPresentations`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPresentationsDescriptor =
    $convert.base64Decode('ChFMaXN0UHJlc2VudGF0aW9ucw==');

@$core.Deprecated('Use presentationListDescriptor instead')
const PresentationList$json = {
  '1': 'PresentationList',
  '2': [
    {
      '1': 'items',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationSummary',
      '10': 'items'
    },
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
  ],
};

/// Descriptor for `PresentationList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationListDescriptor = $convert.base64Decode(
    'ChBQcmVzZW50YXRpb25MaXN0Ej0KBWl0ZW1zGAEgAygLMicubXlwcmVzZW50ZXIuYXBpLnYxLl'
    'ByZXNlbnRhdGlvblN1bW1hcnlSBWl0ZW1zEhAKA3NlcRgCIAEoBFIDc2Vx');

@$core.Deprecated('Use presentationSummaryDescriptor instead')
const PresentationSummary$json = {
  '1': 'PresentationSummary',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'library', '3': 3, '4': 1, '5': 9, '10': 'library'},
    {'1': 'revision', '3': 4, '4': 1, '5': 4, '10': 'revision'},
    {'1': 'slides', '3': 5, '4': 1, '5': 13, '10': 'slides'},
    {'1': 'lyrics_unchecked', '3': 6, '4': 1, '5': 8, '10': 'lyricsUnchecked'},
    {'1': 'google_slides', '3': 7, '4': 1, '5': 8, '10': 'googleSlides'},
    {'1': 'languages', '3': 8, '4': 3, '5': 9, '10': 'languages'},
  ],
};

/// Descriptor for `PresentationSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationSummaryDescriptor = $convert.base64Decode(
    'ChNQcmVzZW50YXRpb25TdW1tYXJ5Eg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW'
    '1lEhgKB2xpYnJhcnkYAyABKAlSB2xpYnJhcnkSGgoIcmV2aXNpb24YBCABKARSCHJldmlzaW9u'
    'EhYKBnNsaWRlcxgFIAEoDVIGc2xpZGVzEikKEGx5cmljc191bmNoZWNrZWQYBiABKAhSD2x5cm'
    'ljc1VuY2hlY2tlZBIjCg1nb29nbGVfc2xpZGVzGAcgASgIUgxnb29nbGVTbGlkZXMSHAoJbGFu'
    'Z3VhZ2VzGAggAygJUglsYW5ndWFnZXM=');

@$core.Deprecated('Use getPresentationDescriptor instead')
const GetPresentation$json = {
  '1': 'GetPresentation',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `GetPresentation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPresentationDescriptor =
    $convert.base64Decode('Cg9HZXRQcmVzZW50YXRpb24SDgoCaWQYASABKAlSAmlk');

@$core.Deprecated('Use presentationDocDescriptor instead')
const PresentationDoc$json = {
  '1': 'PresentationDoc',
  '2': [
    {
      '1': 'presentation',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Presentation',
      '10': 'presentation'
    },
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
  ],
};

/// Descriptor for `PresentationDoc`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationDocDescriptor = $convert.base64Decode(
    'Cg9QcmVzZW50YXRpb25Eb2MSRAoMcHJlc2VudGF0aW9uGAEgASgLMiAubXlwcmVzZW50ZXIuYX'
    'BpLnYxLlByZXNlbnRhdGlvblIMcHJlc2VudGF0aW9uEhoKCHJldmlzaW9uGAIgASgEUghyZXZp'
    'c2lvbg==');

@$core.Deprecated('Use getPlaylistsDescriptor instead')
const GetPlaylists$json = {
  '1': 'GetPlaylists',
};

/// Descriptor for `GetPlaylists`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getPlaylistsDescriptor =
    $convert.base64Decode('CgxHZXRQbGF5bGlzdHM=');

@$core.Deprecated('Use playlistListDescriptor instead')
const PlaylistList$json = {
  '1': 'PlaylistList',
  '2': [
    {
      '1': 'items',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistNode',
      '10': 'items'
    },
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
  ],
};

/// Descriptor for `PlaylistList`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistListDescriptor = $convert.base64Decode(
    'CgxQbGF5bGlzdExpc3QSNgoFaXRlbXMYASADKAsyIC5teXByZXNlbnRlci5hcGkudjEuUGxheW'
    'xpc3ROb2RlUgVpdGVtcxIQCgNzZXEYAiABKARSA3NlcQ==');

@$core.Deprecated('Use editPresentationDescriptor instead')
const EditPresentation$json = {
  '1': 'EditPresentation',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'base_revision', '3': 2, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'ops',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationOp',
      '10': 'ops'
    },
    {
      '1': 'confirm_meaning_change',
      '3': 4,
      '4': 1,
      '5': 8,
      '10': 'confirmMeaningChange'
    },
    {
      '1': 'protect_live_lyrics',
      '3': 5,
      '4': 1,
      '5': 8,
      '10': 'protectLiveLyrics'
    },
    {
      '1': 'save_lyrics_for_next_take',
      '3': 6,
      '4': 1,
      '5': 8,
      '10': 'saveLyricsForNextTake'
    },
    {'1': 'deleted_slide_ids', '3': 7, '4': 3, '5': 9, '10': 'deletedSlideIds'},
  ],
};

/// Descriptor for `EditPresentation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editPresentationDescriptor = $convert.base64Decode(
    'ChBFZGl0UHJlc2VudGF0aW9uEg4KAmlkGAEgASgJUgJpZBIjCg1iYXNlX3JldmlzaW9uGAIgAS'
    'gEUgxiYXNlUmV2aXNpb24SNAoDb3BzGAMgAygLMiIubXlwcmVzZW50ZXIuYXBpLnYxLlByZXNl'
    'bnRhdGlvbk9wUgNvcHMSNAoWY29uZmlybV9tZWFuaW5nX2NoYW5nZRgEIAEoCFIUY29uZmlybU'
    '1lYW5pbmdDaGFuZ2USLgoTcHJvdGVjdF9saXZlX2x5cmljcxgFIAEoCFIRcHJvdGVjdExpdmVM'
    'eXJpY3MSOAoZc2F2ZV9seXJpY3NfZm9yX25leHRfdGFrZRgGIAEoCFIVc2F2ZUx5cmljc0Zvck'
    '5leHRUYWtlEioKEWRlbGV0ZWRfc2xpZGVfaWRzGAcgAygJUg9kZWxldGVkU2xpZGVJZHM=');

@$core.Deprecated('Use presentationOpDescriptor instead')
const PresentationOp$json = {
  '1': 'PresentationOp',
  '2': [
    {'1': 'set_name', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'setName'},
    {
      '1': 'set_slide_text',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideText',
      '9': 0,
      '10': 'setSlideText'
    },
    {
      '1': 'set_slide_notes',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideNotes',
      '9': 0,
      '10': 'setSlideNotes'
    },
    {
      '1': 'set_slide_label',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideLabel',
      '9': 0,
      '10': 'setSlideLabel'
    },
    {
      '1': 'set_slide_enabled',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideEnabled',
      '9': 0,
      '10': 'setSlideEnabled'
    },
    {
      '1': 'select_arrangement',
      '3': 6,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'selectArrangement'
    },
    {'1': 'set_verified', '3': 7, '4': 1, '5': 8, '9': 0, '10': 'setVerified'},
    {
      '1': 'undo_corrections',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.UndoCorrections',
      '9': 0,
      '10': 'undoCorrections'
    },
    {
      '1': 'apply_suggestion',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '9': 0,
      '10': 'applySuggestion'
    },
    {
      '1': 'set_reference',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricReference',
      '9': 0,
      '10': 'setReference'
    },
    {
      '1': 'reject_suggestion',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '9': 0,
      '10': 'rejectSuggestion'
    },
    {
      '1': 'set_slide_elements',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideElements',
      '9': 0,
      '10': 'setSlideElements'
    },
    {
      '1': 'rename_lyric_section',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricSectionRename',
      '9': 0,
      '10': 'renameLyricSection'
    },
    {
      '1': 'replace',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Presentation',
      '9': 0,
      '10': 'replace'
    },
    {
      '1': 'delete',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'delete'
    },
    {
      '1': 'lyrics_checked',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'lyricsChecked'
    },
  ],
  '8': [
    {'1': 'op'},
  ],
};

/// Descriptor for `PresentationOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationOpDescriptor = $convert.base64Decode(
    'Cg5QcmVzZW50YXRpb25PcBIbCghzZXRfbmFtZRgBIAEoCUgAUgdzZXROYW1lEkUKDnNldF9zbG'
    'lkZV90ZXh0GAIgASgLMh0ubXlwcmVzZW50ZXIuYXBpLnYxLlNsaWRlVGV4dEgAUgxzZXRTbGlk'
    'ZVRleHQSSAoPc2V0X3NsaWRlX25vdGVzGAMgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlNsaW'
    'RlTm90ZXNIAFINc2V0U2xpZGVOb3RlcxJICg9zZXRfc2xpZGVfbGFiZWwYBCABKAsyHi5teXBy'
    'ZXNlbnRlci5hcGkudjEuU2xpZGVMYWJlbEgAUg1zZXRTbGlkZUxhYmVsEk4KEXNldF9zbGlkZV'
    '9lbmFibGVkGAUgASgLMiAubXlwcmVzZW50ZXIuYXBpLnYxLlNsaWRlRW5hYmxlZEgAUg9zZXRT'
    'bGlkZUVuYWJsZWQSLwoSc2VsZWN0X2FycmFuZ2VtZW50GAYgASgJSABSEXNlbGVjdEFycmFuZ2'
    'VtZW50EiMKDHNldF92ZXJpZmllZBgHIAEoCEgAUgtzZXRWZXJpZmllZBJQChB1bmRvX2NvcnJl'
    'Y3Rpb25zGAggASgLMiMubXlwcmVzZW50ZXIuYXBpLnYxLlVuZG9Db3JyZWN0aW9uc0gAUg91bm'
    'RvQ29ycmVjdGlvbnMSSwoQYXBwbHlfc3VnZ2VzdGlvbhgJIAEoCzIeLm15cHJlc2VudGVyLmFw'
    'aS52MS5Db3JyZWN0aW9uSABSD2FwcGx5U3VnZ2VzdGlvbhJJCg1zZXRfcmVmZXJlbmNlGAogAS'
    'gLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkx5cmljUmVmZXJlbmNlSABSDHNldFJlZmVyZW5jZRJN'
    'ChFyZWplY3Rfc3VnZ2VzdGlvbhgLIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5Db3JyZWN0aW'
    '9uSABSEHJlamVjdFN1Z2dlc3Rpb24SUQoSc2V0X3NsaWRlX2VsZW1lbnRzGAwgASgLMiEubXlw'
    'cmVzZW50ZXIuYXBpLnYxLlNsaWRlRWxlbWVudHNIAFIQc2V0U2xpZGVFbGVtZW50cxJaChRyZW'
    '5hbWVfbHlyaWNfc2VjdGlvbhgNIAEoCzImLm15cHJlc2VudGVyLmFwaS52MS5MeXJpY1NlY3Rp'
    'b25SZW5hbWVIAFIScmVuYW1lTHlyaWNTZWN0aW9uEjwKB3JlcGxhY2UYDyABKAsyIC5teXByZX'
    'NlbnRlci5hcGkudjEuUHJlc2VudGF0aW9uSABSB3JlcGxhY2USMwoGZGVsZXRlGBAgASgLMhku'
    'bXlwcmVzZW50ZXIuYXBpLnYxLkVtcHR5SABSBmRlbGV0ZRJCCg5seXJpY3NfY2hlY2tlZBgRIA'
    'EoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eUgAUg1seXJpY3NDaGVja2VkQgQKAm9w');

@$core.Deprecated('Use correctionDescriptor instead')
const Correction$json = {
  '1': 'Correction',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 4, '10': 'id'},
    {'1': 'slide_id', '3': 2, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'element', '3': 3, '4': 1, '5': 13, '10': 'element'},
    {'1': 'rule', '3': 4, '4': 1, '5': 9, '10': 'rule'},
    {'1': 'at', '3': 5, '4': 1, '5': 13, '10': 'at'},
    {'1': 'before', '3': 6, '4': 1, '5': 9, '10': 'before'},
    {'1': 'after', '3': 7, '4': 1, '5': 9, '10': 'after'},
    {'1': 'auto', '3': 8, '4': 1, '5': 8, '10': 'auto'},
    {'1': 'decided_by', '3': 9, '4': 1, '5': 9, '10': 'decidedBy'},
    {'1': 'private', '3': 10, '4': 1, '5': 8, '10': 'private'},
  ],
};

/// Descriptor for `Correction`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List correctionDescriptor = $convert.base64Decode(
    'CgpDb3JyZWN0aW9uEg4KAmlkGAEgASgEUgJpZBIZCghzbGlkZV9pZBgCIAEoCVIHc2xpZGVJZB'
    'IYCgdlbGVtZW50GAMgASgNUgdlbGVtZW50EhIKBHJ1bGUYBCABKAlSBHJ1bGUSDgoCYXQYBSAB'
    'KA1SAmF0EhYKBmJlZm9yZRgGIAEoCVIGYmVmb3JlEhQKBWFmdGVyGAcgASgJUgVhZnRlchISCg'
    'RhdXRvGAggASgIUgRhdXRvEh0KCmRlY2lkZWRfYnkYCSABKAlSCWRlY2lkZWRCeRIYCgdwcml2'
    'YXRlGAogASgIUgdwcml2YXRl');

@$core.Deprecated('Use undoCorrectionsDescriptor instead')
const UndoCorrections$json = {
  '1': 'UndoCorrections',
  '2': [
    {'1': 'ids', '3': 1, '4': 3, '5': 4, '10': 'ids'},
  ],
};

/// Descriptor for `UndoCorrections`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List undoCorrectionsDescriptor =
    $convert.base64Decode('Cg9VbmRvQ29ycmVjdGlvbnMSEAoDaWRzGAEgAygEUgNpZHM=');

@$core.Deprecated('Use lyricReferenceDescriptor instead')
const LyricReference$json = {
  '1': 'LyricReference',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'keep', '3': 2, '4': 3, '5': 9, '10': 'keep'},
    {
      '1': 'prefer',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.WordForm',
      '10': 'prefer'
    },
  ],
};

/// Descriptor for `LyricReference`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricReferenceDescriptor = $convert.base64Decode(
    'Cg5MeXJpY1JlZmVyZW5jZRIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRISCgRrZWVwGAIgAygJUg'
    'RrZWVwEjQKBnByZWZlchgDIAMoCzIcLm15cHJlc2VudGVyLmFwaS52MS5Xb3JkRm9ybVIGcHJl'
    'ZmVy');

@$core.Deprecated('Use wordFormDescriptor instead')
const WordForm$json = {
  '1': 'WordForm',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 9, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 9, '10': 'to'},
  ],
};

/// Descriptor for `WordForm`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List wordFormDescriptor = $convert.base64Decode(
    'CghXb3JkRm9ybRISCgRmcm9tGAEgASgJUgRmcm9tEg4KAnRvGAIgASgJUgJ0bw==');

@$core.Deprecated('Use getSuggestionsDescriptor instead')
const GetSuggestions$json = {
  '1': 'GetSuggestions',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
  ],
};

/// Descriptor for `GetSuggestions`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSuggestionsDescriptor = $convert.base64Decode(
    'Cg5HZXRTdWdnZXN0aW9ucxInCg9wcmVzZW50YXRpb25faWQYASABKAlSDnByZXNlbnRhdGlvbk'
    'lk');

@$core.Deprecated('Use suggestionsDescriptor instead')
const Suggestions$json = {
  '1': 'Suggestions',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'items',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Correction',
      '10': 'items'
    },
  ],
};

/// Descriptor for `Suggestions`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List suggestionsDescriptor = $convert.base64Decode(
    'CgtTdWdnZXN0aW9ucxInCg9wcmVzZW50YXRpb25faWQYASABKAlSDnByZXNlbnRhdGlvbklkEh'
    'oKCHJldmlzaW9uGAIgASgEUghyZXZpc2lvbhI0CgVpdGVtcxgDIAMoCzIeLm15cHJlc2VudGVy'
    'LmFwaS52MS5Db3JyZWN0aW9uUgVpdGVtcw==');

@$core.Deprecated('Use slideTextDescriptor instead')
const SlideText$json = {
  '1': 'SlideText',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'element', '3': 2, '4': 1, '5': 13, '10': 'element'},
    {'1': 'text', '3': 3, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `SlideText`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideTextDescriptor = $convert.base64Decode(
    'CglTbGlkZVRleHQSGQoIc2xpZGVfaWQYASABKAlSB3NsaWRlSWQSGAoHZWxlbWVudBgCIAEoDV'
    'IHZWxlbWVudBISCgR0ZXh0GAMgASgJUgR0ZXh0');

@$core.Deprecated('Use slideElementsDescriptor instead')
const SlideElements$json = {
  '1': 'SlideElements',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {
      '1': 'elements',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Element',
      '10': 'elements'
    },
  ],
};

/// Descriptor for `SlideElements`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideElementsDescriptor = $convert.base64Decode(
    'Cg1TbGlkZUVsZW1lbnRzEhkKCHNsaWRlX2lkGAEgASgJUgdzbGlkZUlkEjcKCGVsZW1lbnRzGA'
    'IgAygLMhsubXlwcmVzZW50ZXIuYXBpLnYxLkVsZW1lbnRSCGVsZW1lbnRz');

@$core.Deprecated('Use slideNotesDescriptor instead')
const SlideNotes$json = {
  '1': 'SlideNotes',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'notes', '3': 2, '4': 1, '5': 9, '10': 'notes'},
  ],
};

/// Descriptor for `SlideNotes`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideNotesDescriptor = $convert.base64Decode(
    'CgpTbGlkZU5vdGVzEhkKCHNsaWRlX2lkGAEgASgJUgdzbGlkZUlkEhQKBW5vdGVzGAIgASgJUg'
    'Vub3Rlcw==');

@$core.Deprecated('Use slideLabelDescriptor instead')
const SlideLabel$json = {
  '1': 'SlideLabel',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
  ],
};

/// Descriptor for `SlideLabel`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideLabelDescriptor = $convert.base64Decode(
    'CgpTbGlkZUxhYmVsEhkKCHNsaWRlX2lkGAEgASgJUgdzbGlkZUlkEhQKBWxhYmVsGAIgASgJUg'
    'VsYWJlbA==');

@$core.Deprecated('Use slideEnabledDescriptor instead')
const SlideEnabled$json = {
  '1': 'SlideEnabled',
  '2': [
    {'1': 'slide_id', '3': 1, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'enabled', '3': 2, '4': 1, '5': 8, '10': 'enabled'},
  ],
};

/// Descriptor for `SlideEnabled`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideEnabledDescriptor = $convert.base64Decode(
    'CgxTbGlkZUVuYWJsZWQSGQoIc2xpZGVfaWQYASABKAlSB3NsaWRlSWQSGAoHZW5hYmxlZBgCIA'
    'EoCFIHZW5hYmxlZA==');

@$core.Deprecated('Use editPlaylistDescriptor instead')
const EditPlaylist$json = {
  '1': 'EditPlaylist',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'base_revision', '3': 2, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'ops',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistOp',
      '10': 'ops'
    },
  ],
};

/// Descriptor for `EditPlaylist`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editPlaylistDescriptor = $convert.base64Decode(
    'CgxFZGl0UGxheWxpc3QSDgoCaWQYASABKAlSAmlkEiMKDWJhc2VfcmV2aXNpb24YAiABKARSDG'
    'Jhc2VSZXZpc2lvbhIwCgNvcHMYAyADKAsyHi5teXByZXNlbnRlci5hcGkudjEuUGxheWxpc3RP'
    'cFIDb3Bz');

@$core.Deprecated('Use playlistOpDescriptor instead')
const PlaylistOp$json = {
  '1': 'PlaylistOp',
  '2': [
    {'1': 'rename', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'rename'},
    {
      '1': 'insert',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ItemInsert',
      '9': 0,
      '10': 'insert'
    },
    {'1': 'remove', '3': 3, '4': 1, '5': 13, '9': 0, '10': 'remove'},
    {
      '1': 'move',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ItemMove',
      '9': 0,
      '10': 'move'
    },
    {
      '1': 'set',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ItemInsert',
      '9': 0,
      '10': 'set'
    },
  ],
  '8': [
    {'1': 'op'},
  ],
};

/// Descriptor for `PlaylistOp`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistOpDescriptor = $convert.base64Decode(
    'CgpQbGF5bGlzdE9wEhgKBnJlbmFtZRgBIAEoCUgAUgZyZW5hbWUSOAoGaW5zZXJ0GAIgASgLMh'
    '4ubXlwcmVzZW50ZXIuYXBpLnYxLkl0ZW1JbnNlcnRIAFIGaW5zZXJ0EhgKBnJlbW92ZRgDIAEo'
    'DUgAUgZyZW1vdmUSMgoEbW92ZRgEIAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS5JdGVtTW92ZU'
    'gAUgRtb3ZlEjIKA3NldBgFIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5JdGVtSW5zZXJ0SABS'
    'A3NldEIECgJvcA==');

@$core.Deprecated('Use itemInsertDescriptor instead')
const ItemInsert$json = {
  '1': 'ItemInsert',
  '2': [
    {'1': 'index', '3': 1, '4': 1, '5': 13, '10': 'index'},
    {
      '1': 'item',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistItem',
      '10': 'item'
    },
  ],
};

/// Descriptor for `ItemInsert`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List itemInsertDescriptor = $convert.base64Decode(
    'CgpJdGVtSW5zZXJ0EhQKBWluZGV4GAEgASgNUgVpbmRleBI0CgRpdGVtGAIgASgLMiAubXlwcm'
    'VzZW50ZXIuYXBpLnYxLlBsYXlsaXN0SXRlbVIEaXRlbQ==');

@$core.Deprecated('Use itemMoveDescriptor instead')
const ItemMove$json = {
  '1': 'ItemMove',
  '2': [
    {'1': 'from', '3': 1, '4': 1, '5': 13, '10': 'from'},
    {'1': 'to', '3': 2, '4': 1, '5': 13, '10': 'to'},
  ],
};

/// Descriptor for `ItemMove`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List itemMoveDescriptor = $convert.base64Decode(
    'CghJdGVtTW92ZRISCgRmcm9tGAEgASgNUgRmcm9tEg4KAnRvGAIgASgNUgJ0bw==');

@$core.Deprecated('Use playlistNodeDescriptor instead')
const PlaylistNode$json = {
  '1': 'PlaylistNode',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'revision', '3': 3, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'children',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistNode',
      '10': 'children'
    },
    {
      '1': 'items',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PlaylistItem',
      '10': 'items'
    },
  ],
};

/// Descriptor for `PlaylistNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistNodeDescriptor = $convert.base64Decode(
    'CgxQbGF5bGlzdE5vZGUSDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGgoIcm'
    'V2aXNpb24YAyABKARSCHJldmlzaW9uEjwKCGNoaWxkcmVuGAQgAygLMiAubXlwcmVzZW50ZXIu'
    'YXBpLnYxLlBsYXlsaXN0Tm9kZVIIY2hpbGRyZW4SNgoFaXRlbXMYBSADKAsyIC5teXByZXNlbn'
    'Rlci5hcGkudjEuUGxheWxpc3RJdGVtUgVpdGVtcw==');

@$core.Deprecated('Use playlistItemDescriptor instead')
const PlaylistItem$json = {
  '1': 'PlaylistItem',
  '2': [
    {
      '1': 'presentation',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationItem',
      '9': 0,
      '10': 'presentation'
    },
    {
      '1': 'media',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaItem',
      '9': 0,
      '10': 'media'
    },
    {'1': 'header', '3': 3, '4': 1, '5': 9, '9': 0, '10': 'header'},
    {'1': 'placeholder', '3': 4, '4': 1, '5': 9, '9': 0, '10': 'placeholder'},
    {'1': 'cue', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'cue'},
    {'1': 'stage_note', '3': 6, '4': 1, '5': 9, '9': 0, '10': 'stageNote'},
    {'1': 'laptop', '3': 8, '4': 1, '5': 9, '9': 0, '10': 'laptop'},
    {'1': 'operator_note', '3': 7, '4': 1, '5': 9, '10': 'operatorNote'},
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `PlaylistItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List playlistItemDescriptor = $convert.base64Decode(
    'CgxQbGF5bGlzdEl0ZW0SSgoMcHJlc2VudGF0aW9uGAEgASgLMiQubXlwcmVzZW50ZXIuYXBpLn'
    'YxLlByZXNlbnRhdGlvbkl0ZW1IAFIMcHJlc2VudGF0aW9uEjUKBW1lZGlhGAIgASgLMh0ubXlw'
    'cmVzZW50ZXIuYXBpLnYxLk1lZGlhSXRlbUgAUgVtZWRpYRIYCgZoZWFkZXIYAyABKAlIAFIGaG'
    'VhZGVyEiIKC3BsYWNlaG9sZGVyGAQgASgJSABSC3BsYWNlaG9sZGVyEhIKA2N1ZRgFIAEoCUgA'
    'UgNjdWUSHwoKc3RhZ2Vfbm90ZRgGIAEoCUgAUglzdGFnZU5vdGUSGAoGbGFwdG9wGAggASgJSA'
    'BSBmxhcHRvcBIjCg1vcGVyYXRvcl9ub3RlGAcgASgJUgxvcGVyYXRvck5vdGVCBgoEa2luZA==');

@$core.Deprecated('Use presentationItemDescriptor instead')
const PresentationItem$json = {
  '1': 'PresentationItem',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'presentation_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'presentationId',
      '17': true
    },
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'arrangement',
      '3': 4,
      '4': 1,
      '5': 9,
      '9': 1,
      '10': 'arrangement',
      '17': true
    },
    {'1': 'group_order', '3': 5, '4': 3, '5': 9, '10': 'groupOrder'},
    {
      '1': 'background_path',
      '3': 6,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'backgroundPath',
      '17': true
    },
    {
      '1': 'display_preset_id',
      '3': 7,
      '4': 1,
      '5': 9,
      '9': 3,
      '10': 'displayPresetId',
      '17': true
    },
    {
      '1': 'display_override',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'displayOverride'
    },
    {
      '1': 'timing',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.CardTiming',
      '10': 'timing'
    },
    {
      '1': 'slide_range',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SlideRange',
      '10': 'slideRange'
    },
  ],
  '8': [
    {'1': '_presentation_id'},
    {'1': '_arrangement'},
    {'1': '_background_path'},
    {'1': '_display_preset_id'},
  ],
};

/// Descriptor for `PresentationItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationItemDescriptor = $convert.base64Decode(
    'ChBQcmVzZW50YXRpb25JdGVtEhIKBG5hbWUYASABKAlSBG5hbWUSLAoPcHJlc2VudGF0aW9uX2'
    'lkGAIgASgJSABSDnByZXNlbnRhdGlvbklkiAEBEhIKBHBhdGgYAyABKAlSBHBhdGgSJQoLYXJy'
    'YW5nZW1lbnQYBCABKAlIAVILYXJyYW5nZW1lbnSIAQESHwoLZ3JvdXBfb3JkZXIYBSADKAlSCm'
    'dyb3VwT3JkZXISLAoPYmFja2dyb3VuZF9wYXRoGAYgASgJSAJSDmJhY2tncm91bmRQYXRoiAEB'
    'Ei8KEWRpc3BsYXlfcHJlc2V0X2lkGAcgASgJSANSD2Rpc3BsYXlQcmVzZXRJZIgBARJMChBkaX'
    'NwbGF5X292ZXJyaWRlGAggASgLMiEubXlwcmVzZW50ZXIuYXBpLnYxLkRpc3BsYXlQcmVzZXRS'
    'D2Rpc3BsYXlPdmVycmlkZRI2CgZ0aW1pbmcYCiABKAsyHi5teXByZXNlbnRlci5hcGkudjEuQ2'
    'FyZFRpbWluZ1IGdGltaW5nEj8KC3NsaWRlX3JhbmdlGAkgASgLMh4ubXlwcmVzZW50ZXIuYXBp'
    'LnYxLlNsaWRlUmFuZ2VSCnNsaWRlUmFuZ2VCEgoQX3ByZXNlbnRhdGlvbl9pZEIOCgxfYXJyYW'
    '5nZW1lbnRCEgoQX2JhY2tncm91bmRfcGF0aEIUChJfZGlzcGxheV9wcmVzZXRfaWQ=');

@$core.Deprecated('Use slideRangeDescriptor instead')
const SlideRange$json = {
  '1': 'SlideRange',
  '2': [
    {
      '1': 'first_slide_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'firstSlideId',
      '17': true
    },
    {
      '1': 'last_slide_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 1,
      '10': 'lastSlideId',
      '17': true
    },
    {
      '1': 'verses',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.VerseBreaks',
      '10': 'verses'
    },
    {'1': 'slide_order', '3': 4, '4': 3, '5': 9, '10': 'slideOrder'},
  ],
  '8': [
    {'1': '_first_slide_id'},
    {'1': '_last_slide_id'},
  ],
};

/// Descriptor for `SlideRange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideRangeDescriptor = $convert.base64Decode(
    'CgpTbGlkZVJhbmdlEikKDmZpcnN0X3NsaWRlX2lkGAEgASgJSABSDGZpcnN0U2xpZGVJZIgBAR'
    'InCg1sYXN0X3NsaWRlX2lkGAIgASgJSAFSC2xhc3RTbGlkZUlkiAEBEjcKBnZlcnNlcxgDIAMo'
    'CzIfLm15cHJlc2VudGVyLmFwaS52MS5WZXJzZUJyZWFrc1IGdmVyc2VzEh8KC3NsaWRlX29yZG'
    'VyGAQgAygJUgpzbGlkZU9yZGVyQhEKD19maXJzdF9zbGlkZV9pZEIQCg5fbGFzdF9zbGlkZV9p'
    'ZA==');

@$core.Deprecated('Use verseBreaksDescriptor instead')
const VerseBreaks$json = {
  '1': 'VerseBreaks',
  '2': [
    {'1': 'first_slide_id', '3': 1, '4': 1, '5': 9, '10': 'firstSlideId'},
    {'1': 'source_slides', '3': 2, '4': 1, '5': 13, '10': 'sourceSlides'},
    {'1': 'after_characters', '3': 3, '4': 3, '5': 13, '10': 'afterCharacters'},
  ],
};

/// Descriptor for `VerseBreaks`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List verseBreaksDescriptor = $convert.base64Decode(
    'CgtWZXJzZUJyZWFrcxIkCg5maXJzdF9zbGlkZV9pZBgBIAEoCVIMZmlyc3RTbGlkZUlkEiMKDX'
    'NvdXJjZV9zbGlkZXMYAiABKA1SDHNvdXJjZVNsaWRlcxIpChBhZnRlcl9jaGFyYWN0ZXJzGAMg'
    'AygNUg9hZnRlckNoYXJhY3RlcnM=');

@$core.Deprecated('Use mediaItemDescriptor instead')
const MediaItem$json = {
  '1': 'MediaItem',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
    {'1': 'standalone', '3': 3, '4': 1, '5': 8, '10': 'standalone'},
    {
      '1': 'playback',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaPlayback',
      '10': 'playback'
    },
    {
      '1': 'display_preset_id',
      '3': 5,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'displayPresetId',
      '17': true
    },
    {
      '1': 'display_override',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayPreset',
      '10': 'displayOverride'
    },
  ],
  '8': [
    {'1': '_display_preset_id'},
  ],
};

/// Descriptor for `MediaItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaItemDescriptor = $convert.base64Decode(
    'CglNZWRpYUl0ZW0SEgoEbmFtZRgBIAEoCVIEbmFtZRISCgRwYXRoGAIgASgJUgRwYXRoEh4KCn'
    'N0YW5kYWxvbmUYAyABKAhSCnN0YW5kYWxvbmUSPQoIcGxheWJhY2sYBCABKAsyIS5teXByZXNl'
    'bnRlci5hcGkudjEuTWVkaWFQbGF5YmFja1IIcGxheWJhY2sSLwoRZGlzcGxheV9wcmVzZXRfaW'
    'QYBSABKAlIAFIPZGlzcGxheVByZXNldElkiAEBEkwKEGRpc3BsYXlfb3ZlcnJpZGUYBiABKAsy'
    'IS5teXByZXNlbnRlci5hcGkudjEuRGlzcGxheVByZXNldFIPZGlzcGxheU92ZXJyaWRlQhQKEl'
    '9kaXNwbGF5X3ByZXNldF9pZA==');

@$core.Deprecated('Use mediaPlaybackDescriptor instead')
const MediaPlayback$json = {
  '1': 'MediaPlayback',
  '2': [
    {'1': 'fill', '3': 1, '4': 1, '5': 8, '10': 'fill'},
    {'1': 'start_ms', '3': 2, '4': 1, '5': 13, '10': 'startMs'},
    {'1': 'end_ms', '3': 3, '4': 1, '5': 13, '9': 0, '10': 'endMs', '17': true},
    {
      '1': 'on_end',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.MediaEnd',
      '10': 'onEnd'
    },
    {
      '1': 'volume_percent',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'volumePercent',
      '17': true
    },
    {
      '1': 'pause_music',
      '3': 8,
      '4': 1,
      '5': 8,
      '9': 2,
      '10': 'pauseMusic',
      '17': true
    },
    {
      '1': 'image_seconds',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 3,
      '10': 'imageSeconds',
      '17': true
    },
    {
      '1': 'audio_fade_ms',
      '3': 6,
      '4': 1,
      '5': 13,
      '9': 4,
      '10': 'audioFadeMs',
      '17': true
    },
  ],
  '8': [
    {'1': '_end_ms'},
    {'1': '_volume_percent'},
    {'1': '_pause_music'},
    {'1': '_image_seconds'},
    {'1': '_audio_fade_ms'},
  ],
};

/// Descriptor for `MediaPlayback`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaPlaybackDescriptor = $convert.base64Decode(
    'Cg1NZWRpYVBsYXliYWNrEhIKBGZpbGwYASABKAhSBGZpbGwSGQoIc3RhcnRfbXMYAiABKA1SB3'
    'N0YXJ0TXMSGgoGZW5kX21zGAMgASgNSABSBWVuZE1ziAEBEjMKBm9uX2VuZBgEIAEoDjIcLm15'
    'cHJlc2VudGVyLmFwaS52MS5NZWRpYUVuZFIFb25FbmQSKgoOdm9sdW1lX3BlcmNlbnQYBSABKA'
    '1IAVINdm9sdW1lUGVyY2VudIgBARIkCgtwYXVzZV9tdXNpYxgIIAEoCEgCUgpwYXVzZU11c2lj'
    'iAEBEigKDWltYWdlX3NlY29uZHMYByABKA1IA1IMaW1hZ2VTZWNvbmRziAEBEicKDWF1ZGlvX2'
    'ZhZGVfbXMYBiABKA1IBFILYXVkaW9GYWRlTXOIAQFCCQoHX2VuZF9tc0IRCg9fdm9sdW1lX3Bl'
    'cmNlbnRCDgoMX3BhdXNlX211c2ljQhAKDl9pbWFnZV9zZWNvbmRzQhAKDl9hdWRpb19mYWRlX2'
    '1z');

@$core.Deprecated('Use presentationDescriptor instead')
const Presentation$json = {
  '1': 'Presentation',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'library', '3': 3, '4': 1, '5': 9, '10': 'library'},
    {
      '1': 'groups',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Group',
      '10': 'groups'
    },
    {
      '1': 'arrangements',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Arrangement',
      '10': 'arrangements'
    },
    {
      '1': 'selected_arrangement',
      '3': 6,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'selectedArrangement',
      '17': true
    },
    {
      '1': 'ccli_song_number',
      '3': 7,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'ccliSongNumber',
      '17': true
    },
    {
      '1': 'bible_reference',
      '3': 8,
      '4': 1,
      '5': 9,
      '9': 2,
      '10': 'bibleReference',
      '17': true
    },
    {
      '1': 'transition',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Transition',
      '10': 'transition'
    },
    {'1': 'verified', '3': 10, '4': 1, '5': 8, '10': 'verified'},
    {
      '1': 'deck',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.DeckImport',
      '10': 'deck'
    },
    {
      '1': 'liturgy_screen_id',
      '3': 12,
      '4': 1,
      '5': 9,
      '10': 'liturgyScreenId'
    },
    {'1': 'lyrics_unchecked', '3': 13, '4': 1, '5': 8, '10': 'lyricsUnchecked'},
  ],
  '8': [
    {'1': '_selected_arrangement'},
    {'1': '_ccli_song_number'},
    {'1': '_bible_reference'},
  ],
};

/// Descriptor for `Presentation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationDescriptor = $convert.base64Decode(
    'CgxQcmVzZW50YXRpb24SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHbG'
    'licmFyeRgDIAEoCVIHbGlicmFyeRIxCgZncm91cHMYBCADKAsyGS5teXByZXNlbnRlci5hcGku'
    'djEuR3JvdXBSBmdyb3VwcxJDCgxhcnJhbmdlbWVudHMYBSADKAsyHy5teXByZXNlbnRlci5hcG'
    'kudjEuQXJyYW5nZW1lbnRSDGFycmFuZ2VtZW50cxI2ChRzZWxlY3RlZF9hcnJhbmdlbWVudBgG'
    'IAEoCUgAUhNzZWxlY3RlZEFycmFuZ2VtZW50iAEBEi0KEGNjbGlfc29uZ19udW1iZXIYByABKA'
    '1IAVIOY2NsaVNvbmdOdW1iZXKIAQESLAoPYmlibGVfcmVmZXJlbmNlGAggASgJSAJSDmJpYmxl'
    'UmVmZXJlbmNliAEBEj4KCnRyYW5zaXRpb24YCSABKAsyHi5teXByZXNlbnRlci5hcGkudjEuVH'
    'JhbnNpdGlvblIKdHJhbnNpdGlvbhIaCgh2ZXJpZmllZBgKIAEoCFIIdmVyaWZpZWQSMgoEZGVj'
    'axgLIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5EZWNrSW1wb3J0UgRkZWNrEioKEWxpdHVyZ3'
    'lfc2NyZWVuX2lkGAwgASgJUg9saXR1cmd5U2NyZWVuSWQSKQoQbHlyaWNzX3VuY2hlY2tlZBgN'
    'IAEoCFIPbHlyaWNzVW5jaGVja2VkQhcKFV9zZWxlY3RlZF9hcnJhbmdlbWVudEITChFfY2NsaV'
    '9zb25nX251bWJlckISChBfYmlibGVfcmVmZXJlbmNl');

@$core.Deprecated('Use segmentMediaDescriptor instead')
const SegmentMedia$json = {
  '1': 'SegmentMedia',
  '2': [
    {
      '1': 'advance',
      '3': 1,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'advance',
      '17': true
    },
    {'1': 'repeat', '3': 2, '4': 1, '5': 8, '10': 'repeat'},
    {'1': 'seconds', '3': 3, '4': 1, '5': 13, '10': 'seconds'},
    {'1': 'music_tracks', '3': 4, '4': 3, '5': 9, '10': 'musicTracks'},
    {
      '1': 'music_volume_percent',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'musicVolumePercent',
      '17': true
    },
    {
      '1': 'countdown',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentCountdown',
      '10': 'countdown'
    },
    {
      '1': 'logo',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentLogo',
      '10': 'logo'
    },
    {'1': 'play_music_once', '3': 8, '4': 1, '5': 8, '10': 'playMusicOnce'},
    {'1': 'background_path', '3': 9, '4': 1, '5': 9, '10': 'backgroundPath'},
    {
      '1': 'stage_timer_seconds',
      '3': 10,
      '4': 1,
      '5': 13,
      '9': 2,
      '10': 'stageTimerSeconds',
      '17': true
    },
    {'1': 'music_shuffle', '3': 11, '4': 1, '5': 8, '10': 'musicShuffle'},
    {
      '1': 'music_crossfade_ms',
      '3': 12,
      '4': 1,
      '5': 13,
      '9': 3,
      '10': 'musicCrossfadeMs',
      '17': true
    },
    {
      '1': 'music_titles',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentMedia.MusicTitlesEntry',
      '10': 'musicTitles'
    },
  ],
  '3': [SegmentMedia_MusicTitlesEntry$json],
  '8': [
    {'1': '_advance'},
    {'1': '_music_volume_percent'},
    {'1': '_stage_timer_seconds'},
    {'1': '_music_crossfade_ms'},
  ],
};

@$core.Deprecated('Use segmentMediaDescriptor instead')
const SegmentMedia_MusicTitlesEntry$json = {
  '1': 'MusicTitlesEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `SegmentMedia`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentMediaDescriptor = $convert.base64Decode(
    'CgxTZWdtZW50TWVkaWESHQoHYWR2YW5jZRgBIAEoCEgAUgdhZHZhbmNliAEBEhYKBnJlcGVhdB'
    'gCIAEoCFIGcmVwZWF0EhgKB3NlY29uZHMYAyABKA1SB3NlY29uZHMSIQoMbXVzaWNfdHJhY2tz'
    'GAQgAygJUgttdXNpY1RyYWNrcxI1ChRtdXNpY192b2x1bWVfcGVyY2VudBgFIAEoDUgBUhJtdX'
    'NpY1ZvbHVtZVBlcmNlbnSIAQESQgoJY291bnRkb3duGAYgASgLMiQubXlwcmVzZW50ZXIuYXBp'
    'LnYxLlNlZ21lbnRDb3VudGRvd25SCWNvdW50ZG93bhIzCgRsb2dvGAcgASgLMh8ubXlwcmVzZW'
    '50ZXIuYXBpLnYxLlNlZ21lbnRMb2dvUgRsb2dvEiYKD3BsYXlfbXVzaWNfb25jZRgIIAEoCFIN'
    'cGxheU11c2ljT25jZRInCg9iYWNrZ3JvdW5kX3BhdGgYCSABKAlSDmJhY2tncm91bmRQYXRoEj'
    'MKE3N0YWdlX3RpbWVyX3NlY29uZHMYCiABKA1IAlIRc3RhZ2VUaW1lclNlY29uZHOIAQESIwoN'
    'bXVzaWNfc2h1ZmZsZRgLIAEoCFIMbXVzaWNTaHVmZmxlEjEKEm11c2ljX2Nyb3NzZmFkZV9tcx'
    'gMIAEoDUgDUhBtdXNpY0Nyb3NzZmFkZU1ziAEBElQKDG11c2ljX3RpdGxlcxgNIAMoCzIxLm15'
    'cHJlc2VudGVyLmFwaS52MS5TZWdtZW50TWVkaWEuTXVzaWNUaXRsZXNFbnRyeVILbXVzaWNUaX'
    'RsZXMaPgoQTXVzaWNUaXRsZXNFbnRyeRIQCgNrZXkYASABKAlSA2tleRIUCgV2YWx1ZRgCIAEo'
    'CVIFdmFsdWU6AjgBQgoKCF9hZHZhbmNlQhcKFV9tdXNpY192b2x1bWVfcGVyY2VudEIWChRfc3'
    'RhZ2VfdGltZXJfc2Vjb25kc0IVChNfbXVzaWNfY3Jvc3NmYWRlX21z');

@$core.Deprecated('Use inspectMusicLinkDescriptor instead')
const InspectMusicLink$json = {
  '1': 'InspectMusicLink',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '10': 'url'},
  ],
};

/// Descriptor for `InspectMusicLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List inspectMusicLinkDescriptor =
    $convert.base64Decode('ChBJbnNwZWN0TXVzaWNMaW5rEhAKA3VybBgBIAEoCVIDdXJs');

@$core.Deprecated('Use musicLinkDescriptor instead')
const MusicLink$json = {
  '1': 'MusicLink',
  '2': [
    {
      '1': 'tracks',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MusicLinkTrack',
      '10': 'tracks'
    },
  ],
};

/// Descriptor for `MusicLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List musicLinkDescriptor = $convert.base64Decode(
    'CglNdXNpY0xpbmsSOgoGdHJhY2tzGAEgAygLMiIubXlwcmVzZW50ZXIuYXBpLnYxLk11c2ljTG'
    'lua1RyYWNrUgZ0cmFja3M=');

@$core.Deprecated('Use musicLinkTrackDescriptor instead')
const MusicLinkTrack$json = {
  '1': 'MusicLinkTrack',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '10': 'url'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'seconds',
      '3': 3,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'seconds',
      '17': true
    },
  ],
  '8': [
    {'1': '_seconds'},
  ],
};

/// Descriptor for `MusicLinkTrack`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List musicLinkTrackDescriptor = $convert.base64Decode(
    'Cg5NdXNpY0xpbmtUcmFjaxIQCgN1cmwYASABKAlSA3VybBIUCgV0aXRsZRgCIAEoCVIFdGl0bG'
    'USHQoHc2Vjb25kcxgDIAEoDUgAUgdzZWNvbmRziAEBQgoKCF9zZWNvbmRz');

@$core.Deprecated('Use overlayFrameDescriptor instead')
const OverlayFrame$json = {
  '1': 'OverlayFrame',
  '2': [
    {'1': 'x', '3': 1, '4': 1, '5': 13, '10': 'x'},
    {'1': 'y', '3': 2, '4': 1, '5': 13, '10': 'y'},
    {'1': 'width', '3': 3, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 4, '4': 1, '5': 13, '10': 'height'},
  ],
};

/// Descriptor for `OverlayFrame`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List overlayFrameDescriptor = $convert.base64Decode(
    'CgxPdmVybGF5RnJhbWUSDAoBeBgBIAEoDVIBeBIMCgF5GAIgASgNUgF5EhQKBXdpZHRoGAMgAS'
    'gNUgV3aWR0aBIWCgZoZWlnaHQYBCABKA1SBmhlaWdodA==');

@$core.Deprecated('Use overlayPlacementDescriptor instead')
const OverlayPlacement$json = {
  '1': 'OverlayPlacement',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {
      '1': 'frame',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.OverlayFrame',
      '10': 'frame'
    },
  ],
};

/// Descriptor for `OverlayPlacement`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List overlayPlacementDescriptor = $convert.base64Decode(
    'ChBPdmVybGF5UGxhY2VtZW50EhsKCXNjcmVlbl9pZBgBIAEoCVIIc2NyZWVuSWQSNgoFZnJhbW'
    'UYAiABKAsyIC5teXByZXNlbnRlci5hcGkudjEuT3ZlcmxheUZyYW1lUgVmcmFtZQ==');

@$core.Deprecated('Use segmentCountdownDescriptor instead')
const SegmentCountdown$json = {
  '1': 'SegmentCountdown',
  '2': [
    {'1': 'seconds', '3': 1, '4': 1, '5': 13, '10': 'seconds'},
    {
      '1': 'positions',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.OverlayPlacement',
      '10': 'positions'
    },
    {
      '1': 'frame',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.OverlayFrame',
      '10': 'frame'
    },
    {'1': 'label', '3': 4, '4': 1, '5': 9, '10': 'label'},
    {'1': 'font', '3': 5, '4': 1, '5': 9, '10': 'font'},
    {'1': 'bold', '3': 6, '4': 1, '5': 8, '10': 'bold'},
    {'1': 'color_rgb', '3': 7, '4': 1, '5': 13, '10': 'colorRgb'},
    {'1': 'backing', '3': 8, '4': 1, '5': 8, '10': 'backing'},
    {
      '1': 'target_minute',
      '3': 9,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'targetMinute',
      '17': true
    },
    {'1': 'finish_text', '3': 10, '4': 1, '5': 9, '10': 'finishText'},
    {
      '1': 'follow_service_start',
      '3': 11,
      '4': 1,
      '5': 8,
      '10': 'followServiceStart'
    },
  ],
  '8': [
    {'1': '_target_minute'},
  ],
};

/// Descriptor for `SegmentCountdown`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentCountdownDescriptor = $convert.base64Decode(
    'ChBTZWdtZW50Q291bnRkb3duEhgKB3NlY29uZHMYASABKA1SB3NlY29uZHMSQgoJcG9zaXRpb2'
    '5zGAIgAygLMiQubXlwcmVzZW50ZXIuYXBpLnYxLk92ZXJsYXlQbGFjZW1lbnRSCXBvc2l0aW9u'
    'cxI2CgVmcmFtZRgDIAEoCzIgLm15cHJlc2VudGVyLmFwaS52MS5PdmVybGF5RnJhbWVSBWZyYW'
    '1lEhQKBWxhYmVsGAQgASgJUgVsYWJlbBISCgRmb250GAUgASgJUgRmb250EhIKBGJvbGQYBiAB'
    'KAhSBGJvbGQSGwoJY29sb3JfcmdiGAcgASgNUghjb2xvclJnYhIYCgdiYWNraW5nGAggASgIUg'
    'diYWNraW5nEigKDXRhcmdldF9taW51dGUYCSABKA1IAFIMdGFyZ2V0TWludXRliAEBEh8KC2Zp'
    'bmlzaF90ZXh0GAogASgJUgpmaW5pc2hUZXh0EjAKFGZvbGxvd19zZXJ2aWNlX3N0YXJ0GAsgAS'
    'gIUhJmb2xsb3dTZXJ2aWNlU3RhcnRCEAoOX3RhcmdldF9taW51dGU=');

@$core.Deprecated('Use segmentLogoDescriptor instead')
const SegmentLogo$json = {
  '1': 'SegmentLogo',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'positions',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.OverlayPlacement',
      '10': 'positions'
    },
    {
      '1': 'frame',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.OverlayFrame',
      '10': 'frame'
    },
    {'1': 'opacity_percent', '3': 4, '4': 1, '5': 13, '10': 'opacityPercent'},
  ],
};

/// Descriptor for `SegmentLogo`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentLogoDescriptor = $convert.base64Decode(
    'CgtTZWdtZW50TG9nbxISCgRwYXRoGAEgASgJUgRwYXRoEkIKCXBvc2l0aW9ucxgCIAMoCzIkLm'
    '15cHJlc2VudGVyLmFwaS52MS5PdmVybGF5UGxhY2VtZW50Uglwb3NpdGlvbnMSNgoFZnJhbWUY'
    'AyABKAsyIC5teXByZXNlbnRlci5hcGkudjEuT3ZlcmxheUZyYW1lUgVmcmFtZRInCg9vcGFjaX'
    'R5X3BlcmNlbnQYBCABKA1SDm9wYWNpdHlQZXJjZW50');

@$core.Deprecated('Use cardTimingDescriptor instead')
const CardTiming$json = {
  '1': 'CardTiming',
  '2': [
    {
      '1': 'on_end',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.MediaEnd',
      '10': 'onEnd'
    },
    {'1': 'seconds', '3': 2, '4': 1, '5': 13, '10': 'seconds'},
  ],
};

/// Descriptor for `CardTiming`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cardTimingDescriptor = $convert.base64Decode(
    'CgpDYXJkVGltaW5nEjMKBm9uX2VuZBgBIAEoDjIcLm15cHJlc2VudGVyLmFwaS52MS5NZWRpYU'
    'VuZFIFb25FbmQSGAoHc2Vjb25kcxgCIAEoDVIHc2Vjb25kcw==');

@$core.Deprecated('Use segmentStateDescriptor instead')
const SegmentState$json = {
  '1': 'SegmentState',
  '2': [
    {'1': 'rundown_id', '3': 1, '4': 1, '5': 9, '10': 'rundownId'},
    {'1': 'segment_id', '3': 2, '4': 1, '5': 9, '10': 'segmentId'},
    {'1': 'next_item_id', '3': 3, '4': 1, '5': 9, '10': 'nextItemId'},
    {'1': 'advancing', '3': 4, '4': 1, '5': 8, '10': 'advancing'},
    {'1': 'paused', '3': 5, '4': 1, '5': 8, '10': 'paused'},
    {
      '1': 'countdown',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TimerState',
      '10': 'countdown'
    },
    {'1': 'music_active', '3': 7, '4': 1, '5': 8, '10': 'musicActive'},
    {'1': 'logo_visible', '3': 8, '4': 1, '5': 8, '10': 'logoVisible'},
    {'1': 'logo_failed', '3': 9, '4': 1, '5': 8, '10': 'logoFailed'},
    {
      '1': 'media',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentMedia',
      '10': 'media'
    },
    {
      '1': 'seconds_left',
      '3': 11,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'secondsLeft',
      '17': true
    },
    {'1': 'repeating_card', '3': 12, '4': 1, '5': 8, '10': 'repeatingCard'},
    {'1': 'music_paused', '3': 13, '4': 1, '5': 8, '10': 'musicPaused'},
    {'1': 'music_failed', '3': 14, '4': 1, '5': 8, '10': 'musicFailed'},
    {'1': 'music_ready', '3': 15, '4': 1, '5': 8, '10': 'musicReady'},
    {'1': 'track_index', '3': 16, '4': 1, '5': 13, '10': 'trackIndex'},
    {
      '1': 'countdown_visible',
      '3': 17,
      '4': 1,
      '5': 8,
      '10': 'countdownVisible'
    },
    {
      '1': 'background_visible',
      '3': 18,
      '4': 1,
      '5': 8,
      '10': 'backgroundVisible'
    },
    {'1': 'started', '3': 19, '4': 1, '5': 1, '10': 'started'},
    {'1': 'item_id', '3': 20, '4': 1, '5': 9, '10': 'itemId'},
    {'1': 'item_started', '3': 21, '4': 1, '5': 1, '10': 'itemStarted'},
    {
      '1': 'estimated_seconds',
      '3': 22,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'estimatedSeconds',
      '17': true
    },
    {'1': 'countdown_hidden', '3': 23, '4': 1, '5': 8, '10': 'countdownHidden'},
    {'1': 'run_ended', '3': 24, '4': 1, '5': 8, '10': 'runEnded'},
    {
      '1': 'run_started',
      '3': 25,
      '4': 1,
      '5': 1,
      '9': 2,
      '10': 'runStarted',
      '17': true
    },
  ],
  '8': [
    {'1': '_seconds_left'},
    {'1': '_estimated_seconds'},
    {'1': '_run_started'},
  ],
};

/// Descriptor for `SegmentState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentStateDescriptor = $convert.base64Decode(
    'CgxTZWdtZW50U3RhdGUSHQoKcnVuZG93bl9pZBgBIAEoCVIJcnVuZG93bklkEh0KCnNlZ21lbn'
    'RfaWQYAiABKAlSCXNlZ21lbnRJZBIgCgxuZXh0X2l0ZW1faWQYAyABKAlSCm5leHRJdGVtSWQS'
    'HAoJYWR2YW5jaW5nGAQgASgIUglhZHZhbmNpbmcSFgoGcGF1c2VkGAUgASgIUgZwYXVzZWQSPA'
    'oJY291bnRkb3duGAYgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlRpbWVyU3RhdGVSCWNvdW50'
    'ZG93bhIhCgxtdXNpY19hY3RpdmUYByABKAhSC211c2ljQWN0aXZlEiEKDGxvZ29fdmlzaWJsZR'
    'gIIAEoCFILbG9nb1Zpc2libGUSHwoLbG9nb19mYWlsZWQYCSABKAhSCmxvZ29GYWlsZWQSNgoF'
    'bWVkaWEYCiABKAsyIC5teXByZXNlbnRlci5hcGkudjEuU2VnbWVudE1lZGlhUgVtZWRpYRImCg'
    'xzZWNvbmRzX2xlZnQYCyABKA1IAFILc2Vjb25kc0xlZnSIAQESJQoOcmVwZWF0aW5nX2NhcmQY'
    'DCABKAhSDXJlcGVhdGluZ0NhcmQSIQoMbXVzaWNfcGF1c2VkGA0gASgIUgttdXNpY1BhdXNlZB'
    'IhCgxtdXNpY19mYWlsZWQYDiABKAhSC211c2ljRmFpbGVkEh8KC211c2ljX3JlYWR5GA8gASgI'
    'UgptdXNpY1JlYWR5Eh8KC3RyYWNrX2luZGV4GBAgASgNUgp0cmFja0luZGV4EisKEWNvdW50ZG'
    '93bl92aXNpYmxlGBEgASgIUhBjb3VudGRvd25WaXNpYmxlEi0KEmJhY2tncm91bmRfdmlzaWJs'
    'ZRgSIAEoCFIRYmFja2dyb3VuZFZpc2libGUSGAoHc3RhcnRlZBgTIAEoAVIHc3RhcnRlZBIXCg'
    'dpdGVtX2lkGBQgASgJUgZpdGVtSWQSIQoMaXRlbV9zdGFydGVkGBUgASgBUgtpdGVtU3RhcnRl'
    'ZBIwChFlc3RpbWF0ZWRfc2Vjb25kcxgWIAEoDUgBUhBlc3RpbWF0ZWRTZWNvbmRziAEBEikKEG'
    'NvdW50ZG93bl9oaWRkZW4YFyABKAhSD2NvdW50ZG93bkhpZGRlbhIbCglydW5fZW5kZWQYGCAB'
    'KAhSCHJ1bkVuZGVkEiQKC3J1bl9zdGFydGVkGBkgASgBSAJSCnJ1blN0YXJ0ZWSIAQFCDwoNX3'
    'NlY29uZHNfbGVmdEIUChJfZXN0aW1hdGVkX3NlY29uZHNCDgoMX3J1bl9zdGFydGVk');

@$core.Deprecated('Use segmentControlDescriptor instead')
const SegmentControl$json = {
  '1': 'SegmentControl',
  '2': [
    {'1': 'rundown_id', '3': 1, '4': 1, '5': 9, '10': 'rundownId'},
    {'1': 'segment_id', '3': 2, '4': 1, '5': 9, '10': 'segmentId'},
    {
      '1': 'action',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.SegmentControl.Action',
      '10': 'action'
    },
    {
      '1': 'started',
      '3': 4,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'started',
      '17': true
    },
    {
      '1': 'rundown_revision',
      '3': 5,
      '4': 1,
      '5': 4,
      '9': 1,
      '10': 'rundownRevision',
      '17': true
    },
    {
      '1': 'run_change',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RunChange',
      '10': 'runChange'
    },
  ],
  '4': [SegmentControl_Action$json],
  '8': [
    {'1': '_started'},
    {'1': '_rundown_revision'},
  ],
};

@$core.Deprecated('Use segmentControlDescriptor instead')
const SegmentControl_Action$json = {
  '1': 'Action',
  '2': [
    {'1': 'UNSPECIFIED', '2': 0},
    {'1': 'PAUSE_ADVANCE', '2': 1},
    {'1': 'RESUME_ADVANCE', '2': 2},
    {'1': 'PAUSE_TIMER', '2': 3},
    {'1': 'RESUME_TIMER', '2': 4},
    {'1': 'RESTART_TIMER', '2': 5},
    {'1': 'HIDE_TIMER', '2': 6},
    {'1': 'HIDE_LOGO', '2': 7},
    {'1': 'SHOW_LOGO', '2': 8},
    {'1': 'STOP_MUSIC', '2': 9},
    {'1': 'PLAY_MUSIC', '2': 10},
    {'1': 'NEXT_TRACK', '2': 11},
    {'1': 'PREVIOUS_TRACK', '2': 12},
    {'1': 'HIDE_BACKGROUND', '2': 13},
    {'1': 'SHOW_BACKGROUND', '2': 14},
    {'1': 'APPLY_MEDIA', '2': 15},
    {'1': 'CHANGE_ESTIMATE', '2': 16},
    {'1': 'SKIP_ITEMS', '2': 17},
    {'1': 'RESTORE_ITEMS', '2': 18},
    {'1': 'SHOW_TIMER', '2': 19},
    {'1': 'END_LIVE', '2': 20},
  ],
};

/// Descriptor for `SegmentControl`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentControlDescriptor = $convert.base64Decode(
    'Cg5TZWdtZW50Q29udHJvbBIdCgpydW5kb3duX2lkGAEgASgJUglydW5kb3duSWQSHQoKc2VnbW'
    'VudF9pZBgCIAEoCVIJc2VnbWVudElkEkEKBmFjdGlvbhgDIAEoDjIpLm15cHJlc2VudGVyLmFw'
    'aS52MS5TZWdtZW50Q29udHJvbC5BY3Rpb25SBmFjdGlvbhIdCgdzdGFydGVkGAQgASgBSABSB3'
    'N0YXJ0ZWSIAQESLgoQcnVuZG93bl9yZXZpc2lvbhgFIAEoBEgBUg9ydW5kb3duUmV2aXNpb26I'
    'AQESPAoKcnVuX2NoYW5nZRgGIAEoCzIdLm15cHJlc2VudGVyLmFwaS52MS5SdW5DaGFuZ2VSCX'
    'J1bkNoYW5nZSL5AgoGQWN0aW9uEg8KC1VOU1BFQ0lGSUVEEAASEQoNUEFVU0VfQURWQU5DRRAB'
    'EhIKDlJFU1VNRV9BRFZBTkNFEAISDwoLUEFVU0VfVElNRVIQAxIQCgxSRVNVTUVfVElNRVIQBB'
    'IRCg1SRVNUQVJUX1RJTUVSEAUSDgoKSElERV9USU1FUhAGEg0KCUhJREVfTE9HTxAHEg0KCVNI'
    'T1dfTE9HTxAIEg4KClNUT1BfTVVTSUMQCRIOCgpQTEFZX01VU0lDEAoSDgoKTkVYVF9UUkFDSx'
    'ALEhIKDlBSRVZJT1VTX1RSQUNLEAwSEwoPSElERV9CQUNLR1JPVU5EEA0SEwoPU0hPV19CQUNL'
    'R1JPVU5EEA4SDwoLQVBQTFlfTUVESUEQDxITCg9DSEFOR0VfRVNUSU1BVEUQEBIOCgpTS0lQX0'
    'lURU1TEBESEQoNUkVTVE9SRV9JVEVNUxASEg4KClNIT1dfVElNRVIQExIMCghFTkRfTElWRRAU'
    'QgoKCF9zdGFydGVkQhMKEV9ydW5kb3duX3JldmlzaW9u');

@$core.Deprecated('Use runChangeDescriptor instead')
const RunChange$json = {
  '1': 'RunChange',
  '2': [
    {'1': 'run', '3': 1, '4': 1, '5': 13, '10': 'run'},
    {'1': 'item_id', '3': 2, '4': 1, '5': 9, '10': 'itemId'},
    {
      '1': 'item_started',
      '3': 3,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'itemStarted',
      '17': true
    },
    {
      '1': 'expected_seconds',
      '3': 4,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'expectedSeconds',
      '17': true
    },
    {
      '1': 'estimated_seconds',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 2,
      '10': 'estimatedSeconds',
      '17': true
    },
    {'1': 'item_ids', '3': 6, '4': 3, '5': 9, '10': 'itemIds'},
    {
      '1': 'from_position',
      '3': 7,
      '4': 1,
      '5': 4,
      '9': 3,
      '10': 'fromPosition',
      '17': true
    },
  ],
  '8': [
    {'1': '_item_started'},
    {'1': '_expected_seconds'},
    {'1': '_estimated_seconds'},
    {'1': '_from_position'},
  ],
};

/// Descriptor for `RunChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runChangeDescriptor = $convert.base64Decode(
    'CglSdW5DaGFuZ2USEAoDcnVuGAEgASgNUgNydW4SFwoHaXRlbV9pZBgCIAEoCVIGaXRlbUlkEi'
    'YKDGl0ZW1fc3RhcnRlZBgDIAEoAUgAUgtpdGVtU3RhcnRlZIgBARIuChBleHBlY3RlZF9zZWNv'
    'bmRzGAQgASgNSAFSD2V4cGVjdGVkU2Vjb25kc4gBARIwChFlc3RpbWF0ZWRfc2Vjb25kcxgFIA'
    'EoDUgCUhBlc3RpbWF0ZWRTZWNvbmRziAEBEhkKCGl0ZW1faWRzGAYgAygJUgdpdGVtSWRzEigK'
    'DWZyb21fcG9zaXRpb24YByABKARIA1IMZnJvbVBvc2l0aW9uiAEBQg8KDV9pdGVtX3N0YXJ0ZW'
    'RCEwoRX2V4cGVjdGVkX3NlY29uZHNCFAoSX2VzdGltYXRlZF9zZWNvbmRzQhAKDl9mcm9tX3Bv'
    'c2l0aW9u');

@$core.Deprecated('Use deckImportDescriptor instead')
const DeckImport$json = {
  '1': 'DeckImport',
  '2': [
    {'1': 'file', '3': 1, '4': 1, '5': 9, '10': 'file'},
    {
      '1': 'pictures',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.DeckPictures',
      '10': 'pictures'
    },
    {
      '1': 'missing_fonts',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.MissingFont',
      '10': 'missingFonts'
    },
    {'1': 'editable_source', '3': 4, '4': 1, '5': 8, '10': 'editableSource'},
    {'1': 'review_pages', '3': 5, '4': 3, '5': 13, '10': 'reviewPages'},
    {'1': 'overflow_pages', '3': 6, '4': 3, '5': 13, '10': 'overflowPages'},
    {'1': 'original_id', '3': 7, '4': 1, '5': 9, '10': 'originalId'},
    {'1': 'google_slides', '3': 8, '4': 1, '5': 8, '10': 'googleSlides'},
  ],
};

/// Descriptor for `DeckImport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deckImportDescriptor = $convert.base64Decode(
    'CgpEZWNrSW1wb3J0EhIKBGZpbGUYASABKAlSBGZpbGUSPAoIcGljdHVyZXMYAiABKA4yIC5teX'
    'ByZXNlbnRlci5hcGkudjEuRGVja1BpY3R1cmVzUghwaWN0dXJlcxJECg1taXNzaW5nX2ZvbnRz'
    'GAMgAygLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLk1pc3NpbmdGb250UgxtaXNzaW5nRm9udHMSJw'
    'oPZWRpdGFibGVfc291cmNlGAQgASgIUg5lZGl0YWJsZVNvdXJjZRIhCgxyZXZpZXdfcGFnZXMY'
    'BSADKA1SC3Jldmlld1BhZ2VzEiUKDm92ZXJmbG93X3BhZ2VzGAYgAygNUg1vdmVyZmxvd1BhZ2'
    'VzEh8KC29yaWdpbmFsX2lkGAcgASgJUgpvcmlnaW5hbElkEiMKDWdvb2dsZV9zbGlkZXMYCCAB'
    'KAhSDGdvb2dsZVNsaWRlcw==');

@$core.Deprecated('Use missingFontDescriptor instead')
const MissingFont$json = {
  '1': 'MissingFont',
  '2': [
    {'1': 'family', '3': 1, '4': 1, '5': 9, '10': 'family'},
    {'1': 'slides', '3': 2, '4': 3, '5': 13, '10': 'slides'},
    {'1': 'substitutes', '3': 3, '4': 3, '5': 9, '10': 'substitutes'},
  ],
};

/// Descriptor for `MissingFont`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List missingFontDescriptor = $convert.base64Decode(
    'CgtNaXNzaW5nRm9udBIWCgZmYW1pbHkYASABKAlSBmZhbWlseRIWCgZzbGlkZXMYAiADKA1SBn'
    'NsaWRlcxIgCgtzdWJzdGl0dXRlcxgDIAMoCVILc3Vic3RpdHV0ZXM=');

@$core.Deprecated('Use groupDescriptor instead')
const Group$json = {
  '1': 'Group',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'color', '3': 3, '4': 3, '5': 2, '10': 'color'},
    {
      '1': 'slides',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Slide',
      '10': 'slides'
    },
  ],
};

/// Descriptor for `Group`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupDescriptor = $convert.base64Decode(
    'CgVHcm91cBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIUCgVjb2xvchgDIA'
    'MoAlIFY29sb3ISMQoGc2xpZGVzGAQgAygLMhkubXlwcmVzZW50ZXIuYXBpLnYxLlNsaWRlUgZz'
    'bGlkZXM=');

@$core.Deprecated('Use arrangementDescriptor instead')
const Arrangement$json = {
  '1': 'Arrangement',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'groups', '3': 3, '4': 3, '5': 9, '10': 'groups'},
  ],
};

/// Descriptor for `Arrangement`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List arrangementDescriptor = $convert.base64Decode(
    'CgtBcnJhbmdlbWVudBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIWCgZncm'
    '91cHMYAyADKAlSBmdyb3Vwcw==');

@$core.Deprecated('Use slideDescriptor instead')
const Slide$json = {
  '1': 'Slide',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
    {'1': 'enabled', '3': 3, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'size', '3': 4, '4': 3, '5': 2, '10': 'size'},
    {'1': 'background', '3': 5, '4': 3, '5': 2, '10': 'background'},
    {
      '1': 'elements',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Element',
      '10': 'elements'
    },
    {
      '1': 'actions',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Action',
      '10': 'actions'
    },
    {'1': 'notes', '3': 8, '4': 1, '5': 9, '10': 'notes'},
    {
      '1': 'transition',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Transition',
      '10': 'transition'
    },
    {
      '1': 'completion',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Completion',
      '10': 'completion'
    },
    {
      '1': 'source_text',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SourceText',
      '10': 'sourceText'
    },
    {
      '1': 'lyric_languages',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricLanguages',
      '10': 'lyricLanguages'
    },
    {
      '1': 'pptx_phases',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.PptxPhase',
      '10': 'pptxPhases'
    },
    {'1': 'pptx_alpha', '3': 14, '4': 1, '5': 8, '10': 'pptxAlpha'},
    {'1': 'pptx_audio', '3': 15, '4': 3, '5': 9, '10': 'pptxAudio'},
    {'1': 'pptx_track', '3': 16, '4': 3, '5': 2, '10': 'pptxTrack'},
    {
      '1': 'pptx_audio_play',
      '3': 17,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.AudioPlay',
      '10': 'pptxAudioPlay'
    },
  ],
};

/// Descriptor for `Slide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideDescriptor = $convert.base64Decode(
    'CgVTbGlkZRIOCgJpZBgBIAEoCVICaWQSFAoFbGFiZWwYAiABKAlSBWxhYmVsEhgKB2VuYWJsZW'
    'QYAyABKAhSB2VuYWJsZWQSEgoEc2l6ZRgEIAMoAlIEc2l6ZRIeCgpiYWNrZ3JvdW5kGAUgAygC'
    'UgpiYWNrZ3JvdW5kEjcKCGVsZW1lbnRzGAYgAygLMhsubXlwcmVzZW50ZXIuYXBpLnYxLkVsZW'
    '1lbnRSCGVsZW1lbnRzEjQKB2FjdGlvbnMYByADKAsyGi5teXByZXNlbnRlci5hcGkudjEuQWN0'
    'aW9uUgdhY3Rpb25zEhQKBW5vdGVzGAggASgJUgVub3RlcxI+Cgp0cmFuc2l0aW9uGAkgASgLMh'
    '4ubXlwcmVzZW50ZXIuYXBpLnYxLlRyYW5zaXRpb25SCnRyYW5zaXRpb24SPgoKY29tcGxldGlv'
    'bhgKIAEoCzIeLm15cHJlc2VudGVyLmFwaS52MS5Db21wbGV0aW9uUgpjb21wbGV0aW9uEj8KC3'
    'NvdXJjZV90ZXh0GAsgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlNvdXJjZVRleHRSCnNvdXJj'
    'ZVRleHQSSwoPbHlyaWNfbGFuZ3VhZ2VzGAwgASgLMiIubXlwcmVzZW50ZXIuYXBpLnYxLkx5cm'
    'ljTGFuZ3VhZ2VzUg5seXJpY0xhbmd1YWdlcxI+CgtwcHR4X3BoYXNlcxgNIAMoCzIdLm15cHJl'
    'c2VudGVyLmFwaS52MS5QcHR4UGhhc2VSCnBwdHhQaGFzZXMSHQoKcHB0eF9hbHBoYRgOIAEoCF'
    'IJcHB0eEFscGhhEh0KCnBwdHhfYXVkaW8YDyADKAlSCXBwdHhBdWRpbxIdCgpwcHR4X3RyYWNr'
    'GBAgAygCUglwcHR4VHJhY2sSRQoPcHB0eF9hdWRpb19wbGF5GBEgAygLMh0ubXlwcmVzZW50ZX'
    'IuYXBpLnYxLkF1ZGlvUGxheVINcHB0eEF1ZGlvUGxheQ==');

@$core.Deprecated('Use audioPlayDescriptor instead')
const AudioPlay$json = {
  '1': 'AudioPlay',
  '2': [
    {'1': 'volume_percent', '3': 1, '4': 1, '5': 13, '10': 'volumePercent'},
    {'1': 'looping', '3': 2, '4': 1, '5': 8, '10': 'looping'},
  ],
};

/// Descriptor for `AudioPlay`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List audioPlayDescriptor = $convert.base64Decode(
    'CglBdWRpb1BsYXkSJQoOdm9sdW1lX3BlcmNlbnQYASABKA1SDXZvbHVtZVBlcmNlbnQSGAoHbG'
    '9vcGluZxgCIAEoCFIHbG9vcGluZw==');

@$core.Deprecated('Use pptxPhaseDescriptor instead')
const PptxPhase$json = {
  '1': 'PptxPhase',
  '2': [
    {'1': 'delay_ms', '3': 1, '4': 1, '5': 13, '10': 'delayMs'},
    {
      '1': 'transition',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Transition',
      '10': 'transition'
    },
    {'1': 'bounds', '3': 3, '4': 3, '5': 2, '10': 'bounds'},
  ],
};

/// Descriptor for `PptxPhase`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pptxPhaseDescriptor = $convert.base64Decode(
    'CglQcHR4UGhhc2USGQoIZGVsYXlfbXMYASABKA1SB2RlbGF5TXMSPgoKdHJhbnNpdGlvbhgCIA'
    'EoCzIeLm15cHJlc2VudGVyLmFwaS52MS5UcmFuc2l0aW9uUgp0cmFuc2l0aW9uEhYKBmJvdW5k'
    'cxgDIAMoAlIGYm91bmRz');

@$core.Deprecated('Use lyricLanguagesDescriptor instead')
const LyricLanguages$json = {
  '1': 'LyricLanguages',
  '2': [
    {'1': 'source', '3': 1, '4': 1, '5': 9, '10': 'source'},
    {'1': 'primary', '3': 2, '4': 1, '5': 9, '10': 'primary'},
    {
      '1': 'translations',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.LyricTranslation',
      '10': 'translations'
    },
    {'1': 'continuation_of', '3': 4, '4': 1, '5': 9, '10': 'continuationOf'},
    {'1': 'pairs_per_slide', '3': 5, '4': 1, '5': 13, '10': 'pairsPerSlide'},
  ],
};

/// Descriptor for `LyricLanguages`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricLanguagesDescriptor = $convert.base64Decode(
    'Cg5MeXJpY0xhbmd1YWdlcxIWCgZzb3VyY2UYASABKAlSBnNvdXJjZRIYCgdwcmltYXJ5GAIgAS'
    'gJUgdwcmltYXJ5EkgKDHRyYW5zbGF0aW9ucxgDIAMoCzIkLm15cHJlc2VudGVyLmFwaS52MS5M'
    'eXJpY1RyYW5zbGF0aW9uUgx0cmFuc2xhdGlvbnMSJwoPY29udGludWF0aW9uX29mGAQgASgJUg'
    '5jb250aW51YXRpb25PZhImCg9wYWlyc19wZXJfc2xpZGUYBSABKA1SDXBhaXJzUGVyU2xpZGU=');

@$core.Deprecated('Use lyricTranslationDescriptor instead')
const LyricTranslation$json = {
  '1': 'LyricTranslation',
  '2': [
    {'1': 'language', '3': 1, '4': 1, '5': 9, '10': 'language'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `LyricTranslation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricTranslationDescriptor = $convert.base64Decode(
    'ChBMeXJpY1RyYW5zbGF0aW9uEhoKCGxhbmd1YWdlGAEgASgJUghsYW5ndWFnZRISCgR0ZXh0GA'
    'IgASgJUgR0ZXh0');

@$core.Deprecated('Use lyricStyleDescriptor instead')
const LyricStyle$json = {
  '1': 'LyricStyle',
  '2': [
    {'1': 'font', '3': 1, '4': 1, '5': 9, '10': 'font'},
    {'1': 'size', '3': 2, '4': 1, '5': 2, '10': 'size'},
    {'1': 'color', '3': 3, '4': 3, '5': 2, '10': 'color'},
    {'1': 'bold', '3': 4, '4': 1, '5': 8, '10': 'bold'},
    {'1': 'italic', '3': 5, '4': 1, '5': 8, '10': 'italic'},
    {'1': 'all_caps', '3': 6, '4': 1, '5': 8, '10': 'allCaps'},
  ],
};

/// Descriptor for `LyricStyle`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lyricStyleDescriptor = $convert.base64Decode(
    'CgpMeXJpY1N0eWxlEhIKBGZvbnQYASABKAlSBGZvbnQSEgoEc2l6ZRgCIAEoAlIEc2l6ZRIUCg'
    'Vjb2xvchgDIAMoAlIFY29sb3ISEgoEYm9sZBgEIAEoCFIEYm9sZBIWCgZpdGFsaWMYBSABKAhS'
    'Bml0YWxpYxIZCghhbGxfY2FwcxgGIAEoCFIHYWxsQ2Fwcw==');

@$core.Deprecated('Use sourceTextDescriptor instead')
const SourceText$json = {
  '1': 'SourceText',
  '2': [
    {'1': 'paragraphs', '3': 1, '4': 3, '5': 9, '10': 'paragraphs'},
    {'1': 'clicks', '3': 2, '4': 3, '5': 13, '10': 'clicks'},
  ],
};

/// Descriptor for `SourceText`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sourceTextDescriptor = $convert.base64Decode(
    'CgpTb3VyY2VUZXh0Eh4KCnBhcmFncmFwaHMYASADKAlSCnBhcmFncmFwaHMSFgoGY2xpY2tzGA'
    'IgAygNUgZjbGlja3M=');

@$core.Deprecated('Use completionDescriptor instead')
const Completion$json = {
  '1': 'Completion',
  '2': [
    {
      '1': 'target',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.CompletionTarget',
      '10': 'target'
    },
    {'1': 'seconds', '3': 2, '4': 1, '5': 1, '10': 'seconds'},
  ],
};

/// Descriptor for `Completion`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List completionDescriptor = $convert.base64Decode(
    'CgpDb21wbGV0aW9uEjwKBnRhcmdldBgBIAEoDjIkLm15cHJlc2VudGVyLmFwaS52MS5Db21wbG'
    'V0aW9uVGFyZ2V0UgZ0YXJnZXQSGAoHc2Vjb25kcxgCIAEoAVIHc2Vjb25kcw==');

@$core.Deprecated('Use elementDescriptor instead')
const Element$json = {
  '1': 'Element',
  '2': [
    {
      '1': 'text',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.TextBox',
      '9': 0,
      '10': 'text'
    },
    {
      '1': 'image',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Image',
      '9': 0,
      '10': 'image'
    },
    {
      '1': 'shape',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Shape',
      '9': 0,
      '10': 'shape'
    },
    {
      '1': 'video',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Video',
      '9': 0,
      '10': 'video'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Element`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List elementDescriptor = $convert.base64Decode(
    'CgdFbGVtZW50EjEKBHRleHQYASABKAsyGy5teXByZXNlbnRlci5hcGkudjEuVGV4dEJveEgAUg'
    'R0ZXh0EjEKBWltYWdlGAIgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkltYWdlSABSBWltYWdl'
    'EjEKBXNoYXBlGAMgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLlNoYXBlSABSBXNoYXBlEjEKBX'
    'ZpZGVvGAQgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLlZpZGVvSABSBXZpZGVvQgYKBGtpbmQ=');

@$core.Deprecated('Use imageDescriptor instead')
const Image$json = {
  '1': 'Image',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
    {'1': 'opacity', '3': 4, '4': 1, '5': 2, '10': 'opacity'},
    {'1': 'group', '3': 5, '4': 1, '5': 9, '10': 'group'},
  ],
};

/// Descriptor for `Image`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List imageDescriptor = $convert.base64Decode(
    'CgVJbWFnZRISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHJlY3QYAiADKAJSBHJlY3QSEgoEcGF0aB'
    'gDIAEoCVIEcGF0aBIYCgdvcGFjaXR5GAQgASgCUgdvcGFjaXR5EhQKBWdyb3VwGAUgASgJUgVn'
    'cm91cA==');

@$core.Deprecated('Use shapeDescriptor instead')
const Shape$json = {
  '1': 'Shape',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'color', '3': 3, '4': 3, '5': 2, '10': 'color'},
    {
      '1': 'style',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ShapeStyle',
      '10': 'style'
    },
  ],
};

/// Descriptor for `Shape`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shapeDescriptor = $convert.base64Decode(
    'CgVTaGFwZRISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHJlY3QYAiADKAJSBHJlY3QSFAoFY29sb3'
    'IYAyADKAJSBWNvbG9yEjQKBXN0eWxlGAQgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlNoYXBl'
    'U3R5bGVSBXN0eWxl');

@$core.Deprecated('Use shapeStyleDescriptor instead')
const ShapeStyle$json = {
  '1': 'ShapeStyle',
  '2': [
    {
      '1': 'form',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ShapeForm',
      '10': 'form'
    },
    {'1': 'points', '3': 2, '4': 1, '5': 13, '10': 'points'},
    {'1': 'inner', '3': 3, '4': 1, '5': 2, '10': 'inner'},
    {'1': 'radius', '3': 4, '4': 1, '5': 2, '10': 'radius'},
    {
      '1': 'outline',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Stroke',
      '10': 'outline'
    },
    {
      '1': 'dash',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Dash',
      '10': 'dash'
    },
    {
      '1': 'gradient',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Gradient',
      '10': 'gradient'
    },
    {'1': 'no_fill', '3': 8, '4': 1, '5': 8, '10': 'noFill'},
    {'1': 'rotation', '3': 9, '4': 1, '5': 2, '10': 'rotation'},
    {'1': 'flip_x', '3': 10, '4': 1, '5': 8, '10': 'flipX'},
    {'1': 'flip_y', '3': 11, '4': 1, '5': 8, '10': 'flipY'},
    {
      '1': 'opacity',
      '3': 12,
      '4': 1,
      '5': 2,
      '9': 0,
      '10': 'opacity',
      '17': true
    },
    {
      '1': 'shadow',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Shadow',
      '10': 'shadow'
    },
    {'1': 'blur', '3': 14, '4': 1, '5': 2, '10': 'blur'},
    {'1': 'group', '3': 15, '4': 1, '5': 9, '10': 'group'},
    {
      '1': 'hug',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Hug',
      '10': 'hug'
    },
  ],
  '8': [
    {'1': '_opacity'},
  ],
};

/// Descriptor for `ShapeStyle`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shapeStyleDescriptor = $convert.base64Decode(
    'CgpTaGFwZVN0eWxlEjEKBGZvcm0YASABKA4yHS5teXByZXNlbnRlci5hcGkudjEuU2hhcGVGb3'
    'JtUgRmb3JtEhYKBnBvaW50cxgCIAEoDVIGcG9pbnRzEhQKBWlubmVyGAMgASgCUgVpbm5lchIW'
    'CgZyYWRpdXMYBCABKAJSBnJhZGl1cxI0CgdvdXRsaW5lGAUgASgLMhoubXlwcmVzZW50ZXIuYX'
    'BpLnYxLlN0cm9rZVIHb3V0bGluZRIsCgRkYXNoGAYgASgOMhgubXlwcmVzZW50ZXIuYXBpLnYx'
    'LkRhc2hSBGRhc2gSOAoIZ3JhZGllbnQYByABKAsyHC5teXByZXNlbnRlci5hcGkudjEuR3JhZG'
    'llbnRSCGdyYWRpZW50EhcKB25vX2ZpbGwYCCABKAhSBm5vRmlsbBIaCghyb3RhdGlvbhgJIAEo'
    'AlIIcm90YXRpb24SFQoGZmxpcF94GAogASgIUgVmbGlwWBIVCgZmbGlwX3kYCyABKAhSBWZsaX'
    'BZEh0KB29wYWNpdHkYDCABKAJIAFIHb3BhY2l0eYgBARIyCgZzaGFkb3cYDSABKAsyGi5teXBy'
    'ZXNlbnRlci5hcGkudjEuU2hhZG93UgZzaGFkb3cSEgoEYmx1chgOIAEoAlIEYmx1chIUCgVncm'
    '91cBgPIAEoCVIFZ3JvdXASKQoDaHVnGBAgASgLMhcubXlwcmVzZW50ZXIuYXBpLnYxLkh1Z1ID'
    'aHVnQgoKCF9vcGFjaXR5');

@$core.Deprecated('Use hugDescriptor instead')
const Hug$json = {
  '1': 'Hug',
  '2': [
    {
      '1': 'target',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextField',
      '9': 0,
      '10': 'target',
      '17': true
    },
    {'1': 'padding', '3': 2, '4': 3, '5': 2, '10': 'padding'},
    {
      '1': 'side',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HugSide',
      '10': 'side'
    },
  ],
  '8': [
    {'1': '_target'},
  ],
};

/// Descriptor for `Hug`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List hugDescriptor = $convert.base64Decode(
    'CgNIdWcSOgoGdGFyZ2V0GAEgASgOMh0ubXlwcmVzZW50ZXIuYXBpLnYxLlRleHRGaWVsZEgAUg'
    'Z0YXJnZXSIAQESGAoHcGFkZGluZxgCIAMoAlIHcGFkZGluZxIvCgRzaWRlGAMgASgOMhsubXlw'
    'cmVzZW50ZXIuYXBpLnYxLkh1Z1NpZGVSBHNpZGVCCQoHX3RhcmdldA==');

@$core.Deprecated('Use gradientDescriptor instead')
const Gradient$json = {
  '1': 'Gradient',
  '2': [
    {'1': 'color', '3': 1, '4': 3, '5': 2, '10': 'color'},
    {'1': 'angle', '3': 2, '4': 1, '5': 2, '10': 'angle'},
    {'1': 'radial', '3': 3, '4': 1, '5': 8, '10': 'radial'},
  ],
};

/// Descriptor for `Gradient`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List gradientDescriptor = $convert.base64Decode(
    'CghHcmFkaWVudBIUCgVjb2xvchgBIAMoAlIFY29sb3ISFAoFYW5nbGUYAiABKAJSBWFuZ2xlEh'
    'YKBnJhZGlhbBgDIAEoCFIGcmFkaWFs');

@$core.Deprecated('Use videoDescriptor instead')
const Video$json = {
  '1': 'Video',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
    {'1': 'opacity', '3': 4, '4': 1, '5': 2, '10': 'opacity'},
    {'1': 'looping', '3': 5, '4': 1, '5': 8, '10': 'looping'},
  ],
};

/// Descriptor for `Video`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List videoDescriptor = $convert.base64Decode(
    'CgVWaWRlbxISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHJlY3QYAiADKAJSBHJlY3QSEgoEcGF0aB'
    'gDIAEoCVIEcGF0aBIYCgdvcGFjaXR5GAQgASgCUgdvcGFjaXR5EhgKB2xvb3BpbmcYBSABKAhS'
    'B2xvb3Bpbmc=');

@$core.Deprecated('Use textBoxDescriptor instead')
const TextBox$json = {
  '1': 'TextBox',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'text', '3': 3, '4': 1, '5': 9, '10': 'text'},
    {'1': 'font', '3': 4, '4': 1, '5': 9, '10': 'font'},
    {'1': 'size', '3': 5, '4': 1, '5': 2, '10': 'size'},
    {'1': 'bold', '3': 6, '4': 1, '5': 8, '10': 'bold'},
    {'1': 'italic', '3': 7, '4': 1, '5': 8, '10': 'italic'},
    {'1': 'color', '3': 8, '4': 3, '5': 2, '10': 'color'},
    {'1': 'all_caps', '3': 9, '4': 1, '5': 8, '10': 'allCaps'},
    {
      '1': 'align',
      '3': 10,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Align',
      '10': 'align'
    },
    {
      '1': 'valign',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.VAlign',
      '10': 'valign'
    },
    {
      '1': 'scale',
      '3': 12,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextScale',
      '10': 'scale'
    },
    {
      '1': 'stroke',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Stroke',
      '10': 'stroke'
    },
    {
      '1': 'shadow',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Shadow',
      '10': 'shadow'
    },
    {'1': 'group', '3': 15, '4': 1, '5': 9, '10': 'group'},
    {
      '1': 'field',
      '3': 16,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.TextField',
      '10': 'field'
    },
  ],
};

/// Descriptor for `TextBox`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List textBoxDescriptor = $convert.base64Decode(
    'CgdUZXh0Qm94EhIKBG5hbWUYASABKAlSBG5hbWUSEgoEcmVjdBgCIAMoAlIEcmVjdBISCgR0ZX'
    'h0GAMgASgJUgR0ZXh0EhIKBGZvbnQYBCABKAlSBGZvbnQSEgoEc2l6ZRgFIAEoAlIEc2l6ZRIS'
    'CgRib2xkGAYgASgIUgRib2xkEhYKBml0YWxpYxgHIAEoCFIGaXRhbGljEhQKBWNvbG9yGAggAy'
    'gCUgVjb2xvchIZCghhbGxfY2FwcxgJIAEoCFIHYWxsQ2FwcxIvCgVhbGlnbhgKIAEoDjIZLm15'
    'cHJlc2VudGVyLmFwaS52MS5BbGlnblIFYWxpZ24SMgoGdmFsaWduGAsgASgOMhoubXlwcmVzZW'
    '50ZXIuYXBpLnYxLlZBbGlnblIGdmFsaWduEjMKBXNjYWxlGAwgASgOMh0ubXlwcmVzZW50ZXIu'
    'YXBpLnYxLlRleHRTY2FsZVIFc2NhbGUSMgoGc3Ryb2tlGA0gASgLMhoubXlwcmVzZW50ZXIuYX'
    'BpLnYxLlN0cm9rZVIGc3Ryb2tlEjIKBnNoYWRvdxgOIAEoCzIaLm15cHJlc2VudGVyLmFwaS52'
    'MS5TaGFkb3dSBnNoYWRvdxIUCgVncm91cBgPIAEoCVIFZ3JvdXASMwoFZmllbGQYECABKA4yHS'
    '5teXByZXNlbnRlci5hcGkudjEuVGV4dEZpZWxkUgVmaWVsZA==');

@$core.Deprecated('Use strokeDescriptor instead')
const Stroke$json = {
  '1': 'Stroke',
  '2': [
    {'1': 'width', '3': 1, '4': 1, '5': 2, '10': 'width'},
    {'1': 'color', '3': 2, '4': 3, '5': 2, '10': 'color'},
  ],
};

/// Descriptor for `Stroke`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List strokeDescriptor = $convert.base64Decode(
    'CgZTdHJva2USFAoFd2lkdGgYASABKAJSBXdpZHRoEhQKBWNvbG9yGAIgAygCUgVjb2xvcg==');

@$core.Deprecated('Use shadowDescriptor instead')
const Shadow$json = {
  '1': 'Shadow',
  '2': [
    {'1': 'color', '3': 1, '4': 3, '5': 2, '10': 'color'},
    {'1': 'offset', '3': 2, '4': 3, '5': 2, '10': 'offset'},
    {'1': 'blur', '3': 3, '4': 1, '5': 2, '10': 'blur'},
  ],
};

/// Descriptor for `Shadow`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shadowDescriptor = $convert.base64Decode(
    'CgZTaGFkb3cSFAoFY29sb3IYASADKAJSBWNvbG9yEhYKBm9mZnNldBgCIAMoAlIGb2Zmc2V0Eh'
    'IKBGJsdXIYAyABKAJSBGJsdXI=');

@$core.Deprecated('Use actionDescriptor instead')
const Action$json = {
  '1': 'Action',
  '2': [
    {
      '1': 'media',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaAction',
      '9': 0,
      '10': 'media'
    },
    {
      '1': 'audience_look',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'audienceLook'
    },
    {
      '1': 'stage_layout',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.StageLayoutAction',
      '9': 0,
      '10': 'stageLayout'
    },
    {'1': 'timer', '3': 4, '4': 1, '5': 9, '9': 0, '10': 'timer'},
    {'1': 'clear', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'clear'},
    {'1': 'prop', '3': 6, '4': 1, '5': 9, '9': 0, '10': 'prop'},
    {'1': 'message', '3': 7, '4': 1, '5': 9, '9': 0, '10': 'message'},
    {'1': 'other', '3': 8, '4': 1, '5': 9, '9': 0, '10': 'other'},
    {'1': 'clear_group', '3': 9, '4': 1, '5': 9, '9': 0, '10': 'clearGroup'},
    {'1': 'stage_only', '3': 10, '4': 1, '5': 8, '9': 0, '10': 'stageOnly'},
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Action`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List actionDescriptor = $convert.base64Decode(
    'CgZBY3Rpb24SNwoFbWVkaWEYASABKAsyHy5teXByZXNlbnRlci5hcGkudjEuTWVkaWFBY3Rpb2'
    '5IAFIFbWVkaWESJQoNYXVkaWVuY2VfbG9vaxgCIAEoCUgAUgxhdWRpZW5jZUxvb2sSSgoMc3Rh'
    'Z2VfbGF5b3V0GAMgASgLMiUubXlwcmVzZW50ZXIuYXBpLnYxLlN0YWdlTGF5b3V0QWN0aW9uSA'
    'BSC3N0YWdlTGF5b3V0EhYKBXRpbWVyGAQgASgJSABSBXRpbWVyEhYKBWNsZWFyGAUgASgJSABS'
    'BWNsZWFyEhQKBHByb3AYBiABKAlIAFIEcHJvcBIaCgdtZXNzYWdlGAcgASgJSABSB21lc3NhZ2'
    'USFgoFb3RoZXIYCCABKAlIAFIFb3RoZXISIQoLY2xlYXJfZ3JvdXAYCSABKAlIAFIKY2xlYXJH'
    'cm91cBIfCgpzdGFnZV9vbmx5GAogASgISABSCXN0YWdlT25seUIGCgRraW5k');

@$core.Deprecated('Use mediaActionDescriptor instead')
const MediaAction$json = {
  '1': 'MediaAction',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
    {'1': 'foreground', '3': 2, '4': 1, '5': 8, '10': 'foreground'},
    {'1': 'looping', '3': 3, '4': 1, '5': 8, '10': 'looping'},
  ],
};

/// Descriptor for `MediaAction`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mediaActionDescriptor = $convert.base64Decode(
    'CgtNZWRpYUFjdGlvbhISCgRwYXRoGAEgASgJUgRwYXRoEh4KCmZvcmVncm91bmQYAiABKAhSCm'
    'ZvcmVncm91bmQSGAoHbG9vcGluZxgDIAEoCFIHbG9vcGluZw==');

@$core.Deprecated('Use stageLayoutActionDescriptor instead')
const StageLayoutAction$json = {
  '1': 'StageLayoutAction',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
  ],
};

/// Descriptor for `StageLayoutAction`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stageLayoutActionDescriptor = $convert.base64Decode(
    'ChFTdGFnZUxheW91dEFjdGlvbhIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEhIKBG5hbW'
    'UYAiABKAlSBG5hbWU=');

@$core.Deprecated('Use transitionDescriptor instead')
const Transition$json = {
  '1': 'Transition',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'duration', '3': 2, '4': 1, '5': 2, '10': 'duration'},
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'direction',
      '17': true
    },
  ],
  '8': [
    {'1': '_direction'},
  ],
};

/// Descriptor for `Transition`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List transitionDescriptor = $convert.base64Decode(
    'CgpUcmFuc2l0aW9uEhIKBG5hbWUYASABKAlSBG5hbWUSGgoIZHVyYXRpb24YAiABKAJSCGR1cm'
    'F0aW9uEiEKCWRpcmVjdGlvbhgDIAEoCUgAUglkaXJlY3Rpb26IAQFCDAoKX2RpcmVjdGlvbg==');

@$core.Deprecated('Use editTemplateDescriptor instead')
const EditTemplate$json = {
  '1': 'EditTemplate',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'base_revision', '3': 2, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'replace',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Template',
      '9': 0,
      '10': 'replace'
    },
    {
      '1': 'delete',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'delete'
    },
  ],
  '8': [
    {'1': 'change'},
  ],
};

/// Descriptor for `EditTemplate`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editTemplateDescriptor = $convert.base64Decode(
    'CgxFZGl0VGVtcGxhdGUSDgoCaWQYASABKAlSAmlkEiMKDWJhc2VfcmV2aXNpb24YAiABKARSDG'
    'Jhc2VSZXZpc2lvbhI4CgdyZXBsYWNlGAMgASgLMhwubXlwcmVzZW50ZXIuYXBpLnYxLlRlbXBs'
    'YXRlSABSB3JlcGxhY2USMwoGZGVsZXRlGAQgASgLMhkubXlwcmVzZW50ZXIuYXBpLnYxLkVtcH'
    'R5SABSBmRlbGV0ZUIICgZjaGFuZ2U=');

@$core.Deprecated('Use editRundownDescriptor instead')
const EditRundown$json = {
  '1': 'EditRundown',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'base_revision', '3': 2, '4': 1, '5': 4, '10': 'baseRevision'},
    {
      '1': 'replace',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Rundown',
      '9': 0,
      '10': 'replace'
    },
    {
      '1': 'delete',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Empty',
      '9': 0,
      '10': 'delete'
    },
    {
      '1': 'create',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.NewRundown',
      '9': 0,
      '10': 'create'
    },
    {
      '1': 'apply_countdown',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.LiveCountdownTarget',
      '10': 'applyCountdown'
    },
  ],
  '8': [
    {'1': 'change'},
  ],
};

/// Descriptor for `EditRundown`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List editRundownDescriptor = $convert.base64Decode(
    'CgtFZGl0UnVuZG93bhIOCgJpZBgBIAEoCVICaWQSIwoNYmFzZV9yZXZpc2lvbhgCIAEoBFIMYm'
    'FzZVJldmlzaW9uEjcKB3JlcGxhY2UYAyABKAsyGy5teXByZXNlbnRlci5hcGkudjEuUnVuZG93'
    'bkgAUgdyZXBsYWNlEjMKBmRlbGV0ZRgEIAEoCzIZLm15cHJlc2VudGVyLmFwaS52MS5FbXB0eU'
    'gAUgZkZWxldGUSOAoGY3JlYXRlGAUgASgLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLk5ld1J1bmRv'
    'd25IAFIGY3JlYXRlElAKD2FwcGx5X2NvdW50ZG93bhgGIAEoCzInLm15cHJlc2VudGVyLmFwaS'
    '52MS5MaXZlQ291bnRkb3duVGFyZ2V0Ug5hcHBseUNvdW50ZG93bkIICgZjaGFuZ2U=');

@$core.Deprecated('Use liveCountdownTargetDescriptor instead')
const LiveCountdownTarget$json = {
  '1': 'LiveCountdownTarget',
  '2': [
    {'1': 'segment_id', '3': 1, '4': 1, '5': 9, '10': 'segmentId'},
    {
      '1': 'started',
      '3': 2,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'started',
      '17': true
    },
  ],
  '8': [
    {'1': '_started'},
  ],
};

/// Descriptor for `LiveCountdownTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List liveCountdownTargetDescriptor = $convert.base64Decode(
    'ChNMaXZlQ291bnRkb3duVGFyZ2V0Eh0KCnNlZ21lbnRfaWQYASABKAlSCXNlZ21lbnRJZBIdCg'
    'dzdGFydGVkGAIgASgBSABSB3N0YXJ0ZWSIAQFCCgoIX3N0YXJ0ZWQ=');

@$core.Deprecated('Use newRundownDescriptor instead')
const NewRundown$json = {
  '1': 'NewRundown',
  '2': [
    {'1': 'template_id', '3': 1, '4': 1, '5': 9, '10': 'templateId'},
    {'1': 'date', '3': 2, '4': 1, '5': 9, '10': 'date'},
    {'1': 'name', '3': 3, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'start_minute',
      '3': 4,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'startMinute',
      '17': true
    },
    {
      '1': 'target_end_minute',
      '3': 5,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'targetEndMinute',
      '17': true
    },
  ],
  '8': [
    {'1': '_start_minute'},
    {'1': '_target_end_minute'},
  ],
};

/// Descriptor for `NewRundown`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List newRundownDescriptor = $convert.base64Decode(
    'CgpOZXdSdW5kb3duEh8KC3RlbXBsYXRlX2lkGAEgASgJUgp0ZW1wbGF0ZUlkEhIKBGRhdGUYAi'
    'ABKAlSBGRhdGUSEgoEbmFtZRgDIAEoCVIEbmFtZRImCgxzdGFydF9taW51dGUYBCABKA1IAFIL'
    'c3RhcnRNaW51dGWIAQESLwoRdGFyZ2V0X2VuZF9taW51dGUYBSABKA1IAVIPdGFyZ2V0RW5kTW'
    'ludXRliAEBQg8KDV9zdGFydF9taW51dGVCFAoSX3RhcmdldF9lbmRfbWludXRl');

@$core.Deprecated('Use templateDescriptor instead')
const Template$json = {
  '1': 'Template',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'revision', '3': 3, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'segments',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Segment',
      '10': 'segments'
    },
  ],
};

/// Descriptor for `Template`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List templateDescriptor = $convert.base64Decode(
    'CghUZW1wbGF0ZRIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIaCghyZXZpc2'
    'lvbhgDIAEoBFIIcmV2aXNpb24SNwoIc2VnbWVudHMYBCADKAsyGy5teXByZXNlbnRlci5hcGku'
    'djEuU2VnbWVudFIIc2VnbWVudHM=');

@$core.Deprecated('Use rundownDescriptor instead')
const Rundown$json = {
  '1': 'Rundown',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'date', '3': 3, '4': 1, '5': 9, '10': 'date'},
    {'1': 'template_id', '3': 4, '4': 1, '5': 9, '10': 'templateId'},
    {'1': 'revision', '3': 5, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'segments',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Segment',
      '10': 'segments'
    },
    {'1': 'archived', '3': 7, '4': 1, '5': 8, '10': 'archived'},
    {
      '1': 'progress',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.RundownProgress',
      '10': 'progress'
    },
    {
      '1': 'start_minute',
      '3': 9,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'startMinute',
      '17': true
    },
    {
      '1': 'target_end_minute',
      '3': 10,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'targetEndMinute',
      '17': true
    },
    {
      '1': 'delete_requested_by',
      '3': 11,
      '4': 1,
      '5': 9,
      '10': 'deleteRequestedBy'
    },
  ],
  '8': [
    {'1': '_start_minute'},
    {'1': '_target_end_minute'},
  ],
};

/// Descriptor for `Rundown`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rundownDescriptor = $convert.base64Decode(
    'CgdSdW5kb3duEg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEhIKBGRhdGUYAy'
    'ABKAlSBGRhdGUSHwoLdGVtcGxhdGVfaWQYBCABKAlSCnRlbXBsYXRlSWQSGgoIcmV2aXNpb24Y'
    'BSABKARSCHJldmlzaW9uEjcKCHNlZ21lbnRzGAYgAygLMhsubXlwcmVzZW50ZXIuYXBpLnYxLl'
    'NlZ21lbnRSCHNlZ21lbnRzEhoKCGFyY2hpdmVkGAcgASgIUghhcmNoaXZlZBI/Cghwcm9ncmVz'
    'cxgIIAEoCzIjLm15cHJlc2VudGVyLmFwaS52MS5SdW5kb3duUHJvZ3Jlc3NSCHByb2dyZXNzEi'
    'YKDHN0YXJ0X21pbnV0ZRgJIAEoDUgAUgtzdGFydE1pbnV0ZYgBARIvChF0YXJnZXRfZW5kX21p'
    'bnV0ZRgKIAEoDUgBUg90YXJnZXRFbmRNaW51dGWIAQESLgoTZGVsZXRlX3JlcXVlc3RlZF9ieR'
    'gLIAEoCVIRZGVsZXRlUmVxdWVzdGVkQnlCDwoNX3N0YXJ0X21pbnV0ZUIUChJfdGFyZ2V0X2Vu'
    'ZF9taW51dGU=');

@$core.Deprecated('Use segmentDescriptor instead')
const Segment$json = {
  '1': 'Segment',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'receives',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.Receives',
      '10': 'receives'
    },
    {
      '1': 'items',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.Item',
      '10': 'items'
    },
    {
      '1': 'media',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.SegmentMedia',
      '10': 'media'
    },
    {'1': 'from_template', '3': 5, '4': 1, '5': 8, '10': 'fromTemplate'},
  ],
};

/// Descriptor for `Segment`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List segmentDescriptor = $convert.base64Decode(
    'CgdTZWdtZW50Eg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEjgKCHJlY2Vpdm'
    'VzGAMgASgOMhwubXlwcmVzZW50ZXIuYXBpLnYxLlJlY2VpdmVzUghyZWNlaXZlcxIuCgVpdGVt'
    'cxgEIAMoCzIYLm15cHJlc2VudGVyLmFwaS52MS5JdGVtUgVpdGVtcxI2CgVtZWRpYRgGIAEoCz'
    'IgLm15cHJlc2VudGVyLmFwaS52MS5TZWdtZW50TWVkaWFSBW1lZGlhEiMKDWZyb21fdGVtcGxh'
    'dGUYBSABKAhSDGZyb21UZW1wbGF0ZQ==');

@$core.Deprecated('Use itemDescriptor instead')
const Item$json = {
  '1': 'Item',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'level',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.ItemLevel',
      '10': 'level'
    },
    {
      '1': 'presentation',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PresentationItem',
      '9': 0,
      '10': 'presentation'
    },
    {
      '1': 'media',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.MediaItem',
      '9': 0,
      '10': 'media'
    },
    {'1': 'placeholder', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'placeholder'},
    {'1': 'cue', '3': 6, '4': 1, '5': 9, '9': 0, '10': 'cue'},
    {'1': 'stage_note', '3': 7, '4': 1, '5': 9, '9': 0, '10': 'stageNote'},
    {'1': 'laptop', '3': 19, '4': 1, '5': 9, '9': 0, '10': 'laptop'},
    {'1': 'operator_note', '3': 8, '4': 1, '5': 9, '10': 'operatorNote'},
    {
      '1': 'duration_seconds',
      '3': 9,
      '4': 1,
      '5': 13,
      '9': 1,
      '10': 'durationSeconds',
      '17': true
    },
    {
      '1': 'placement',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanPlacement',
      '10': 'placement'
    },
    {
      '1': 'clarification',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.PlanClarification',
      '10': 'clarification'
    },
    {'1': 'library_category', '3': 12, '4': 1, '5': 9, '10': 'libraryCategory'},
    {'1': 'planning_title', '3': 13, '4': 1, '5': 9, '10': 'planningTitle'},
    {'1': 'liturgy_text', '3': 14, '4': 1, '5': 9, '10': 'liturgyText'},
    {'1': 'sung_language', '3': 15, '4': 1, '5': 9, '10': 'sungLanguage'},
    {'1': 'sequence_id', '3': 16, '4': 1, '5': 9, '10': 'sequenceId'},
    {'1': 'speaker', '3': 17, '4': 1, '5': 9, '10': 'speaker'},
    {'1': 'topic', '3': 18, '4': 1, '5': 9, '10': 'topic'},
  ],
  '8': [
    {'1': 'kind'},
    {'1': '_duration_seconds'},
  ],
};

/// Descriptor for `Item`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List itemDescriptor = $convert.base64Decode(
    'CgRJdGVtEg4KAmlkGAEgASgJUgJpZBIzCgVsZXZlbBgCIAEoDjIdLm15cHJlc2VudGVyLmFwaS'
    '52MS5JdGVtTGV2ZWxSBWxldmVsEkoKDHByZXNlbnRhdGlvbhgDIAEoCzIkLm15cHJlc2VudGVy'
    'LmFwaS52MS5QcmVzZW50YXRpb25JdGVtSABSDHByZXNlbnRhdGlvbhI1CgVtZWRpYRgEIAEoCz'
    'IdLm15cHJlc2VudGVyLmFwaS52MS5NZWRpYUl0ZW1IAFIFbWVkaWESIgoLcGxhY2Vob2xkZXIY'
    'BSABKAlIAFILcGxhY2Vob2xkZXISEgoDY3VlGAYgASgJSABSA2N1ZRIfCgpzdGFnZV9ub3RlGA'
    'cgASgJSABSCXN0YWdlTm90ZRIYCgZsYXB0b3AYEyABKAlIAFIGbGFwdG9wEiMKDW9wZXJhdG9y'
    'X25vdGUYCCABKAlSDG9wZXJhdG9yTm90ZRIuChBkdXJhdGlvbl9zZWNvbmRzGAkgASgNSAFSD2'
    'R1cmF0aW9uU2Vjb25kc4gBARI/CglwbGFjZW1lbnQYCiABKAsyIS5teXByZXNlbnRlci5hcGku'
    'djEuUGxhblBsYWNlbWVudFIJcGxhY2VtZW50EksKDWNsYXJpZmljYXRpb24YCyABKAsyJS5teX'
    'ByZXNlbnRlci5hcGkudjEuUGxhbkNsYXJpZmljYXRpb25SDWNsYXJpZmljYXRpb24SKQoQbGli'
    'cmFyeV9jYXRlZ29yeRgMIAEoCVIPbGlicmFyeUNhdGVnb3J5EiUKDnBsYW5uaW5nX3RpdGxlGA'
    '0gASgJUg1wbGFubmluZ1RpdGxlEiEKDGxpdHVyZ3lfdGV4dBgOIAEoCVILbGl0dXJneVRleHQS'
    'IwoNc3VuZ19sYW5ndWFnZRgPIAEoCVIMc3VuZ0xhbmd1YWdlEh8KC3NlcXVlbmNlX2lkGBAgAS'
    'gJUgpzZXF1ZW5jZUlkEhgKB3NwZWFrZXIYESABKAlSB3NwZWFrZXISFAoFdG9waWMYEiABKAlS'
    'BXRvcGljQgYKBGtpbmRCEwoRX2R1cmF0aW9uX3NlY29uZHM=');

@$core.Deprecated('Use planPlacementDescriptor instead')
const PlanPlacement$json = {
  '1': 'PlanPlacement',
  '2': [
    {'1': 'anchor_item_id', '3': 1, '4': 1, '5': 9, '10': 'anchorItemId'},
    {
      '1': 'position',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.PlanPosition',
      '10': 'position'
    },
    {
      '1': 'slide_index',
      '3': 3,
      '4': 1,
      '5': 13,
      '9': 0,
      '10': 'slideIndex',
      '17': true
    },
  ],
  '8': [
    {'1': '_slide_index'},
  ],
};

/// Descriptor for `PlanPlacement`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planPlacementDescriptor = $convert.base64Decode(
    'Cg1QbGFuUGxhY2VtZW50EiQKDmFuY2hvcl9pdGVtX2lkGAEgASgJUgxhbmNob3JJdGVtSWQSPA'
    'oIcG9zaXRpb24YAiABKA4yIC5teXByZXNlbnRlci5hcGkudjEuUGxhblBvc2l0aW9uUghwb3Np'
    'dGlvbhIkCgtzbGlkZV9pbmRleBgDIAEoDUgAUgpzbGlkZUluZGV4iAEBQg4KDF9zbGlkZV9pbm'
    'RleA==');

@$core.Deprecated('Use planClarificationDescriptor instead')
const PlanClarification$json = {
  '1': 'PlanClarification',
  '2': [
    {'1': 'question', '3': 1, '4': 1, '5': 9, '10': 'question'},
    {'1': 'answer', '3': 2, '4': 1, '5': 9, '10': 'answer'},
  ],
};

/// Descriptor for `PlanClarification`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planClarificationDescriptor = $convert.base64Decode(
    'ChFQbGFuQ2xhcmlmaWNhdGlvbhIaCghxdWVzdGlvbhgBIAEoCVIIcXVlc3Rpb24SFgoGYW5zd2'
    'VyGAIgASgJUgZhbnN3ZXI=');

@$core.Deprecated('Use rundownProgressDescriptor instead')
const RundownProgress$json = {
  '1': 'RundownProgress',
  '2': [
    {'1': 'item_id', '3': 1, '4': 1, '5': 9, '10': 'itemId'},
    {'1': 'done', '3': 2, '4': 3, '5': 9, '10': 'done'},
    {'1': 'run', '3': 3, '4': 1, '5': 13, '10': 'run'},
    {'1': 'skipped', '3': 4, '4': 3, '5': 9, '10': 'skipped'},
    {
      '1': 'resume',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.ResumePoint',
      '10': 'resume'
    },
  ],
};

/// Descriptor for `RundownProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rundownProgressDescriptor = $convert.base64Decode(
    'Cg9SdW5kb3duUHJvZ3Jlc3MSFwoHaXRlbV9pZBgBIAEoCVIGaXRlbUlkEhIKBGRvbmUYAiADKA'
    'lSBGRvbmUSEAoDcnVuGAMgASgNUgNydW4SGAoHc2tpcHBlZBgEIAMoCVIHc2tpcHBlZBI3CgZy'
    'ZXN1bWUYBSABKAsyHy5teXByZXNlbnRlci5hcGkudjEuUmVzdW1lUG9pbnRSBnJlc3VtZQ==');

@$core.Deprecated('Use resumePointDescriptor instead')
const ResumePoint$json = {
  '1': 'ResumePoint',
  '2': [
    {'1': 'segment_id', '3': 1, '4': 1, '5': 9, '10': 'segmentId'},
    {'1': 'presentation_id', '3': 2, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'revision', '3': 3, '4': 1, '5': 4, '10': 'revision'},
    {'1': 'slide_id', '3': 4, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'index', '3': 5, '4': 1, '5': 13, '10': 'index'},
    {'1': 'occurrence', '3': 6, '4': 1, '5': 13, '10': 'occurrence'},
    {'1': 'confirmed_ms', '3': 7, '4': 1, '5': 3, '10': 'confirmedMs'},
    {'1': 'preset', '3': 8, '4': 1, '5': 9, '10': 'preset'},
    {'1': 'hidden', '3': 9, '4': 3, '5': 9, '10': 'hidden'},
  ],
};

/// Descriptor for `ResumePoint`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List resumePointDescriptor = $convert.base64Decode(
    'CgtSZXN1bWVQb2ludBIdCgpzZWdtZW50X2lkGAEgASgJUglzZWdtZW50SWQSJwoPcHJlc2VudG'
    'F0aW9uX2lkGAIgASgJUg5wcmVzZW50YXRpb25JZBIaCghyZXZpc2lvbhgDIAEoBFIIcmV2aXNp'
    'b24SGQoIc2xpZGVfaWQYBCABKAlSB3NsaWRlSWQSFAoFaW5kZXgYBSABKA1SBWluZGV4Eh4KCm'
    '9jY3VycmVuY2UYBiABKA1SCm9jY3VycmVuY2USIQoMY29uZmlybWVkX21zGAcgASgDUgtjb25m'
    'aXJtZWRNcxIWCgZwcmVzZXQYCCABKAlSBnByZXNldBIWCgZoaWRkZW4YCSADKAlSBmhpZGRlbg'
    '==');

@$core.Deprecated('Use templateChangedDescriptor instead')
const TemplateChanged$json = {
  '1': 'TemplateChanged',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'template',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Template',
      '10': 'template'
    },
  ],
};

/// Descriptor for `TemplateChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List templateChangedDescriptor = $convert.base64Decode(
    'Cg9UZW1wbGF0ZUNoYW5nZWQSDgoCaWQYASABKAlSAmlkEhoKCHJldmlzaW9uGAIgASgEUghyZX'
    'Zpc2lvbhI4Cgh0ZW1wbGF0ZRgDIAEoCzIcLm15cHJlc2VudGVyLmFwaS52MS5UZW1wbGF0ZVII'
    'dGVtcGxhdGU=');

@$core.Deprecated('Use rundownChangedDescriptor instead')
const RundownChanged$json = {
  '1': 'RundownChanged',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'revision', '3': 2, '4': 1, '5': 4, '10': 'revision'},
    {
      '1': 'rundown',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.Rundown',
      '10': 'rundown'
    },
  ],
};

/// Descriptor for `RundownChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rundownChangedDescriptor = $convert.base64Decode(
    'Cg5SdW5kb3duQ2hhbmdlZBIOCgJpZBgBIAEoCVICaWQSGgoIcmV2aXNpb24YAiABKARSCHJldm'
    'lzaW9uEjUKB3J1bmRvd24YAyABKAsyGy5teXByZXNlbnRlci5hcGkudjEuUnVuZG93blIHcnVu'
    'ZG93bg==');

@$core.Deprecated('Use getHealthDescriptor instead')
const GetHealth$json = {
  '1': 'GetHealth',
  '2': [
    {'1': 'program_return', '3': 2, '4': 1, '5': 8, '10': 'programReturn'},
    {'1': 'recheck', '3': 1, '4': 1, '5': 8, '10': 'recheck'},
  ],
};

/// Descriptor for `GetHealth`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getHealthDescriptor = $convert.base64Decode(
    'CglHZXRIZWFsdGgSJQoOcHJvZ3JhbV9yZXR1cm4YAiABKAhSDXByb2dyYW1SZXR1cm4SGAoHcm'
    'VjaGVjaxgBIAEoCFIHcmVjaGVjaw==');

@$core.Deprecated('Use applyFixesDescriptor instead')
const ApplyFixes$json = {
  '1': 'ApplyFixes',
  '2': [
    {'1': 'ids', '3': 1, '4': 3, '5': 9, '10': 'ids'},
    {'1': 'all_safe', '3': 2, '4': 1, '5': 8, '10': 'allSafe'},
  ],
};

/// Descriptor for `ApplyFixes`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyFixesDescriptor = $convert.base64Decode(
    'CgpBcHBseUZpeGVzEhAKA2lkcxgBIAMoCVIDaWRzEhkKCGFsbF9zYWZlGAIgASgIUgdhbGxTYW'
    'Zl');

@$core.Deprecated('Use undoFixDescriptor instead')
const UndoFix$json = {
  '1': 'UndoFix',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `UndoFix`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List undoFixDescriptor =
    $convert.base64Decode('CgdVbmRvRml4Eg4KAmlkGAEgASgJUgJpZA==');

@$core.Deprecated('Use healthReportDescriptor instead')
const HealthReport$json = {
  '1': 'HealthReport',
  '2': [
    {'1': 'score', '3': 1, '4': 1, '5': 13, '10': 'score'},
    {
      '1': 'level',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HealthLevel',
      '10': 'level'
    },
    {
      '1': 'findings',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.HealthFinding',
      '10': 'findings'
    },
    {'1': 'checked_ms', '3': 4, '4': 1, '5': 3, '10': 'checkedMs'},
    {
      '1': 'sources',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.StudioSource',
      '10': 'sources'
    },
    {
      '1': 'not_checked',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.NotChecked',
      '10': 'notChecked'
    },
    {
      '1': 'backup',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BackupProgress',
      '10': 'backup'
    },
    {
      '1': 'booth',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.api.v1.BoothHealth',
      '10': 'booth'
    },
  ],
};

/// Descriptor for `HealthReport`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List healthReportDescriptor = $convert.base64Decode(
    'CgxIZWFsdGhSZXBvcnQSFAoFc2NvcmUYASABKA1SBXNjb3JlEjUKBWxldmVsGAIgASgOMh8ubX'
    'lwcmVzZW50ZXIuYXBpLnYxLkhlYWx0aExldmVsUgVsZXZlbBI9CghmaW5kaW5ncxgDIAMoCzIh'
    'Lm15cHJlc2VudGVyLmFwaS52MS5IZWFsdGhGaW5kaW5nUghmaW5kaW5ncxIdCgpjaGVja2VkX2'
    '1zGAQgASgDUgljaGVja2VkTXMSOgoHc291cmNlcxgFIAMoCzIgLm15cHJlc2VudGVyLmFwaS52'
    'MS5TdHVkaW9Tb3VyY2VSB3NvdXJjZXMSPwoLbm90X2NoZWNrZWQYBiADKAsyHi5teXByZXNlbn'
    'Rlci5hcGkudjEuTm90Q2hlY2tlZFIKbm90Q2hlY2tlZBI6CgZiYWNrdXAYCCABKAsyIi5teXBy'
    'ZXNlbnRlci5hcGkudjEuQmFja3VwUHJvZ3Jlc3NSBmJhY2t1cBI1CgVib290aBgHIAEoCzIfLm'
    '15cHJlc2VudGVyLmFwaS52MS5Cb290aEhlYWx0aFIFYm9vdGg=');

@$core.Deprecated('Use backupProgressDescriptor instead')
const BackupProgress$json = {
  '1': 'BackupProgress',
  '2': [
    {'1': 'state', '3': 1, '4': 1, '5': 9, '10': 'state'},
    {'1': 'rundown', '3': 2, '4': 1, '5': 9, '10': 'rundown'},
    {'1': 'done', '3': 3, '4': 1, '5': 4, '10': 'done'},
    {'1': 'total', '3': 4, '4': 1, '5': 4, '10': 'total'},
    {'1': 'speed', '3': 5, '4': 1, '5': 4, '10': 'speed'},
    {'1': 'saved', '3': 6, '4': 1, '5': 4, '10': 'saved'},
    {'1': 'expires', '3': 7, '4': 1, '5': 4, '10': 'expires'},
    {'1': 'mode', '3': 8, '4': 1, '5': 9, '10': 'mode'},
    {'1': 'data_saved', '3': 9, '4': 1, '5': 4, '10': 'dataSaved'},
  ],
};

/// Descriptor for `BackupProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List backupProgressDescriptor = $convert.base64Decode(
    'Cg5CYWNrdXBQcm9ncmVzcxIUCgVzdGF0ZRgBIAEoCVIFc3RhdGUSGAoHcnVuZG93bhgCIAEoCV'
    'IHcnVuZG93bhISCgRkb25lGAMgASgEUgRkb25lEhQKBXRvdGFsGAQgASgEUgV0b3RhbBIUCgVz'
    'cGVlZBgFIAEoBFIFc3BlZWQSFAoFc2F2ZWQYBiABKARSBXNhdmVkEhgKB2V4cGlyZXMYByABKA'
    'RSB2V4cGlyZXMSEgoEbW9kZRgIIAEoCVIEbW9kZRIdCgpkYXRhX3NhdmVkGAkgASgEUglkYXRh'
    'U2F2ZWQ=');

@$core.Deprecated('Use boothHealthDescriptor instead')
const BoothHealth$json = {
  '1': 'BoothHealth',
  '2': [
    {'1': 'adapter', '3': 1, '4': 1, '5': 9, '10': 'adapter'},
    {
      '1': 'software_renderer',
      '3': 2,
      '4': 1,
      '5': 8,
      '10': 'softwareRenderer'
    },
    {'1': 'vulkan_video', '3': 3, '4': 1, '5': 8, '10': 'vulkanVideo'},
    {'1': 'frame_budget_us', '3': 4, '4': 1, '5': 13, '10': 'frameBudgetUs'},
    {'1': 'work_p99_us', '3': 5, '4': 1, '5': 13, '10': 'workP99Us'},
    {'1': 'frames', '3': 6, '4': 1, '5': 13, '10': 'frames'},
    {'1': 'missed', '3': 7, '4': 1, '5': 13, '10': 'missed'},
    {
      '1': 'texture_cache_mib',
      '3': 8,
      '4': 1,
      '5': 13,
      '10': 'textureCacheMib'
    },
    {
      '1': 'audio',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.AudioSink',
      '10': 'audio'
    },
    {'1': 'software_videos', '3': 10, '4': 1, '5': 13, '10': 'softwareVideos'},
    {
      '1': 'accelerated_videos',
      '3': 11,
      '4': 1,
      '5': 13,
      '10': 'acceleratedVideos'
    },
    {'1': 'failed_videos', '3': 12, '4': 1, '5': 13, '10': 'failedVideos'},
    {'1': 'stale', '3': 13, '4': 1, '5': 8, '10': 'stale'},
    {
      '1': 'displays',
      '3': 14,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.DisplayLink',
      '10': 'displays'
    },
    {'1': 'peak_work_us', '3': 15, '4': 1, '5': 13, '10': 'peakWorkUs'},
    {'1': 'peak_readback_us', '3': 16, '4': 1, '5': 13, '10': 'peakReadbackUs'},
  ],
};

/// Descriptor for `BoothHealth`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List boothHealthDescriptor = $convert.base64Decode(
    'CgtCb290aEhlYWx0aBIYCgdhZGFwdGVyGAEgASgJUgdhZGFwdGVyEisKEXNvZnR3YXJlX3Jlbm'
    'RlcmVyGAIgASgIUhBzb2Z0d2FyZVJlbmRlcmVyEiEKDHZ1bGthbl92aWRlbxgDIAEoCFILdnVs'
    'a2FuVmlkZW8SJgoPZnJhbWVfYnVkZ2V0X3VzGAQgASgNUg1mcmFtZUJ1ZGdldFVzEh4KC3dvcm'
    'tfcDk5X3VzGAUgASgNUgl3b3JrUDk5VXMSFgoGZnJhbWVzGAYgASgNUgZmcmFtZXMSFgoGbWlz'
    'c2VkGAcgASgNUgZtaXNzZWQSKgoRdGV4dHVyZV9jYWNoZV9taWIYCCABKA1SD3RleHR1cmVDYW'
    'NoZU1pYhIzCgVhdWRpbxgJIAEoDjIdLm15cHJlc2VudGVyLmFwaS52MS5BdWRpb1NpbmtSBWF1'
    'ZGlvEicKD3NvZnR3YXJlX3ZpZGVvcxgKIAEoDVIOc29mdHdhcmVWaWRlb3MSLQoSYWNjZWxlcm'
    'F0ZWRfdmlkZW9zGAsgASgNUhFhY2NlbGVyYXRlZFZpZGVvcxIjCg1mYWlsZWRfdmlkZW9zGAwg'
    'ASgNUgxmYWlsZWRWaWRlb3MSFAoFc3RhbGUYDSABKAhSBXN0YWxlEjsKCGRpc3BsYXlzGA4gAy'
    'gLMh8ubXlwcmVzZW50ZXIuYXBpLnYxLkRpc3BsYXlMaW5rUghkaXNwbGF5cxIgCgxwZWFrX3dv'
    'cmtfdXMYDyABKA1SCnBlYWtXb3JrVXMSKAoQcGVha19yZWFkYmFja191cxgQIAEoDVIOcGVha1'
    'JlYWRiYWNrVXM=');

@$core.Deprecated('Use displayLinkDescriptor instead')
const DisplayLink$json = {
  '1': 'DisplayLink',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'width', '3': 2, '4': 1, '5': 13, '10': 'width'},
    {'1': 'height', '3': 3, '4': 1, '5': 13, '10': 'height'},
    {'1': 'window_failed', '3': 4, '4': 1, '5': 8, '10': 'windowFailed'},
    {'1': 'signal', '3': 5, '4': 1, '5': 9, '10': 'signal'},
    {
      '1': 'sdi_problem',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.SdiProblem',
      '10': 'sdiProblem'
    },
  ],
};

/// Descriptor for `DisplayLink`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List displayLinkDescriptor = $convert.base64Decode(
    'CgtEaXNwbGF5TGluaxIbCglzY3JlZW5faWQYASABKAlSCHNjcmVlbklkEhQKBXdpZHRoGAIgAS'
    'gNUgV3aWR0aBIWCgZoZWlnaHQYAyABKA1SBmhlaWdodBIjCg13aW5kb3dfZmFpbGVkGAQgASgI'
    'Ugx3aW5kb3dGYWlsZWQSFgoGc2lnbmFsGAUgASgJUgZzaWduYWwSPwoLc2RpX3Byb2JsZW0YBi'
    'ABKA4yHi5teXByZXNlbnRlci5hcGkudjEuU2RpUHJvYmxlbVIKc2RpUHJvYmxlbQ==');

@$core.Deprecated('Use studioSourceDescriptor instead')
const StudioSource$json = {
  '1': 'StudioSource',
  '2': [
    {
      '1': 'app',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.StudioApp',
      '10': 'app'
    },
    {'1': 'set_up', '3': 2, '4': 1, '5': 8, '10': 'setUp'},
    {'1': 'reachable', '3': 3, '4': 1, '5': 8, '10': 'reachable'},
    {'1': 'version', '3': 4, '4': 1, '5': 9, '10': 'version'},
    {'1': 'problem', '3': 5, '4': 1, '5': 9, '10': 'problem'},
    {'1': 'fps_numerator', '3': 6, '4': 1, '5': 13, '10': 'fpsNumerator'},
    {'1': 'fps_denominator', '3': 7, '4': 1, '5': 13, '10': 'fpsDenominator'},
    {'1': 'saved_rate', '3': 8, '4': 1, '5': 8, '10': 'savedRate'},
    {'1': 'render_seconds', '3': 9, '4': 1, '5': 13, '10': 'renderSeconds'},
    {'1': 'render_frames', '3': 10, '4': 1, '5': 13, '10': 'renderFrames'},
    {'1': 'render_missed', '3': 11, '4': 1, '5': 13, '10': 'renderMissed'},
    {
      '1': 'streaming',
      '3': 12,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'streaming',
      '17': true
    },
    {
      '1': 'recording',
      '3': 13,
      '4': 1,
      '5': 8,
      '9': 1,
      '10': 'recording',
      '17': true
    },
    {'1': 'reconnecting', '3': 14, '4': 1, '5': 8, '10': 'reconnecting'},
    {'1': 'recording_paused', '3': 15, '4': 1, '5': 8, '10': 'recordingPaused'},
    {'1': 'program', '3': 16, '4': 1, '5': 9, '10': 'program'},
    {
      '1': 'presenter_active',
      '3': 17,
      '4': 1,
      '5': 8,
      '9': 2,
      '10': 'presenterActive',
      '17': true
    },
    {'1': 'stream_seconds', '3': 18, '4': 1, '5': 13, '10': 'streamSeconds'},
    {'1': 'stream_skipped', '3': 19, '4': 1, '5': 13, '10': 'streamSkipped'},
    {'1': 'stream_kbps', '3': 20, '4': 1, '5': 13, '10': 'streamKbps'},
    {
      '1': 'congestion_percent',
      '3': 21,
      '4': 1,
      '5': 13,
      '10': 'congestionPercent'
    },
    {
      '1': 'paths',
      '3': 22,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.api.v1.SignalPath',
      '10': 'paths'
    },
    {'1': 'return_jpeg', '3': 24, '4': 1, '5': 12, '10': 'returnJpeg'},
    {'1': 'observed_at_ms', '3': 23, '4': 1, '5': 4, '10': 'observedAtMs'},
  ],
  '8': [
    {'1': '_streaming'},
    {'1': '_recording'},
    {'1': '_presenter_active'},
  ],
};

/// Descriptor for `StudioSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List studioSourceDescriptor = $convert.base64Decode(
    'CgxTdHVkaW9Tb3VyY2USLwoDYXBwGAEgASgOMh0ubXlwcmVzZW50ZXIuYXBpLnYxLlN0dWRpb0'
    'FwcFIDYXBwEhUKBnNldF91cBgCIAEoCFIFc2V0VXASHAoJcmVhY2hhYmxlGAMgASgIUglyZWFj'
    'aGFibGUSGAoHdmVyc2lvbhgEIAEoCVIHdmVyc2lvbhIYCgdwcm9ibGVtGAUgASgJUgdwcm9ibG'
    'VtEiMKDWZwc19udW1lcmF0b3IYBiABKA1SDGZwc051bWVyYXRvchInCg9mcHNfZGVub21pbmF0'
    'b3IYByABKA1SDmZwc0Rlbm9taW5hdG9yEh0KCnNhdmVkX3JhdGUYCCABKAhSCXNhdmVkUmF0ZR'
    'IlCg5yZW5kZXJfc2Vjb25kcxgJIAEoDVINcmVuZGVyU2Vjb25kcxIjCg1yZW5kZXJfZnJhbWVz'
    'GAogASgNUgxyZW5kZXJGcmFtZXMSIwoNcmVuZGVyX21pc3NlZBgLIAEoDVIMcmVuZGVyTWlzc2'
    'VkEiEKCXN0cmVhbWluZxgMIAEoCEgAUglzdHJlYW1pbmeIAQESIQoJcmVjb3JkaW5nGA0gASgI'
    'SAFSCXJlY29yZGluZ4gBARIiCgxyZWNvbm5lY3RpbmcYDiABKAhSDHJlY29ubmVjdGluZxIpCh'
    'ByZWNvcmRpbmdfcGF1c2VkGA8gASgIUg9yZWNvcmRpbmdQYXVzZWQSGAoHcHJvZ3JhbRgQIAEo'
    'CVIHcHJvZ3JhbRIuChBwcmVzZW50ZXJfYWN0aXZlGBEgASgISAJSD3ByZXNlbnRlckFjdGl2ZY'
    'gBARIlCg5zdHJlYW1fc2Vjb25kcxgSIAEoDVINc3RyZWFtU2Vjb25kcxIlCg5zdHJlYW1fc2tp'
    'cHBlZBgTIAEoDVINc3RyZWFtU2tpcHBlZBIfCgtzdHJlYW1fa2JwcxgUIAEoDVIKc3RyZWFtS2'
    'JwcxItChJjb25nZXN0aW9uX3BlcmNlbnQYFSABKA1SEWNvbmdlc3Rpb25QZXJjZW50EjQKBXBh'
    'dGhzGBYgAygLMh4ubXlwcmVzZW50ZXIuYXBpLnYxLlNpZ25hbFBhdGhSBXBhdGhzEh8KC3JldH'
    'Vybl9qcGVnGBggASgMUgpyZXR1cm5KcGVnEiQKDm9ic2VydmVkX2F0X21zGBcgASgEUgxvYnNl'
    'cnZlZEF0TXNCDAoKX3N0cmVhbWluZ0IMCgpfcmVjb3JkaW5nQhMKEV9wcmVzZW50ZXJfYWN0aX'
    'Zl');

@$core.Deprecated('Use signalPathDescriptor instead')
const SignalPath$json = {
  '1': 'SignalPath',
  '2': [
    {'1': 'screen_id', '3': 1, '4': 1, '5': 9, '10': 'screenId'},
    {'1': 'input', '3': 2, '4': 1, '5': 9, '10': 'input'},
    {
      '1': 'in_program',
      '3': 3,
      '4': 1,
      '5': 8,
      '9': 0,
      '10': 'inProgram',
      '17': true
    },
    {'1': 'hidden', '3': 4, '4': 1, '5': 8, '10': 'hidden'},
    {'1': 'muted', '3': 5, '4': 1, '5': 8, '9': 1, '10': 'muted', '17': true},
    {
      '1': 'audio_detected',
      '3': 6,
      '4': 1,
      '5': 8,
      '9': 2,
      '10': 'audioDetected',
      '17': true
    },
    {
      '1': 'alpha_mismatch',
      '3': 7,
      '4': 1,
      '5': 8,
      '9': 3,
      '10': 'alphaMismatch',
      '17': true
    },
    {'1': 'receivers', '3': 8, '4': 1, '5': 13, '10': 'receivers'},
    {'1': 'tally', '3': 9, '4': 1, '5': 8, '10': 'tally'},
    {'1': 'preview', '3': 10, '4': 1, '5': 8, '10': 'preview'},
    {'1': 'sender_observed', '3': 11, '4': 1, '5': 8, '10': 'senderObserved'},
    {'1': 'occluded', '3': 12, '4': 1, '5': 8, '10': 'occluded'},
    {'1': 'source', '3': 13, '4': 1, '5': 9, '10': 'source'},
    {'1': 'wrong_host', '3': 14, '4': 1, '5': 8, '10': 'wrongHost'},
    {'1': 'audio_gap', '3': 15, '4': 1, '5': 8, '10': 'audioGap'},
    {
      '1': 'video_overrun_permille',
      '3': 16,
      '4': 1,
      '5': 13,
      '10': 'videoOverrunPermille'
    },
    {
      '1': 'last_video_ms',
      '3': 17,
      '4': 1,
      '5': 13,
      '9': 4,
      '10': 'lastVideoMs',
      '17': true
    },
    {
      '1': 'pending_video_ms',
      '3': 18,
      '4': 1,
      '5': 13,
      '9': 5,
      '10': 'pendingVideoMs',
      '17': true
    },
    {'1': 'can_test', '3': 19, '4': 1, '5': 8, '10': 'canTest'},
    {'1': 'pattern_at_ms', '3': 20, '4': 1, '5': 4, '10': 'patternAtMs'},
  ],
  '8': [
    {'1': '_in_program'},
    {'1': '_muted'},
    {'1': '_audio_detected'},
    {'1': '_alpha_mismatch'},
    {'1': '_last_video_ms'},
    {'1': '_pending_video_ms'},
  ],
};

/// Descriptor for `SignalPath`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List signalPathDescriptor = $convert.base64Decode(
    'CgpTaWduYWxQYXRoEhsKCXNjcmVlbl9pZBgBIAEoCVIIc2NyZWVuSWQSFAoFaW5wdXQYAiABKA'
    'lSBWlucHV0EiIKCmluX3Byb2dyYW0YAyABKAhIAFIJaW5Qcm9ncmFtiAEBEhYKBmhpZGRlbhgE'
    'IAEoCFIGaGlkZGVuEhkKBW11dGVkGAUgASgISAFSBW11dGVkiAEBEioKDmF1ZGlvX2RldGVjdG'
    'VkGAYgASgISAJSDWF1ZGlvRGV0ZWN0ZWSIAQESKgoOYWxwaGFfbWlzbWF0Y2gYByABKAhIA1IN'
    'YWxwaGFNaXNtYXRjaIgBARIcCglyZWNlaXZlcnMYCCABKA1SCXJlY2VpdmVycxIUCgV0YWxseR'
    'gJIAEoCFIFdGFsbHkSGAoHcHJldmlldxgKIAEoCFIHcHJldmlldxInCg9zZW5kZXJfb2JzZXJ2'
    'ZWQYCyABKAhSDnNlbmRlck9ic2VydmVkEhoKCG9jY2x1ZGVkGAwgASgIUghvY2NsdWRlZBIWCg'
    'Zzb3VyY2UYDSABKAlSBnNvdXJjZRIdCgp3cm9uZ19ob3N0GA4gASgIUgl3cm9uZ0hvc3QSGwoJ'
    'YXVkaW9fZ2FwGA8gASgIUghhdWRpb0dhcBI0ChZ2aWRlb19vdmVycnVuX3Blcm1pbGxlGBAgAS'
    'gNUhR2aWRlb092ZXJydW5QZXJtaWxsZRInCg1sYXN0X3ZpZGVvX21zGBEgASgNSARSC2xhc3RW'
    'aWRlb01ziAEBEi0KEHBlbmRpbmdfdmlkZW9fbXMYEiABKA1IBVIOcGVuZGluZ1ZpZGVvTXOIAQ'
    'ESGQoIY2FuX3Rlc3QYEyABKAhSB2NhblRlc3QSIgoNcGF0dGVybl9hdF9tcxgUIAEoBFILcGF0'
    'dGVybkF0TXNCDQoLX2luX3Byb2dyYW1CCAoGX211dGVkQhEKD19hdWRpb19kZXRlY3RlZEIRCg'
    '9fYWxwaGFfbWlzbWF0Y2hCEAoOX2xhc3RfdmlkZW9fbXNCEwoRX3BlbmRpbmdfdmlkZW9fbXM=');

@$core.Deprecated('Use notCheckedDescriptor instead')
const NotChecked$json = {
  '1': 'NotChecked',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HealthCheck',
      '10': 'kind'
    },
    {
      '1': 'app',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.StudioApp',
      '10': 'app'
    },
    {'1': 'expected', '3': 3, '4': 1, '5': 9, '10': 'expected'},
  ],
};

/// Descriptor for `NotChecked`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List notCheckedDescriptor = $convert.base64Decode(
    'CgpOb3RDaGVja2VkEjMKBGtpbmQYASABKA4yHy5teXByZXNlbnRlci5hcGkudjEuSGVhbHRoQ2'
    'hlY2tSBGtpbmQSLwoDYXBwGAIgASgOMh0ubXlwcmVzZW50ZXIuYXBpLnYxLlN0dWRpb0FwcFID'
    'YXBwEhoKCGV4cGVjdGVkGAMgASgJUghleHBlY3RlZA==');

@$core.Deprecated('Use healthFindingDescriptor instead')
const HealthFinding$json = {
  '1': 'HealthFinding',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.HealthCheck',
      '10': 'kind'
    },
    {
      '1': 'app',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.StudioApp',
      '10': 'app'
    },
    {'1': 'critical', '3': 4, '4': 1, '5': 8, '10': 'critical'},
    {'1': 'weight', '3': 5, '4': 1, '5': 13, '10': 'weight'},
    {'1': 'subject', '3': 6, '4': 1, '5': 9, '10': 'subject'},
    {'1': 'actual', '3': 7, '4': 1, '5': 9, '10': 'actual'},
    {'1': 'expected', '3': 8, '4': 1, '5': 9, '10': 'expected'},
    {
      '1': 'fix',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.FixKind',
      '10': 'fix'
    },
    {'1': 'safe', '3': 10, '4': 1, '5': 8, '10': 'safe'},
    {
      '1': 'state',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.api.v1.FixState',
      '10': 'state'
    },
    {'1': 'note', '3': 12, '4': 1, '5': 9, '10': 'note'},
    {'1': 'undo', '3': 13, '4': 1, '5': 8, '10': 'undo'},
    {'1': 'applied_ms', '3': 14, '4': 1, '5': 3, '10': 'appliedMs'},
  ],
};

/// Descriptor for `HealthFinding`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List healthFindingDescriptor = $convert.base64Decode(
    'Cg1IZWFsdGhGaW5kaW5nEg4KAmlkGAEgASgJUgJpZBIzCgRraW5kGAIgASgOMh8ubXlwcmVzZW'
    '50ZXIuYXBpLnYxLkhlYWx0aENoZWNrUgRraW5kEi8KA2FwcBgDIAEoDjIdLm15cHJlc2VudGVy'
    'LmFwaS52MS5TdHVkaW9BcHBSA2FwcBIaCghjcml0aWNhbBgEIAEoCFIIY3JpdGljYWwSFgoGd2'
    'VpZ2h0GAUgASgNUgZ3ZWlnaHQSGAoHc3ViamVjdBgGIAEoCVIHc3ViamVjdBIWCgZhY3R1YWwY'
    'ByABKAlSBmFjdHVhbBIaCghleHBlY3RlZBgIIAEoCVIIZXhwZWN0ZWQSLQoDZml4GAkgASgOMh'
    'subXlwcmVzZW50ZXIuYXBpLnYxLkZpeEtpbmRSA2ZpeBISCgRzYWZlGAogASgIUgRzYWZlEjIK'
    'BXN0YXRlGAsgASgOMhwubXlwcmVzZW50ZXIuYXBpLnYxLkZpeFN0YXRlUgVzdGF0ZRISCgRub3'
    'RlGAwgASgJUgRub3RlEhIKBHVuZG8YDSABKAhSBHVuZG8SHQoKYXBwbGllZF9tcxgOIAEoA1IJ'
    'YXBwbGllZE1z');
