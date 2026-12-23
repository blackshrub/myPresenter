// This is a generated file - do not edit.
//
// Generated from mypresenter.proto.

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

@$core.Deprecated('Use presentationsDescriptor instead')
const Presentations$json = {
  '1': 'Presentations',
  '2': [
    {
      '1': 'items',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.Presentation',
      '10': 'items'
    },
  ],
};

/// Descriptor for `Presentations`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationsDescriptor = $convert.base64Decode(
    'Cg1QcmVzZW50YXRpb25zEi8KBWl0ZW1zGAEgAygLMhkubXlwcmVzZW50ZXIuUHJlc2VudGF0aW'
    '9uUgVpdGVtcw==');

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
      '6': '.mypresenter.Group',
      '10': 'groups'
    },
    {
      '1': 'arrangements',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.Arrangement',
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
      '6': '.mypresenter.Transition',
      '9': 3,
      '10': 'transition',
      '17': true
    },
  ],
  '8': [
    {'1': '_selected_arrangement'},
    {'1': '_ccli_song_number'},
    {'1': '_bible_reference'},
    {'1': '_transition'},
  ],
};

/// Descriptor for `Presentation`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List presentationDescriptor = $convert.base64Decode(
    'CgxQcmVzZW50YXRpb24SDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHbG'
    'licmFyeRgDIAEoCVIHbGlicmFyeRIqCgZncm91cHMYBCADKAsyEi5teXByZXNlbnRlci5Hcm91'
    'cFIGZ3JvdXBzEjwKDGFycmFuZ2VtZW50cxgFIAMoCzIYLm15cHJlc2VudGVyLkFycmFuZ2VtZW'
    '50UgxhcnJhbmdlbWVudHMSNgoUc2VsZWN0ZWRfYXJyYW5nZW1lbnQYBiABKAlIAFITc2VsZWN0'
    'ZWRBcnJhbmdlbWVudIgBARItChBjY2xpX3NvbmdfbnVtYmVyGAcgASgNSAFSDmNjbGlTb25nTn'
    'VtYmVyiAEBEiwKD2JpYmxlX3JlZmVyZW5jZRgIIAEoCUgCUg5iaWJsZVJlZmVyZW5jZYgBARI8'
    'Cgp0cmFuc2l0aW9uGAkgASgLMhcubXlwcmVzZW50ZXIuVHJhbnNpdGlvbkgDUgp0cmFuc2l0aW'
    '9uiAEBQhcKFV9zZWxlY3RlZF9hcnJhbmdlbWVudEITChFfY2NsaV9zb25nX251bWJlckISChBf'
    'YmlibGVfcmVmZXJlbmNlQg0KC190cmFuc2l0aW9u');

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
      '6': '.mypresenter.Slide',
      '10': 'slides'
    },
  ],
};

/// Descriptor for `Group`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List groupDescriptor = $convert.base64Decode(
    'CgVHcm91cBIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZRIUCgVjb2xvchgDIA'
    'MoAlIFY29sb3ISKgoGc2xpZGVzGAQgAygLMhIubXlwcmVzZW50ZXIuU2xpZGVSBnNsaWRlcw==');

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
      '6': '.mypresenter.Element',
      '10': 'elements'
    },
    {
      '1': 'actions',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.Action',
      '10': 'actions'
    },
    {'1': 'notes', '3': 8, '4': 1, '5': 9, '10': 'notes'},
    {
      '1': 'transition',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.Transition',
      '9': 0,
      '10': 'transition',
      '17': true
    },
  ],
  '8': [
    {'1': '_transition'},
  ],
};

/// Descriptor for `Slide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideDescriptor = $convert.base64Decode(
    'CgVTbGlkZRIOCgJpZBgBIAEoCVICaWQSFAoFbGFiZWwYAiABKAlSBWxhYmVsEhgKB2VuYWJsZW'
    'QYAyABKAhSB2VuYWJsZWQSEgoEc2l6ZRgEIAMoAlIEc2l6ZRIeCgpiYWNrZ3JvdW5kGAUgAygC'
    'UgpiYWNrZ3JvdW5kEjAKCGVsZW1lbnRzGAYgAygLMhQubXlwcmVzZW50ZXIuRWxlbWVudFIIZW'
    'xlbWVudHMSLQoHYWN0aW9ucxgHIAMoCzITLm15cHJlc2VudGVyLkFjdGlvblIHYWN0aW9ucxIU'
    'CgVub3RlcxgIIAEoCVIFbm90ZXMSPAoKdHJhbnNpdGlvbhgJIAEoCzIXLm15cHJlc2VudGVyLl'
    'RyYW5zaXRpb25IAFIKdHJhbnNpdGlvbogBAUINCgtfdHJhbnNpdGlvbg==');

