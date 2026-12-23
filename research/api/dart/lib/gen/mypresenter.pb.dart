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

import 'package:fixnum/fixnum.dart' as $fixnum;
import 'package:protobuf/protobuf.dart' as $pb;

import 'mypresenter.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'mypresenter.pbenum.dart';

class Presentations extends $pb.GeneratedMessage {
  factory Presentations({
    $core.Iterable<Presentation>? items,
  }) {
    final result = Presentations._();
    if (items != null) result.items.addAll(items);
    return result;
  }

  Presentations._();

  factory Presentations.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Presentations()..mergeFromBuffer(data, registry);
  factory Presentations.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Presentations()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Presentations',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Presentations.$_createMessage)
    ..pPM<Presentation>(1, _omitFieldNames ? '' : 'items',
        subBuilder: Presentation.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Presentations clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Presentations copyWith(void Function(Presentations) updates) =>
      super.copyWith((message) => updates(message as Presentations))
          as Presentations;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Presentations() / Presentations.new instead')
  static Presentations create() => Presentations._();
  static $pb.GeneratedMessage $_createMessage() => Presentations._();
  @$core.override
  Presentations createEmptyInstance() => Presentations._();
  @$core.pragma('dart2js:noInline')
  static Presentations getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Presentations>(
          Presentations.$_createMessage);
  static Presentations? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<Presentation> get items => $_getList(0);
}

class Presentation extends $pb.GeneratedMessage {
  factory Presentation({
    $core.String? id,
    $core.String? name,
    $core.String? library,
    $core.Iterable<Group>? groups,
    $core.Iterable<Arrangement>? arrangements,
    $core.String? selectedArrangement,
    $core.int? ccliSongNumber,
    $core.String? bibleReference,
    Transition? transition,
  }) {
    final result = Presentation._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (library != null) result.library = library;
    if (groups != null) result.groups.addAll(groups);
    if (arrangements != null) result.arrangements.addAll(arrangements);
    if (selectedArrangement != null)
      result.selectedArrangement = selectedArrangement;
    if (ccliSongNumber != null) result.ccliSongNumber = ccliSongNumber;
    if (bibleReference != null) result.bibleReference = bibleReference;
    if (transition != null) result.transition = transition;
    return result;
  }

  Presentation._();

