// Decode cost on the Dart (UI) side for the files the Rust `codec` bench writes.
// Each case: decode, then walk every slide (count slides, sum text lengths) so lazy formats pay too.
// "typed" also builds Dart model objects from the maps, as a real UI would.
// Run AOT: dart compile exe bin/decode.dart -o /scratch/work/api-research-data/decode && that binary.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:api_bench_dart/gen/mypresenter.pb.dart' as pb;
import 'package:cbor/cbor.dart';
import 'package:flat_buffers/flex_buffers.dart' as flex;
import 'package:msgpack_dart/msgpack_dart.dart' as msgpack;

const dir = '/scratch/work/api-research-data';

class TextBox {
  final String text, font;
  final List<double> rect, color;
  final double size;
  TextBox(Map m)
      : text = m['text'],
        font = m['font'],
        rect = [for (final x in m['rect']) (x as num).toDouble()],
        color = [for (final x in m['color']) (x as num).toDouble()],
        size = (m['size'] as num).toDouble();
}

class Slide {
  final String id, label, notes;
  final bool enabled;
  final List<Object> elements;
  final List<Map> actions;
  Slide(Map m)
      : id = m['id'],
        label = m['label'],
        notes = m['notes'],
        enabled = m['enabled'],
        elements = [for (final e in m['elements']) e['type'] == 'text' ? TextBox(e) : e],
        actions = [for (final a in m['actions']) a as Map];
}

class Group {
  final String id, name;
  final List<Slide> slides;
  Group(Map m)
      : id = m['id'],
        name = m['name'],
        slides = [for (final s in m['slides']) Slide(s)];
}

class Presentation {
  final String id, name, library;
  final List<Group> groups;
  Presentation(Map m)
      : id = m['id'],
        name = m['name'],
        library = m['library'],
        groups = [for (final g in m['groups']) Group(g)];
}

/// Walk of generic maps/lists: (slides, text chars).
(int, int) walkMaps(Object decoded) {
  final list = decoded is List ? decoded : [decoded];
  var slides = 0, chars = 0;
  for (final p in list) {
    for (final g in (p as Map)['groups']) {
      for (final s in g['slides']) {
        slides++;
        for (final e in s['elements']) {
          if (e['type'] == 'text') chars += (e['text'] as String).length;
        }
      }
    }
  }
  return (slides, chars);
}

(int, int) walkTyped(List<Presentation> ps) {
  var slides = 0, chars = 0;
  for (final p in ps) {
    for (final g in p.groups) {
      for (final s in g.slides) {
        slides++;
        for (final e in s.elements) {
          if (e is TextBox) chars += e.text.length;
        }
      }
    }
  }
  return (slides, chars);
}

(int, int) walkPb(List<pb.Presentation> ps) {
  var slides = 0, chars = 0;
  for (final p in ps) {
    for (final g in p.groups) {
      for (final s in g.slides) {
        slides++;
        for (final e in s.elements) {
          if (e.hasText()) chars += e.text.text.length;
        }
      }
    }
  }
  return (slides, chars);
}

(int, int) walkFlex(flex.Reference r) {
  final list = r.isVector ? r.vectorIterable : [r];
  var slides = 0, chars = 0;
  for (final p in list) {
    for (final g in p['groups'].vectorIterable) {
      for (final s in g['slides'].vectorIterable) {
        slides++;
        for (final e in s['elements'].vectorIterable) {
          if (e['type'].stringValue == 'text') chars += e['text'].stringValue!.length;
        }
      }
    }
  }
  return (slides, chars);
}

List<Presentation> typed(Object decoded) =>
    [for (final p in (decoded is List ? decoded : [decoded])) Presentation(p as Map)];

final jsonUtf8 = utf8.decoder.fuse(json.decoder);

/// Median microseconds of [runs] calls.
double bench(int runs, Object? Function() f) {
  final t = <int>[];
  final sw = Stopwatch();
  for (var i = 0; i < runs; i++) {
    sw
      ..reset()
      ..start();
    f();
    sw.stop();
    t.add(sw.elapsedMicroseconds);
  }
  t.sort();
  return t[t.length ~/ 2].toDouble();
}