@$core.Deprecated('Use elementDescriptor instead')
const Element$json = {
  '1': 'Element',
  '2': [
    {
      '1': 'text',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.TextBox',
      '9': 0,
      '10': 'text'
    },
    {
      '1': 'image',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.Image',
      '9': 0,
      '10': 'image'
    },
    {
      '1': 'shape',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.Shape',
      '9': 0,
      '10': 'shape'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Element`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List elementDescriptor = $convert.base64Decode(
    'CgdFbGVtZW50EioKBHRleHQYASABKAsyFC5teXByZXNlbnRlci5UZXh0Qm94SABSBHRleHQSKg'
    'oFaW1hZ2UYAiABKAsyEi5teXByZXNlbnRlci5JbWFnZUgAUgVpbWFnZRIqCgVzaGFwZRgDIAEo'
    'CzISLm15cHJlc2VudGVyLlNoYXBlSABSBXNoYXBlQgYKBGtpbmQ=');

@$core.Deprecated('Use imageDescriptor instead')
const Image$json = {
  '1': 'Image',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
    {'1': 'opacity', '3': 4, '4': 1, '5': 2, '10': 'opacity'},
  ],
};

/// Descriptor for `Image`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List imageDescriptor = $convert.base64Decode(
    'CgVJbWFnZRISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHJlY3QYAiADKAJSBHJlY3QSEgoEcGF0aB'
    'gDIAEoCVIEcGF0aBIYCgdvcGFjaXR5GAQgASgCUgdvcGFjaXR5');

@$core.Deprecated('Use shapeDescriptor instead')
const Shape$json = {
  '1': 'Shape',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'rect', '3': 2, '4': 3, '5': 2, '10': 'rect'},
    {'1': 'color', '3': 3, '4': 3, '5': 2, '10': 'color'},
  ],
};

/// Descriptor for `Shape`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shapeDescriptor = $convert.base64Decode(
    'CgVTaGFwZRISCgRuYW1lGAEgASgJUgRuYW1lEhIKBHJlY3QYAiADKAJSBHJlY3QSFAoFY29sb3'
    'IYAyADKAJSBWNvbG9y');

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
      '6': '.mypresenter.Align',
      '10': 'align'
    },
    {
      '1': 'valign',
      '3': 11,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.VAlign',
      '10': 'valign'
    },
    {
      '1': 'scale',
      '3': 12,
      '4': 1,
      '5': 14,
      '6': '.mypresenter.TextScale',
      '10': 'scale'
    },
    {
      '1': 'stroke',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.Stroke',
      '9': 0,
      '10': 'stroke',
      '17': true
    },
    {
      '1': 'shadow',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.Shadow',
      '9': 1,
      '10': 'shadow',
      '17': true
    },
  ],
  '8': [
    {'1': '_stroke'},
    {'1': '_shadow'},
  ],
};

/// Descriptor for `TextBox`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List textBoxDescriptor = $convert.base64Decode(
    'CgdUZXh0Qm94EhIKBG5hbWUYASABKAlSBG5hbWUSEgoEcmVjdBgCIAMoAlIEcmVjdBISCgR0ZX'
    'h0GAMgASgJUgR0ZXh0EhIKBGZvbnQYBCABKAlSBGZvbnQSEgoEc2l6ZRgFIAEoAlIEc2l6ZRIS'
    'CgRib2xkGAYgASgIUgRib2xkEhYKBml0YWxpYxgHIAEoCFIGaXRhbGljEhQKBWNvbG9yGAggAy'
    'gCUgVjb2xvchIZCghhbGxfY2FwcxgJIAEoCFIHYWxsQ2FwcxIoCgVhbGlnbhgKIAEoDjISLm15'
    'cHJlc2VudGVyLkFsaWduUgVhbGlnbhIrCgZ2YWxpZ24YCyABKA4yEy5teXByZXNlbnRlci5WQW'
    'xpZ25SBnZhbGlnbhIsCgVzY2FsZRgMIAEoDjIWLm15cHJlc2VudGVyLlRleHRTY2FsZVIFc2Nh'
    'bGUSMAoGc3Ryb2tlGA0gASgLMhMubXlwcmVzZW50ZXIuU3Ryb2tlSABSBnN0cm9rZYgBARIwCg'
    'ZzaGFkb3cYDiABKAsyEy5teXByZXNlbnRlci5TaGFkb3dIAVIGc2hhZG93iAEBQgkKB19zdHJv'
    'a2VCCQoHX3NoYWRvdw==');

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
      '6': '.mypresenter.MediaAction',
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
      '6': '.mypresenter.StageLayoutAction',
      '9': 0,
      '10': 'stageLayout'
    },
    {'1': 'timer', '3': 4, '4': 1, '5': 9, '9': 0, '10': 'timer'},
    {'1': 'clear', '3': 5, '4': 1, '5': 9, '9': 0, '10': 'clear'},
    {'1': 'prop', '3': 6, '4': 1, '5': 9, '9': 0, '10': 'prop'},
    {'1': 'message', '3': 7, '4': 1, '5': 9, '9': 0, '10': 'message'},
    {'1': 'other', '3': 8, '4': 1, '5': 9, '9': 0, '10': 'other'},
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Action`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List actionDescriptor = $convert.base64Decode(
    'CgZBY3Rpb24SMAoFbWVkaWEYASABKAsyGC5teXByZXNlbnRlci5NZWRpYUFjdGlvbkgAUgVtZW'
    'RpYRIlCg1hdWRpZW5jZV9sb29rGAIgASgJSABSDGF1ZGllbmNlTG9vaxJDCgxzdGFnZV9sYXlv'
    'dXQYAyABKAsyHi5teXByZXNlbnRlci5TdGFnZUxheW91dEFjdGlvbkgAUgtzdGFnZUxheW91dB'
    'IWCgV0aW1lchgEIAEoCUgAUgV0aW1lchIWCgVjbGVhchgFIAEoCUgAUgVjbGVhchIUCgRwcm9w'
    'GAYgASgJSABSBHByb3ASGgoHbWVzc2FnZRgHIAEoCUgAUgdtZXNzYWdlEhYKBW90aGVyGAggAS'
    'gJSABSBW90aGVyQgYKBGtpbmQ=');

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
  ],
};

/// Descriptor for `Transition`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List transitionDescriptor = $convert.base64Decode(
    'CgpUcmFuc2l0aW9uEhIKBG5hbWUYASABKAlSBG5hbWUSGgoIZHVyYXRpb24YAiABKAJSCGR1cm'
    'F0aW9u');