  factory Presentation.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Presentation()..mergeFromBuffer(data, registry);
  factory Presentation.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Presentation()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Presentation',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Presentation.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aOS(3, _omitFieldNames ? '' : 'library')
    ..pPM<Group>(4, _omitFieldNames ? '' : 'groups',
        subBuilder: Group.$_createMessage)
    ..pPM<Arrangement>(5, _omitFieldNames ? '' : 'arrangements',
        subBuilder: Arrangement.$_createMessage)
    ..aOS(6, _omitFieldNames ? '' : 'selectedArrangement')
    ..aI(7, _omitFieldNames ? '' : 'ccliSongNumber',
        fieldType: $pb.PbFieldType.OU3)
    ..aOS(8, _omitFieldNames ? '' : 'bibleReference')
    ..aOM<Transition>(9, _omitFieldNames ? '' : 'transition',
        subBuilder: Transition.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Presentation clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Presentation copyWith(void Function(Presentation) updates) =>
      super.copyWith((message) => updates(message as Presentation))
          as Presentation;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Presentation() / Presentation.new instead')
  static Presentation create() => Presentation._();
  static $pb.GeneratedMessage $_createMessage() => Presentation._();
  @$core.override
  Presentation createEmptyInstance() => Presentation._();
  @$core.pragma('dart2js:noInline')
  static Presentation getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Presentation>(
          Presentation.$_createMessage);
  static Presentation? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get library => $_getSZ(2);
  @$pb.TagNumber(3)
  set library($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLibrary() => $_has(2);
  @$pb.TagNumber(3)
  void clearLibrary() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<Group> get groups => $_getList(3);

  @$pb.TagNumber(5)
  $pb.PbList<Arrangement> get arrangements => $_getList(4);

  @$pb.TagNumber(6)
  $core.String get selectedArrangement => $_getSZ(5);
  @$pb.TagNumber(6)
  set selectedArrangement($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasSelectedArrangement() => $_has(5);
  @$pb.TagNumber(6)
  void clearSelectedArrangement() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.int get ccliSongNumber => $_getIZ(6);
  @$pb.TagNumber(7)
  set ccliSongNumber($core.int value) => $_setUnsignedInt32(6, value);
  @$pb.TagNumber(7)
  $core.bool hasCcliSongNumber() => $_has(6);
  @$pb.TagNumber(7)
  void clearCcliSongNumber() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get bibleReference => $_getSZ(7);
  @$pb.TagNumber(8)
  set bibleReference($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasBibleReference() => $_has(7);
  @$pb.TagNumber(8)
  void clearBibleReference() => $_clearField(8);

  @$pb.TagNumber(9)
  Transition get transition => $_getN(8);
  @$pb.TagNumber(9)
  set transition(Transition value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasTransition() => $_has(8);
  @$pb.TagNumber(9)
  void clearTransition() => $_clearField(9);
  @$pb.TagNumber(9)
  Transition ensureTransition() => $_ensure(8);
}

class Group extends $pb.GeneratedMessage {
  factory Group({
    $core.String? id,
    $core.String? name,
    $core.Iterable<$core.double>? color,
    $core.Iterable<Slide>? slides,
  }) {
    final result = Group._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (color != null) result.color.addAll(color);
    if (slides != null) result.slides.addAll(slides);
    return result;
  }

  Group._();

  factory Group.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Group()..mergeFromBuffer(data, registry);
  factory Group.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Group()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Group',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Group.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..p<$core.double>(3, _omitFieldNames ? '' : 'color', $pb.PbFieldType.KF)
    ..pPM<Slide>(4, _omitFieldNames ? '' : 'slides',
        subBuilder: Slide.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Group clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Group copyWith(void Function(Group) updates) =>
      super.copyWith((message) => updates(message as Group)) as Group;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Group() / Group.new instead')
  static Group create() => Group._();
  static $pb.GeneratedMessage $_createMessage() => Group._();
  @$core.override
  Group createEmptyInstance() => Group._();
  @$core.pragma('dart2js:noInline')
  static Group getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Group>(Group.$_createMessage);
  static Group? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.double> get color => $_getList(2);

  @$pb.TagNumber(4)
  $pb.PbList<Slide> get slides => $_getList(3);
}

class Arrangement extends $pb.GeneratedMessage {
  factory Arrangement({
    $core.String? id,
    $core.String? name,
    $core.Iterable<$core.String>? groups,
  }) {
    final result = Arrangement._();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (groups != null) result.groups.addAll(groups);
    return result;
  }

  Arrangement._();

  factory Arrangement.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Arrangement()..mergeFromBuffer(data, registry);
  factory Arrangement.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Arrangement()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Arrangement',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Arrangement.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..pPS(3, _omitFieldNames ? '' : 'groups')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Arrangement clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Arrangement copyWith(void Function(Arrangement) updates) =>
      super.copyWith((message) => updates(message as Arrangement))
          as Arrangement;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Arrangement() / Arrangement.new instead')
  static Arrangement create() => Arrangement._();
  static $pb.GeneratedMessage $_createMessage() => Arrangement._();
  @$core.override
  Arrangement createEmptyInstance() => Arrangement._();
  @$core.pragma('dart2js:noInline')
  static Arrangement getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Arrangement>(
          Arrangement.$_createMessage);
  static Arrangement? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get groups => $_getList(2);
}

class Slide extends $pb.GeneratedMessage {
  factory Slide({
    $core.String? id,
    $core.String? label,
    $core.bool? enabled,
    $core.Iterable<$core.double>? size,
    $core.Iterable<$core.double>? background,
    $core.Iterable<Element>? elements,
    $core.Iterable<Action>? actions,
    $core.String? notes,
    Transition? transition,
  }) {
    final result = Slide._();
    if (id != null) result.id = id;
    if (label != null) result.label = label;
    if (enabled != null) result.enabled = enabled;
    if (size != null) result.size.addAll(size);
    if (background != null) result.background.addAll(background);
    if (elements != null) result.elements.addAll(elements);
    if (actions != null) result.actions.addAll(actions);
    if (notes != null) result.notes = notes;
    if (transition != null) result.transition = transition;
    return result;
  }

  Slide._();

  factory Slide.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Slide()..mergeFromBuffer(data, registry);
  factory Slide.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Slide()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Slide',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Slide.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'label')
    ..aOB(3, _omitFieldNames ? '' : 'enabled')
    ..p<$core.double>(4, _omitFieldNames ? '' : 'size', $pb.PbFieldType.KF)
    ..p<$core.double>(
        5, _omitFieldNames ? '' : 'background', $pb.PbFieldType.KF)
    ..pPM<Element>(6, _omitFieldNames ? '' : 'elements',
        subBuilder: Element.$_createMessage)
    ..pPM<Action>(7, _omitFieldNames ? '' : 'actions',
        subBuilder: Action.$_createMessage)
    ..aOS(8, _omitFieldNames ? '' : 'notes')
    ..aOM<Transition>(9, _omitFieldNames ? '' : 'transition',
        subBuilder: Transition.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Slide clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Slide copyWith(void Function(Slide) updates) =>
      super.copyWith((message) => updates(message as Slide)) as Slide;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Slide() / Slide.new instead')
  static Slide create() => Slide._();
  static $pb.GeneratedMessage $_createMessage() => Slide._();
  @$core.override
  Slide createEmptyInstance() => Slide._();
  @$core.pragma('dart2js:noInline')
  static Slide getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Slide>(Slide.$_createMessage);
  static Slide? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get label => $_getSZ(1);
  @$pb.TagNumber(2)
  set label($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLabel() => $_has(1);
  @$pb.TagNumber(2)
  void clearLabel() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get enabled => $_getBF(2);
  @$pb.TagNumber(3)
  set enabled($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEnabled() => $_has(2);
  @$pb.TagNumber(3)
  void clearEnabled() => $_clearField(3);

  @$pb.TagNumber(4)
  $pb.PbList<$core.double> get size => $_getList(3);

  @$pb.TagNumber(5)
  $pb.PbList<$core.double> get background => $_getList(4);

  @$pb.TagNumber(6)
  $pb.PbList<Element> get elements => $_getList(5);

  @$pb.TagNumber(7)
  $pb.PbList<Action> get actions => $_getList(6);

  @$pb.TagNumber(8)
  $core.String get notes => $_getSZ(7);
  @$pb.TagNumber(8)
  set notes($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasNotes() => $_has(7);
  @$pb.TagNumber(8)
  void clearNotes() => $_clearField(8);

  @$pb.TagNumber(9)
  Transition get transition => $_getN(8);
  @$pb.TagNumber(9)
  set transition(Transition value) => $_setField(9, value);
  @$pb.TagNumber(9)
  $core.bool hasTransition() => $_has(8);
  @$pb.TagNumber(9)
  void clearTransition() => $_clearField(9);
  @$pb.TagNumber(9)
  Transition ensureTransition() => $_ensure(8);
}

enum Element_Kind { text, image, shape, notSet }

class Element extends $pb.GeneratedMessage {
  factory Element({
    TextBox? text,
    Image? image,
    Shape? shape,
  }) {
    final result = Element._();
    if (text != null) result.text = text;
    if (image != null) result.image = image;
    if (shape != null) result.shape = shape;
    return result;
  }

  Element._();

  factory Element.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Element()..mergeFromBuffer(data, registry);
  factory Element.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Element()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Element_Kind> _Element_KindByTag = {
    1: Element_Kind.text,
    2: Element_Kind.image,
    3: Element_Kind.shape,
    0: Element_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Element',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Element.$_createMessage)
    ..oo(0, [1, 2, 3])
    ..aOM<TextBox>(1, _omitFieldNames ? '' : 'text',
        subBuilder: TextBox.$_createMessage)
    ..aOM<Image>(2, _omitFieldNames ? '' : 'image',
        subBuilder: Image.$_createMessage)
    ..aOM<Shape>(3, _omitFieldNames ? '' : 'shape',
        subBuilder: Shape.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Element clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Element copyWith(void Function(Element) updates) =>
      super.copyWith((message) => updates(message as Element)) as Element;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Element() / Element.new instead')
  static Element create() => Element._();
  static $pb.GeneratedMessage $_createMessage() => Element._();
  @$core.override
  Element createEmptyInstance() => Element._();
  @$core.pragma('dart2js:noInline')
  static Element getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Element>(Element.$_createMessage);
  static Element? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  Element_Kind whichKind() => _Element_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  TextBox get text => $_getN(0);
  @$pb.TagNumber(1)
  set text(TextBox value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasText() => $_has(0);
  @$pb.TagNumber(1)
  void clearText() => $_clearField(1);
  @$pb.TagNumber(1)
  TextBox ensureText() => $_ensure(0);

  @$pb.TagNumber(2)
  Image get image => $_getN(1);
  @$pb.TagNumber(2)
  set image(Image value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasImage() => $_has(1);
  @$pb.TagNumber(2)
  void clearImage() => $_clearField(2);
  @$pb.TagNumber(2)
  Image ensureImage() => $_ensure(1);

  @$pb.TagNumber(3)
  Shape get shape => $_getN(2);
  @$pb.TagNumber(3)
  set shape(Shape value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasShape() => $_has(2);
  @$pb.TagNumber(3)
  void clearShape() => $_clearField(3);
  @$pb.TagNumber(3)
  Shape ensureShape() => $_ensure(2);
}

class Image extends $pb.GeneratedMessage {
  factory Image({
    $core.String? name,
    $core.Iterable<$core.double>? rect,
    $core.String? path,
    $core.double? opacity,
  }) {
    final result = Image._();
    if (name != null) result.name = name;
    if (rect != null) result.rect.addAll(rect);
    if (path != null) result.path = path;
    if (opacity != null) result.opacity = opacity;
    return result;
  }

  Image._();

  factory Image.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Image()..mergeFromBuffer(data, registry);
  factory Image.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Image()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Image',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Image.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..p<$core.double>(2, _omitFieldNames ? '' : 'rect', $pb.PbFieldType.KF)
    ..aOS(3, _omitFieldNames ? '' : 'path')
    ..aD(4, _omitFieldNames ? '' : 'opacity', fieldType: $pb.PbFieldType.OF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Image clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Image copyWith(void Function(Image) updates) =>
      super.copyWith((message) => updates(message as Image)) as Image;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Image() / Image.new instead')
  static Image create() => Image._();
  static $pb.GeneratedMessage $_createMessage() => Image._();
  @$core.override
  Image createEmptyInstance() => Image._();
  @$core.pragma('dart2js:noInline')
  static Image getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Image>(Image.$_createMessage);
  static Image? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.double> get rect => $_getList(1);

  @$pb.TagNumber(3)
  $core.String get path => $_getSZ(2);
  @$pb.TagNumber(3)
  set path($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPath() => $_has(2);
  @$pb.TagNumber(3)
  void clearPath() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.double get opacity => $_getN(3);
  @$pb.TagNumber(4)
  set opacity($core.double value) => $_setFloat(3, value);
  @$pb.TagNumber(4)
  $core.bool hasOpacity() => $_has(3);
  @$pb.TagNumber(4)
  void clearOpacity() => $_clearField(4);
}

class Shape extends $pb.GeneratedMessage {
  factory Shape({
    $core.String? name,
    $core.Iterable<$core.double>? rect,
    $core.Iterable<$core.double>? color,
  }) {
    final result = Shape._();
    if (name != null) result.name = name;
    if (rect != null) result.rect.addAll(rect);
    if (color != null) result.color.addAll(color);
    return result;
  }

  Shape._();

  factory Shape.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Shape()..mergeFromBuffer(data, registry);
  factory Shape.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Shape()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Shape',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Shape.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..p<$core.double>(2, _omitFieldNames ? '' : 'rect', $pb.PbFieldType.KF)
    ..p<$core.double>(3, _omitFieldNames ? '' : 'color', $pb.PbFieldType.KF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Shape clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Shape copyWith(void Function(Shape) updates) =>
      super.copyWith((message) => updates(message as Shape)) as Shape;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Shape() / Shape.new instead')
  static Shape create() => Shape._();
  static $pb.GeneratedMessage $_createMessage() => Shape._();
  @$core.override
  Shape createEmptyInstance() => Shape._();
  @$core.pragma('dart2js:noInline')
  static Shape getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Shape>(Shape.$_createMessage);
  static Shape? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.double> get rect => $_getList(1);

  @$pb.TagNumber(3)
  $pb.PbList<$core.double> get color => $_getList(2);
}

class TextBox extends $pb.GeneratedMessage {
  factory TextBox({
    $core.String? name,
    $core.Iterable<$core.double>? rect,
    $core.String? text,
    $core.String? font,
    $core.double? size,
    $core.bool? bold,
    $core.bool? italic,
    $core.Iterable<$core.double>? color,
    $core.bool? allCaps,
    Align? align,
    VAlign? valign,
    TextScale? scale,
    Stroke? stroke,
    Shadow? shadow,
  }) {
    final result = TextBox._();
    if (name != null) result.name = name;
    if (rect != null) result.rect.addAll(rect);
    if (text != null) result.text = text;
    if (font != null) result.font = font;
    if (size != null) result.size = size;
    if (bold != null) result.bold = bold;
    if (italic != null) result.italic = italic;
    if (color != null) result.color.addAll(color);
    if (allCaps != null) result.allCaps = allCaps;
    if (align != null) result.align = align;
    if (valign != null) result.valign = valign;
    if (scale != null) result.scale = scale;
    if (stroke != null) result.stroke = stroke;
    if (shadow != null) result.shadow = shadow;
    return result;
  }

  TextBox._();

  factory TextBox.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TextBox()..mergeFromBuffer(data, registry);
  factory TextBox.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TextBox()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TextBox',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: TextBox.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..p<$core.double>(2, _omitFieldNames ? '' : 'rect', $pb.PbFieldType.KF)
    ..aOS(3, _omitFieldNames ? '' : 'text')
    ..aOS(4, _omitFieldNames ? '' : 'font')
    ..aD(5, _omitFieldNames ? '' : 'size', fieldType: $pb.PbFieldType.OF)
    ..aOB(6, _omitFieldNames ? '' : 'bold')
    ..aOB(7, _omitFieldNames ? '' : 'italic')
    ..p<$core.double>(8, _omitFieldNames ? '' : 'color', $pb.PbFieldType.KF)
    ..aOB(9, _omitFieldNames ? '' : 'allCaps')
    ..aE<Align>(10, _omitFieldNames ? '' : 'align', enumValues: Align.values)
    ..aE<VAlign>(11, _omitFieldNames ? '' : 'valign', enumValues: VAlign.values)
    ..aE<TextScale>(12, _omitFieldNames ? '' : 'scale',
        enumValues: TextScale.values)
    ..aOM<Stroke>(13, _omitFieldNames ? '' : 'stroke',
        subBuilder: Stroke.$_createMessage)
    ..aOM<Shadow>(14, _omitFieldNames ? '' : 'shadow',
        subBuilder: Shadow.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TextBox clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TextBox copyWith(void Function(TextBox) updates) =>
      super.copyWith((message) => updates(message as TextBox)) as TextBox;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TextBox() / TextBox.new instead')
  static TextBox create() => TextBox._();
  static $pb.GeneratedMessage $_createMessage() => TextBox._();
  @$core.override
  TextBox createEmptyInstance() => TextBox._();
  @$core.pragma('dart2js:noInline')
  static TextBox getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TextBox>(TextBox.$_createMessage);
  static TextBox? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.double> get rect => $_getList(1);

  @$pb.TagNumber(3)
  $core.String get text => $_getSZ(2);
  @$pb.TagNumber(3)
  set text($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasText() => $_has(2);
  @$pb.TagNumber(3)
  void clearText() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.String get font => $_getSZ(3);
  @$pb.TagNumber(4)
  set font($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFont() => $_has(3);
  @$pb.TagNumber(4)
  void clearFont() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.double get size => $_getN(4);
  @$pb.TagNumber(5)
  set size($core.double value) => $_setFloat(4, value);
  @$pb.TagNumber(5)
  $core.bool hasSize() => $_has(4);
  @$pb.TagNumber(5)
  void clearSize() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.bool get bold => $_getBF(5);
  @$pb.TagNumber(6)
  set bold($core.bool value) => $_setBool(5, value);
  @$pb.TagNumber(6)
  $core.bool hasBold() => $_has(5);
  @$pb.TagNumber(6)
  void clearBold() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.bool get italic => $_getBF(6);
  @$pb.TagNumber(7)
  set italic($core.bool value) => $_setBool(6, value);
  @$pb.TagNumber(7)
  $core.bool hasItalic() => $_has(6);
  @$pb.TagNumber(7)
  void clearItalic() => $_clearField(7);

  @$pb.TagNumber(8)
  $pb.PbList<$core.double> get color => $_getList(7);

  @$pb.TagNumber(9)
  $core.bool get allCaps => $_getBF(8);
  @$pb.TagNumber(9)
  set allCaps($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasAllCaps() => $_has(8);
  @$pb.TagNumber(9)
  void clearAllCaps() => $_clearField(9);

  @$pb.TagNumber(10)
  Align get align => $_getN(9);
  @$pb.TagNumber(10)
  set align(Align value) => $_setField(10, value);
  @$pb.TagNumber(10)
  $core.bool hasAlign() => $_has(9);
  @$pb.TagNumber(10)
  void clearAlign() => $_clearField(10);

  @$pb.TagNumber(11)
  VAlign get valign => $_getN(10);
  @$pb.TagNumber(11)
  set valign(VAlign value) => $_setField(11, value);
  @$pb.TagNumber(11)
  $core.bool hasValign() => $_has(10);
  @$pb.TagNumber(11)
  void clearValign() => $_clearField(11);

  @$pb.TagNumber(12)
  TextScale get scale => $_getN(11);
  @$pb.TagNumber(12)
  set scale(TextScale value) => $_setField(12, value);
  @$pb.TagNumber(12)
  $core.bool hasScale() => $_has(11);
  @$pb.TagNumber(12)
  void clearScale() => $_clearField(12);

  @$pb.TagNumber(13)
  Stroke get stroke => $_getN(12);
  @$pb.TagNumber(13)
  set stroke(Stroke value) => $_setField(13, value);
  @$pb.TagNumber(13)
  $core.bool hasStroke() => $_has(12);
  @$pb.TagNumber(13)
  void clearStroke() => $_clearField(13);
  @$pb.TagNumber(13)
  Stroke ensureStroke() => $_ensure(12);

  @$pb.TagNumber(14)
  Shadow get shadow => $_getN(13);
  @$pb.TagNumber(14)
  set shadow(Shadow value) => $_setField(14, value);
  @$pb.TagNumber(14)
  $core.bool hasShadow() => $_has(13);
  @$pb.TagNumber(14)
  void clearShadow() => $_clearField(14);
  @$pb.TagNumber(14)
  Shadow ensureShadow() => $_ensure(13);
}

class Stroke extends $pb.GeneratedMessage {
  factory Stroke({
    $core.double? width,
    $core.Iterable<$core.double>? color,
  }) {
    final result = Stroke._();
    if (width != null) result.width = width;
    if (color != null) result.color.addAll(color);
    return result;
  }

  Stroke._();

  factory Stroke.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Stroke()..mergeFromBuffer(data, registry);
  factory Stroke.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Stroke()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Stroke',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Stroke.$_createMessage)
    ..aD(1, _omitFieldNames ? '' : 'width', fieldType: $pb.PbFieldType.OF)
    ..p<$core.double>(2, _omitFieldNames ? '' : 'color', $pb.PbFieldType.KF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Stroke clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Stroke copyWith(void Function(Stroke) updates) =>
      super.copyWith((message) => updates(message as Stroke)) as Stroke;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Stroke() / Stroke.new instead')
  static Stroke create() => Stroke._();
  static $pb.GeneratedMessage $_createMessage() => Stroke._();
  @$core.override
  Stroke createEmptyInstance() => Stroke._();
  @$core.pragma('dart2js:noInline')
  static Stroke getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Stroke>(Stroke.$_createMessage);
  static Stroke? _defaultInstance;

  @$pb.TagNumber(1)
  $core.double get width => $_getN(0);
  @$pb.TagNumber(1)
  set width($core.double value) => $_setFloat(0, value);
  @$pb.TagNumber(1)
  $core.bool hasWidth() => $_has(0);
  @$pb.TagNumber(1)
  void clearWidth() => $_clearField(1);

  @$pb.TagNumber(2)
  $pb.PbList<$core.double> get color => $_getList(1);
}

class Shadow extends $pb.GeneratedMessage {
  factory Shadow({
    $core.Iterable<$core.double>? color,
    $core.Iterable<$core.double>? offset,
    $core.double? blur,
  }) {
    final result = Shadow._();
    if (color != null) result.color.addAll(color);
    if (offset != null) result.offset.addAll(offset);
    if (blur != null) result.blur = blur;
    return result;
  }

  Shadow._();

  factory Shadow.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Shadow()..mergeFromBuffer(data, registry);
  factory Shadow.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Shadow()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Shadow',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Shadow.$_createMessage)
    ..p<$core.double>(1, _omitFieldNames ? '' : 'color', $pb.PbFieldType.KF)
    ..p<$core.double>(2, _omitFieldNames ? '' : 'offset', $pb.PbFieldType.KF)
    ..aD(3, _omitFieldNames ? '' : 'blur', fieldType: $pb.PbFieldType.OF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Shadow clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Shadow copyWith(void Function(Shadow) updates) =>
      super.copyWith((message) => updates(message as Shadow)) as Shadow;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Shadow() / Shadow.new instead')
  static Shadow create() => Shadow._();
  static $pb.GeneratedMessage $_createMessage() => Shadow._();
  @$core.override
  Shadow createEmptyInstance() => Shadow._();
  @$core.pragma('dart2js:noInline')
  static Shadow getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Shadow>(Shadow.$_createMessage);
  static Shadow? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<$core.double> get color => $_getList(0);

  @$pb.TagNumber(2)
  $pb.PbList<$core.double> get offset => $_getList(1);

  @$pb.TagNumber(3)
  $core.double get blur => $_getN(2);
  @$pb.TagNumber(3)
  set blur($core.double value) => $_setFloat(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBlur() => $_has(2);
  @$pb.TagNumber(3)
  void clearBlur() => $_clearField(3);
}

enum Action_Kind {
  media,
  audienceLook,
  stageLayout,
  timer,
  clear_5,
  prop,
  message,
  other,
  notSet
}

class Action extends $pb.GeneratedMessage {
  factory Action({
    MediaAction? media,
    $core.String? audienceLook,
    StageLayoutAction? stageLayout,
    $core.String? timer,
    $core.String? clear_5,
    $core.String? prop,
    $core.String? message,
    $core.String? other,
  }) {
    final result = Action._();
    if (media != null) result.media = media;
    if (audienceLook != null) result.audienceLook = audienceLook;
    if (stageLayout != null) result.stageLayout = stageLayout;
    if (timer != null) result.timer = timer;
    if (clear_5 != null) result.clear_5 = clear_5;
    if (prop != null) result.prop = prop;
    if (message != null) result.message = message;
    if (other != null) result.other = other;
    return result;
  }

  Action._();

  factory Action.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Action()..mergeFromBuffer(data, registry);
  factory Action.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Action()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Action_Kind> _Action_KindByTag = {
    1: Action_Kind.media,
    2: Action_Kind.audienceLook,
    3: Action_Kind.stageLayout,
    4: Action_Kind.timer,
    5: Action_Kind.clear_5,
    6: Action_Kind.prop,
    7: Action_Kind.message,
    8: Action_Kind.other,
    0: Action_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Action',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Action.$_createMessage)
    ..oo(0, [1, 2, 3, 4, 5, 6, 7, 8])
    ..aOM<MediaAction>(1, _omitFieldNames ? '' : 'media',
        subBuilder: MediaAction.$_createMessage)
    ..aOS(2, _omitFieldNames ? '' : 'audienceLook')
    ..aOM<StageLayoutAction>(3, _omitFieldNames ? '' : 'stageLayout',
        subBuilder: StageLayoutAction.$_createMessage)
    ..aOS(4, _omitFieldNames ? '' : 'timer')
    ..aOS(5, _omitFieldNames ? '' : 'clear')
    ..aOS(6, _omitFieldNames ? '' : 'prop')
    ..aOS(7, _omitFieldNames ? '' : 'message')
    ..aOS(8, _omitFieldNames ? '' : 'other')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Action clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Action copyWith(void Function(Action) updates) =>
      super.copyWith((message) => updates(message as Action)) as Action;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Action() / Action.new instead')
  static Action create() => Action._();
  static $pb.GeneratedMessage $_createMessage() => Action._();
  @$core.override
  Action createEmptyInstance() => Action._();
  @$core.pragma('dart2js:noInline')
  static Action getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Action>(Action.$_createMessage);
  static Action? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  Action_Kind whichKind() => _Action_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  @$pb.TagNumber(8)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  MediaAction get media => $_getN(0);
  @$pb.TagNumber(1)
  set media(MediaAction value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMedia() => $_has(0);
  @$pb.TagNumber(1)
  void clearMedia() => $_clearField(1);
  @$pb.TagNumber(1)
  MediaAction ensureMedia() => $_ensure(0);

  @$pb.TagNumber(2)
  $core.String get audienceLook => $_getSZ(1);
  @$pb.TagNumber(2)
  set audienceLook($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAudienceLook() => $_has(1);
  @$pb.TagNumber(2)
  void clearAudienceLook() => $_clearField(2);

  @$pb.TagNumber(3)
  StageLayoutAction get stageLayout => $_getN(2);
  @$pb.TagNumber(3)
  set stageLayout(StageLayoutAction value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasStageLayout() => $_has(2);
  @$pb.TagNumber(3)
  void clearStageLayout() => $_clearField(3);
  @$pb.TagNumber(3)
  StageLayoutAction ensureStageLayout() => $_ensure(2);

  @$pb.TagNumber(4)
  $core.String get timer => $_getSZ(3);
  @$pb.TagNumber(4)
  set timer($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasTimer() => $_has(3);
  @$pb.TagNumber(4)
  void clearTimer() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get clear_5 => $_getSZ(4);
  @$pb.TagNumber(5)
  set clear_5($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasClear_5() => $_has(4);
  @$pb.TagNumber(5)
  void clearClear_5() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.String get prop => $_getSZ(5);
  @$pb.TagNumber(6)
  set prop($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasProp() => $_has(5);
  @$pb.TagNumber(6)
  void clearProp() => $_clearField(6);

  @$pb.TagNumber(7)
  $core.String get message => $_getSZ(6);
  @$pb.TagNumber(7)
  set message($core.String value) => $_setString(6, value);
  @$pb.TagNumber(7)
  $core.bool hasMessage() => $_has(6);
  @$pb.TagNumber(7)
  void clearMessage() => $_clearField(7);

  @$pb.TagNumber(8)
  $core.String get other => $_getSZ(7);
  @$pb.TagNumber(8)
  set other($core.String value) => $_setString(7, value);
  @$pb.TagNumber(8)
  $core.bool hasOther() => $_has(7);
  @$pb.TagNumber(8)
  void clearOther() => $_clearField(8);
}

class MediaAction extends $pb.GeneratedMessage {
  factory MediaAction({
    $core.String? path,
    $core.bool? foreground,
    $core.bool? looping,
  }) {
    final result = MediaAction._();
    if (path != null) result.path = path;
    if (foreground != null) result.foreground = foreground;
    if (looping != null) result.looping = looping;
    return result;
  }

  MediaAction._();

  factory MediaAction.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaAction()..mergeFromBuffer(data, registry);
  factory MediaAction.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      MediaAction()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'MediaAction',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: MediaAction.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'path')
    ..aOB(2, _omitFieldNames ? '' : 'foreground')
    ..aOB(3, _omitFieldNames ? '' : 'looping')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaAction clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  MediaAction copyWith(void Function(MediaAction) updates) =>
      super.copyWith((message) => updates(message as MediaAction))
          as MediaAction;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use MediaAction() / MediaAction.new instead')
  static MediaAction create() => MediaAction._();
  static $pb.GeneratedMessage $_createMessage() => MediaAction._();
  @$core.override
  MediaAction createEmptyInstance() => MediaAction._();
  @$core.pragma('dart2js:noInline')
  static MediaAction getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<MediaAction>(
          MediaAction.$_createMessage);
  static MediaAction? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get path => $_getSZ(0);
  @$pb.TagNumber(1)
  set path($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPath() => $_has(0);
  @$pb.TagNumber(1)
  void clearPath() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.bool get foreground => $_getBF(1);
  @$pb.TagNumber(2)
  set foreground($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasForeground() => $_has(1);
  @$pb.TagNumber(2)
  void clearForeground() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get looping => $_getBF(2);
  @$pb.TagNumber(3)
  set looping($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasLooping() => $_has(2);
  @$pb.TagNumber(3)
  void clearLooping() => $_clearField(3);
}

class StageLayoutAction extends $pb.GeneratedMessage {
  factory StageLayoutAction({
    $core.String? screenId,
    $core.String? name,
  }) {
    final result = StageLayoutAction._();
    if (screenId != null) result.screenId = screenId;
    if (name != null) result.name = name;
    return result;
  }

  StageLayoutAction._();

  factory StageLayoutAction.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StageLayoutAction()..mergeFromBuffer(data, registry);
  factory StageLayoutAction.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      StageLayoutAction()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'StageLayoutAction',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: StageLayoutAction.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'screenId')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StageLayoutAction clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  StageLayoutAction copyWith(void Function(StageLayoutAction) updates) =>
      super.copyWith((message) => updates(message as StageLayoutAction))
          as StageLayoutAction;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use StageLayoutAction() / StageLayoutAction.new instead')
  static StageLayoutAction create() => StageLayoutAction._();
  static $pb.GeneratedMessage $_createMessage() => StageLayoutAction._();
  @$core.override
  StageLayoutAction createEmptyInstance() => StageLayoutAction._();
  @$core.pragma('dart2js:noInline')
  static StageLayoutAction getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<StageLayoutAction>(
          StageLayoutAction.$_createMessage);
  static StageLayoutAction? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get screenId => $_getSZ(0);
  @$pb.TagNumber(1)
  set screenId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasScreenId() => $_has(0);
  @$pb.TagNumber(1)
  void clearScreenId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);
}

class Transition extends $pb.GeneratedMessage {
  factory Transition({
    $core.String? name,
    $core.double? duration,
  }) {
    final result = Transition._();
    if (name != null) result.name = name;
    if (duration != null) result.duration = duration;
    return result;
  }

  Transition._();

  factory Transition.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Transition()..mergeFromBuffer(data, registry);
  factory Transition.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Transition()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Transition',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Transition.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aD(2, _omitFieldNames ? '' : 'duration', fieldType: $pb.PbFieldType.OF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Transition clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Transition copyWith(void Function(Transition) updates) =>
      super.copyWith((message) => updates(message as Transition)) as Transition;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Transition() / Transition.new instead')
  static Transition create() => Transition._();
  static $pb.GeneratedMessage $_createMessage() => Transition._();
  @$core.override
  Transition createEmptyInstance() => Transition._();
  @$core.pragma('dart2js:noInline')
  static Transition getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Transition>(Transition.$_createMessage);
  static Transition? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get duration => $_getN(1);
  @$pb.TagNumber(2)
  set duration($core.double value) => $_setFloat(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDuration() => $_has(1);
  @$pb.TagNumber(2)
  void clearDuration() => $_clearField(2);
}

/// Live show: events from the core, commands from clients.
class SlideChanged extends $pb.GeneratedMessage {
  factory SlideChanged({
    $core.String? presentationId,
    $core.int? index,
    $core.String? slideId,
    $core.double? at,
    $core.String? transition,
    $core.double? duration,
  }) {
    final result = SlideChanged._();
    if (presentationId != null) result.presentationId = presentationId;
    if (index != null) result.index = index;
    if (slideId != null) result.slideId = slideId;
    if (at != null) result.at = at;
    if (transition != null) result.transition = transition;
    if (duration != null) result.duration = duration;
    return result;
  }

  SlideChanged._();

  factory SlideChanged.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SlideChanged()..mergeFromBuffer(data, registry);
  factory SlideChanged.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      SlideChanged()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SlideChanged',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: SlideChanged.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'presentationId')
    ..aI(2, _omitFieldNames ? '' : 'index', fieldType: $pb.PbFieldType.OU3)
    ..aOS(3, _omitFieldNames ? '' : 'slideId')
    ..aD(4, _omitFieldNames ? '' : 'at')
    ..aOS(5, _omitFieldNames ? '' : 'transition')
    ..aD(6, _omitFieldNames ? '' : 'duration', fieldType: $pb.PbFieldType.OF)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlideChanged clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SlideChanged copyWith(void Function(SlideChanged) updates) =>
      super.copyWith((message) => updates(message as SlideChanged))
          as SlideChanged;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use SlideChanged() / SlideChanged.new instead')
  static SlideChanged create() => SlideChanged._();
  static $pb.GeneratedMessage $_createMessage() => SlideChanged._();
  @$core.override
  SlideChanged createEmptyInstance() => SlideChanged._();
  @$core.pragma('dart2js:noInline')
  static SlideChanged getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<SlideChanged>(
          SlideChanged.$_createMessage);
  static SlideChanged? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get presentationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set presentationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPresentationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPresentationId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get index => $_getIZ(1);
  @$pb.TagNumber(2)
  set index($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIndex() => $_has(1);
  @$pb.TagNumber(2)
  void clearIndex() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.String get slideId => $_getSZ(2);
  @$pb.TagNumber(3)
  set slideId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSlideId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSlideId() => $_clearField(3);

  @$pb.TagNumber(4)
  $core.double get at => $_getN(3);
  @$pb.TagNumber(4)
  set at($core.double value) => $_setDouble(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAt() => $_has(3);
  @$pb.TagNumber(4)
  void clearAt() => $_clearField(4);

  @$pb.TagNumber(5)
  $core.String get transition => $_getSZ(4);
  @$pb.TagNumber(5)
  set transition($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasTransition() => $_has(4);
  @$pb.TagNumber(5)
  void clearTransition() => $_clearField(5);

  @$pb.TagNumber(6)
  $core.double get duration => $_getN(5);
  @$pb.TagNumber(6)
  set duration($core.double value) => $_setFloat(5, value);
  @$pb.TagNumber(6)
  $core.bool hasDuration() => $_has(5);
  @$pb.TagNumber(6)
  void clearDuration() => $_clearField(6);
}

class TimerState extends $pb.GeneratedMessage {
  factory TimerState({
    $core.String? id,
    $core.double? remaining,
    $core.bool? running,
  }) {
    final result = TimerState._();
    if (id != null) result.id = id;
    if (remaining != null) result.remaining = remaining;
    if (running != null) result.running = running;
    return result;
  }

  TimerState._();

  factory TimerState.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TimerState()..mergeFromBuffer(data, registry);
  factory TimerState.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TimerState()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TimerState',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: TimerState.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aD(2, _omitFieldNames ? '' : 'remaining')
    ..aOB(3, _omitFieldNames ? '' : 'running')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TimerState clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TimerState copyWith(void Function(TimerState) updates) =>
      super.copyWith((message) => updates(message as TimerState)) as TimerState;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TimerState() / TimerState.new instead')
  static TimerState create() => TimerState._();
  static $pb.GeneratedMessage $_createMessage() => TimerState._();
  @$core.override
  TimerState createEmptyInstance() => TimerState._();
  @$core.pragma('dart2js:noInline')
  static TimerState getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TimerState>(TimerState.$_createMessage);
  static TimerState? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.double get remaining => $_getN(1);
  @$pb.TagNumber(2)
  set remaining($core.double value) => $_setDouble(1, value);
  @$pb.TagNumber(2)
  $core.bool hasRemaining() => $_has(1);
  @$pb.TagNumber(2)
  void clearRemaining() => $_clearField(2);

  @$pb.TagNumber(3)
  $core.bool get running => $_getBF(2);
  @$pb.TagNumber(3)
  set running($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasRunning() => $_has(2);
  @$pb.TagNumber(3)
  void clearRunning() => $_clearField(3);
}

class TimerTick extends $pb.GeneratedMessage {
  factory TimerTick({
    $core.Iterable<TimerState>? timers,
  }) {
    final result = TimerTick._();
    if (timers != null) result.timers.addAll(timers);
    return result;
  }

  TimerTick._();

  factory TimerTick.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TimerTick()..mergeFromBuffer(data, registry);
  factory TimerTick.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      TimerTick()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TimerTick',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: TimerTick.$_createMessage)
    ..pPM<TimerState>(1, _omitFieldNames ? '' : 'timers',
        subBuilder: TimerState.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TimerTick clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TimerTick copyWith(void Function(TimerTick) updates) =>
      super.copyWith((message) => updates(message as TimerTick)) as TimerTick;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use TimerTick() / TimerTick.new instead')
  static TimerTick create() => TimerTick._();
  static $pb.GeneratedMessage $_createMessage() => TimerTick._();
  @$core.override
  TimerTick createEmptyInstance() => TimerTick._();
  @$core.pragma('dart2js:noInline')
  static TimerTick getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TimerTick>(TimerTick.$_createMessage);
  static TimerTick? _defaultInstance;

  @$pb.TagNumber(1)
  $pb.PbList<TimerState> get timers => $_getList(0);
}

enum Event_Kind { slideChanged, timerTick, notSet }

class Event extends $pb.GeneratedMessage {
  factory Event({
    $fixnum.Int64? seq,
    SlideChanged? slideChanged,
    TimerTick? timerTick,
  }) {
    final result = Event._();
    if (seq != null) result.seq = seq;
    if (slideChanged != null) result.slideChanged = slideChanged;
    if (timerTick != null) result.timerTick = timerTick;
    return result;
  }

  Event._();

  factory Event.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromBuffer(data, registry);
  factory Event.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Event()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, Event_Kind> _Event_KindByTag = {
    2: Event_Kind.slideChanged,
    3: Event_Kind.timerTick,
    0: Event_Kind.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Event',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Event.$_createMessage)
    ..oo(0, [2, 3])
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<SlideChanged>(2, _omitFieldNames ? '' : 'slideChanged',
        subBuilder: SlideChanged.$_createMessage)
    ..aOM<TimerTick>(3, _omitFieldNames ? '' : 'timerTick',
        subBuilder: TimerTick.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Event copyWith(void Function(Event) updates) =>
      super.copyWith((message) => updates(message as Event)) as Event;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Event() / Event.new instead')
  static Event create() => Event._();
  static $pb.GeneratedMessage $_createMessage() => Event._();
  @$core.override
  Event createEmptyInstance() => Event._();
  @$core.pragma('dart2js:noInline')
  static Event getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Event>(Event.$_createMessage);
  static Event? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  Event_Kind whichKind() => _Event_KindByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearKind() => $_clearField($_whichOneof(0));

  @$pb.TagNumber(1)
  $fixnum.Int64 get seq => $_getI64(0);
  @$pb.TagNumber(1)
  set seq($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSeq() => $_has(0);
  @$pb.TagNumber(1)
  void clearSeq() => $_clearField(1);

  @$pb.TagNumber(2)
  SlideChanged get slideChanged => $_getN(1);
  @$pb.TagNumber(2)
  set slideChanged(SlideChanged value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasSlideChanged() => $_has(1);
  @$pb.TagNumber(2)
  void clearSlideChanged() => $_clearField(2);
  @$pb.TagNumber(2)
  SlideChanged ensureSlideChanged() => $_ensure(1);

  @$pb.TagNumber(3)
  TimerTick get timerTick => $_getN(2);
  @$pb.TagNumber(3)
  set timerTick(TimerTick value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasTimerTick() => $_has(2);
  @$pb.TagNumber(3)
  void clearTimerTick() => $_clearField(3);
  @$pb.TagNumber(3)
  TimerTick ensureTimerTick() => $_ensure(2);
}

class GoToSlide extends $pb.GeneratedMessage {
  factory GoToSlide({
    $core.String? presentationId,
    $core.int? index,
  }) {
    final result = GoToSlide._();
    if (presentationId != null) result.presentationId = presentationId;
    if (index != null) result.index = index;
    return result;
  }

  GoToSlide._();

  factory GoToSlide.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GoToSlide()..mergeFromBuffer(data, registry);
  factory GoToSlide.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      GoToSlide()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GoToSlide',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: GoToSlide.$_createMessage)
    ..aOS(1, _omitFieldNames ? '' : 'presentationId')
    ..aI(2, _omitFieldNames ? '' : 'index', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GoToSlide clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GoToSlide copyWith(void Function(GoToSlide) updates) =>
      super.copyWith((message) => updates(message as GoToSlide)) as GoToSlide;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use GoToSlide() / GoToSlide.new instead')
  static GoToSlide create() => GoToSlide._();
  static $pb.GeneratedMessage $_createMessage() => GoToSlide._();
  @$core.override
  GoToSlide createEmptyInstance() => GoToSlide._();
  @$core.pragma('dart2js:noInline')
  static GoToSlide getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GoToSlide>(GoToSlide.$_createMessage);
  static GoToSlide? _defaultInstance;

  @$pb.TagNumber(1)
  $core.String get presentationId => $_getSZ(0);
  @$pb.TagNumber(1)
  set presentationId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPresentationId() => $_has(0);
  @$pb.TagNumber(1)
  void clearPresentationId() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get index => $_getIZ(1);
  @$pb.TagNumber(2)
  set index($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasIndex() => $_has(1);
  @$pb.TagNumber(2)
  void clearIndex() => $_clearField(2);
}

class Command extends $pb.GeneratedMessage {
  factory Command({
    $fixnum.Int64? id,
    GoToSlide? go,
  }) {
    final result = Command._();
    if (id != null) result.id = id;
    if (go != null) result.go = go;
    return result;
  }

  Command._();

  factory Command.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromBuffer(data, registry);
  factory Command.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Command()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Command',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Command.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'id', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..aOM<GoToSlide>(2, _omitFieldNames ? '' : 'go',
        subBuilder: GoToSlide.$_createMessage)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Command copyWith(void Function(Command) updates) =>
      super.copyWith((message) => updates(message as Command)) as Command;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Command() / Command.new instead')
  static Command create() => Command._();
  static $pb.GeneratedMessage $_createMessage() => Command._();
  @$core.override
  Command createEmptyInstance() => Command._();
  @$core.pragma('dart2js:noInline')
  static Command getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Command>(Command.$_createMessage);
  static Command? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get id => $_getI64(0);
  @$pb.TagNumber(1)
  set id($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  GoToSlide get go => $_getN(1);
  @$pb.TagNumber(2)
  set go(GoToSlide value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasGo() => $_has(1);
  @$pb.TagNumber(2)
  void clearGo() => $_clearField(2);
  @$pb.TagNumber(2)
  GoToSlide ensureGo() => $_ensure(1);
}

class Ack extends $pb.GeneratedMessage {
  factory Ack({
    $fixnum.Int64? id,
    $fixnum.Int64? seq,
  }) {
    final result = Ack._();
    if (id != null) result.id = id;
    if (seq != null) result.seq = seq;
    return result;
  }

  Ack._();

  factory Ack.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ack()..mergeFromBuffer(data, registry);
  factory Ack.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Ack()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Ack',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Ack.$_createMessage)
    ..a<$fixnum.Int64>(1, _omitFieldNames ? '' : 'id', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..a<$fixnum.Int64>(2, _omitFieldNames ? '' : 'seq', $pb.PbFieldType.OU6,
        defaultOrMaker: $fixnum.Int64.ZERO)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ack clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Ack copyWith(void Function(Ack) updates) =>
      super.copyWith((message) => updates(message as Ack)) as Ack;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Ack() / Ack.new instead')
  static Ack create() => Ack._();
  static $pb.GeneratedMessage $_createMessage() => Ack._();
  @$core.override
  Ack createEmptyInstance() => Ack._();
  @$core.pragma('dart2js:noInline')
  static Ack getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Ack>(Ack.$_createMessage);
  static Ack? _defaultInstance;

  @$pb.TagNumber(1)
  $fixnum.Int64 get id => $_getI64(0);
  @$pb.TagNumber(1)
  set id($fixnum.Int64 value) => $_setInt64(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  @$pb.TagNumber(2)
  $fixnum.Int64 get seq => $_getI64(1);
  @$pb.TagNumber(2)
  set seq($fixnum.Int64 value) => $_setInt64(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeq() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeq() => $_clearField(2);
}

class Subscribe extends $pb.GeneratedMessage {
  factory Subscribe({
    $core.int? rate,
    $core.int? seconds,
  }) {
    final result = Subscribe._();
    if (rate != null) result.rate = rate;
    if (seconds != null) result.seconds = seconds;
    return result;
  }

  Subscribe._();

  factory Subscribe.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Subscribe()..mergeFromBuffer(data, registry);
  factory Subscribe.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      Subscribe()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Subscribe',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'mypresenter'),
      createEmptyInstance: Subscribe.$_createMessage)
    ..aI(1, _omitFieldNames ? '' : 'rate', fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'seconds', fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Subscribe clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Subscribe copyWith(void Function(Subscribe) updates) =>
      super.copyWith((message) => updates(message as Subscribe)) as Subscribe;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  @$core.Deprecated('Use Subscribe() / Subscribe.new instead')
  static Subscribe create() => Subscribe._();
  static $pb.GeneratedMessage $_createMessage() => Subscribe._();
  @$core.override
  Subscribe createEmptyInstance() => Subscribe._();
  @$core.pragma('dart2js:noInline')
  static Subscribe getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Subscribe>(Subscribe.$_createMessage);
  static Subscribe? _defaultInstance;

  @$pb.TagNumber(1)
  $core.int get rate => $_getIZ(0);
  @$pb.TagNumber(1)
  set rate($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasRate() => $_has(0);
  @$pb.TagNumber(1)
  void clearRate() => $_clearField(1);

  @$pb.TagNumber(2)
  $core.int get seconds => $_getIZ(1);
  @$pb.TagNumber(2)
  set seconds($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSeconds() => $_has(1);
  @$pb.TagNumber(2)
  void clearSeconds() => $_clearField(2);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
