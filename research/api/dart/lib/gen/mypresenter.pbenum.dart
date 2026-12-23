// This is a generated file - do not edit.
//
// Generated from mypresenter.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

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

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