@$core.Deprecated('Use slideChangedDescriptor instead')
const SlideChanged$json = {
  '1': 'SlideChanged',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'index', '3': 2, '4': 1, '5': 13, '10': 'index'},
    {'1': 'slide_id', '3': 3, '4': 1, '5': 9, '10': 'slideId'},
    {'1': 'at', '3': 4, '4': 1, '5': 1, '10': 'at'},
    {'1': 'transition', '3': 5, '4': 1, '5': 9, '10': 'transition'},
    {'1': 'duration', '3': 6, '4': 1, '5': 2, '10': 'duration'},
  ],
};

/// Descriptor for `SlideChanged`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slideChangedDescriptor = $convert.base64Decode(
    'CgxTbGlkZUNoYW5nZWQSJwoPcHJlc2VudGF0aW9uX2lkGAEgASgJUg5wcmVzZW50YXRpb25JZB'
    'IUCgVpbmRleBgCIAEoDVIFaW5kZXgSGQoIc2xpZGVfaWQYAyABKAlSB3NsaWRlSWQSDgoCYXQY'
    'BCABKAFSAmF0Eh4KCnRyYW5zaXRpb24YBSABKAlSCnRyYW5zaXRpb24SGgoIZHVyYXRpb24YBi'
    'ABKAJSCGR1cmF0aW9u');

@$core.Deprecated('Use timerStateDescriptor instead')
const TimerState$json = {
  '1': 'TimerState',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'remaining', '3': 2, '4': 1, '5': 1, '10': 'remaining'},
    {'1': 'running', '3': 3, '4': 1, '5': 8, '10': 'running'},
  ],
};