/// Median nanoseconds per call for tiny messages.
double benchSmall(Object? Function() f) {
  for (var i = 0; i < 20000; i++) {
    f();
  }
  const n = 200000;
  final sw = Stopwatch()..start();
  for (var i = 0; i < n; i++) {
    f();
  }
  return sw.elapsedMicroseconds * 1000 / n;
}

String fmtUs(double us) => us >= 1000 ? '${(us / 1000).toStringAsFixed(1)} ms' : '${us.toStringAsFixed(1)} us';

void main() {
  print('| case | format | bytes | decode + walk | decode + typed objects |');
  print('|---|---|---|---|---|');
  for (final (name, file, runs) in [('library', 'library', 9), ('median song', 'song', 2000)]) {
    Uint8List rd(String ext) => File('$dir/$file.$ext').readAsBytesSync();
    final j = rd('json_serde_json'), m = rd('msgpack_named'), c = rd('cbor_ciborium'), p = rd('protobuf'), f = rd('flexbuffers');
    final expect = walkMaps(jsonUtf8.convert(j)!);
    void check((int, int) got) {
      if (got != expect) throw 'mismatch $got vs $expect';
    }

    check(walkMaps(msgpack.deserialize(m)));
    check(walkMaps(cbor.decode(c).toObject()!));
    check(walkPb(name == 'library' ? pb.Presentations.fromBuffer(p).items : [pb.Presentation.fromBuffer(p)]));
    check(walkFlex(flex.Reference.fromBuffer(f.buffer)));
    check(walkTyped(typed(jsonUtf8.convert(j)!)));

    void row(String fmt, int bytes, double walk, double? typedUs) =>
        print('| $name | $fmt | $bytes | ${fmtUs(walk)} | ${typedUs == null ? 'n/a' : fmtUs(typedUs)} |');
    row('JSON (dart:convert)', j.length, bench(runs, () => walkMaps(jsonUtf8.convert(j)!)),
        bench(runs, () => walkTyped(typed(jsonUtf8.convert(j)!))));
    row('MessagePack (msgpack_dart)', m.length, bench(runs, () => walkMaps(msgpack.deserialize(m))),
        bench(runs, () => walkTyped(typed(msgpack.deserialize(m)))));
    row('CBOR (cbor)', c.length, bench(runs, () => walkMaps(cbor.decode(c).toObject()!)),
        bench(runs, () => walkTyped(typed(cbor.decode(c).toObject()!))));
    row('protobuf (protobuf, typed by codegen)', p.length,
        bench(runs, () => walkPb(name == 'library' ? pb.Presentations.fromBuffer(p).items : [pb.Presentation.fromBuffer(p)])), null);
    row('FlexBuffers (flat_buffers, lazy)', f.length, bench(runs, () => walkFlex(flex.Reference.fromBuffer(f.buffer))), null);
  }

  print('\n| event | format | bytes | decode ns |');
  print('|---|---|---|---|');
  for (final ev in ['slide_changed', 'timer_tick']) {
    Uint8List rd(String ext) => File('$dir/$ev.$ext').readAsBytesSync();
    final j = rd('json_serde_json'), m = rd('msgpack_named'), c = rd('cbor_ciborium'), p = rd('protobuf');
    String ns(double v) => v.toStringAsFixed(0);
    print('| $ev | JSON | ${j.length} | ${ns(benchSmall(() => (jsonUtf8.convert(j) as Map)['seq']))} |');
    print('| $ev | MessagePack | ${m.length} | ${ns(benchSmall(() => (msgpack.deserialize(m) as Map)['seq']))} |');
    print('| $ev | CBOR | ${c.length} | ${ns(benchSmall(() => (cbor.decode(c).toObject() as Map)['seq']))} |');
    print('| $ev | protobuf | ${p.length} | ${ns(benchSmall(() => pb.Event.fromBuffer(p).seq))} |');
  }
}