/// Descriptor for `TimerState`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List timerStateDescriptor = $convert.base64Decode(
    'CgpUaW1lclN0YXRlEg4KAmlkGAEgASgJUgJpZBIcCglyZW1haW5pbmcYAiABKAFSCXJlbWFpbm'
    'luZxIYCgdydW5uaW5nGAMgASgIUgdydW5uaW5n');

@$core.Deprecated('Use timerTickDescriptor instead')
const TimerTick$json = {
  '1': 'TimerTick',
  '2': [
    {
      '1': 'timers',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.mypresenter.TimerState',
      '10': 'timers'
    },
  ],
};

/// Descriptor for `TimerTick`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List timerTickDescriptor = $convert.base64Decode(
    'CglUaW1lclRpY2sSLwoGdGltZXJzGAEgAygLMhcubXlwcmVzZW50ZXIuVGltZXJTdGF0ZVIGdG'
    'ltZXJz');

@$core.Deprecated('Use eventDescriptor instead')
const Event$json = {
  '1': 'Event',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
    {
      '1': 'slide_changed',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.SlideChanged',
      '9': 0,
      '10': 'slideChanged'
    },
    {
      '1': 'timer_tick',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.TimerTick',
      '9': 0,
      '10': 'timerTick'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `Event`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List eventDescriptor = $convert.base64Decode(
    'CgVFdmVudBIQCgNzZXEYASABKARSA3NlcRJACg1zbGlkZV9jaGFuZ2VkGAIgASgLMhkubXlwcm'
    'VzZW50ZXIuU2xpZGVDaGFuZ2VkSABSDHNsaWRlQ2hhbmdlZBI3Cgp0aW1lcl90aWNrGAMgASgL'
    'MhYubXlwcmVzZW50ZXIuVGltZXJUaWNrSABSCXRpbWVyVGlja0IGCgRraW5k');

@$core.Deprecated('Use goToSlideDescriptor instead')
const GoToSlide$json = {
  '1': 'GoToSlide',
  '2': [
    {'1': 'presentation_id', '3': 1, '4': 1, '5': 9, '10': 'presentationId'},
    {'1': 'index', '3': 2, '4': 1, '5': 13, '10': 'index'},
  ],
};

/// Descriptor for `GoToSlide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List goToSlideDescriptor = $convert.base64Decode(
    'CglHb1RvU2xpZGUSJwoPcHJlc2VudGF0aW9uX2lkGAEgASgJUg5wcmVzZW50YXRpb25JZBIUCg'
    'VpbmRleBgCIAEoDVIFaW5kZXg=');

@$core.Deprecated('Use commandDescriptor instead')
const Command$json = {
  '1': 'Command',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 4, '10': 'id'},
    {
      '1': 'go',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.mypresenter.GoToSlide',
      '10': 'go'
    },
  ],
};

/// Descriptor for `Command`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List commandDescriptor = $convert.base64Decode(
    'CgdDb21tYW5kEg4KAmlkGAEgASgEUgJpZBImCgJnbxgCIAEoCzIWLm15cHJlc2VudGVyLkdvVG'
    '9TbGlkZVICZ28=');

@$core.Deprecated('Use ackDescriptor instead')
const Ack$json = {
  '1': 'Ack',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 4, '10': 'id'},
    {'1': 'seq', '3': 2, '4': 1, '5': 4, '10': 'seq'},
  ],
};

/// Descriptor for `Ack`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List ackDescriptor = $convert
    .base64Decode('CgNBY2sSDgoCaWQYASABKARSAmlkEhAKA3NlcRgCIAEoBFIDc2Vx');

@$core.Deprecated('Use subscribeDescriptor instead')
const Subscribe$json = {
  '1': 'Subscribe',
  '2': [
    {'1': 'rate', '3': 1, '4': 1, '5': 13, '10': 'rate'},
    {'1': 'seconds', '3': 2, '4': 1, '5': 13, '10': 'seconds'},
  ],
};

/// Descriptor for `Subscribe`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List subscribeDescriptor = $convert.base64Decode(
    'CglTdWJzY3JpYmUSEgoEcmF0ZRgBIAEoDVIEcmF0ZRIYCgdzZWNvbmRzGAIgASgNUgdzZWNvbm'
    'Rz');
