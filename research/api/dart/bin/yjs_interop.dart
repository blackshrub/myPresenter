// Can the pure-Dart Yjs port read what Rust Yrs writes? Loads the median song's Yrs snapshot,
// applies the edit update from the Rust `sync` bench, then loads all 1,340 snapshots for time and RSS.
// Also syncs the same edit between two yjs_dart replicas, to tell a port bug from a format gap.
import 'dart:io';
import 'dart:typed_data';

import 'package:yjs_dart/yjs_dart.dart';

const dir = '/scratch/work/api-research-data';

/// Text of the first text box, the same element the Rust bench edits.
String firstText(Doc d) {
  final p = d.getMap<dynamic>('p')!;
  for (final g in (p.get('groups') as YArray).toArray()) {
    for (final s in ((g as YMap).get('slides') as YArray).toArray()) {
      for (final e in ((s as YMap).get('elements') as YArray).toArray()) {
        if ((e as YMap).get('type') == 'text') return (e.get('text') as YText).toString();
      }
    }
  }
  throw 'no text';
}

/// Two Dart replicas, one ASCII edit (replace 4 characters at 8), synced by state vector.
void dartOnly() {
  final a = Doc();
  final m = a.getMap<dynamic>('p')!;
  m.set('text', YText());
  final t = m.get('text') as YText;
  t.insert(0, 'abcdefghijklmnopqrstuvwxyz0123456789A');
  final b = Doc();
  applyUpdate(b, encodeStateAsUpdate(a));
  final sv = encodeStateVector(b);
  t.delete(8, 4);
  t.insert(8, 'Yesus');
  applyUpdate(b, encodeStateAsUpdate(a, sv));
  final got = (b.getMap<dynamic>('p')!.get('text') as YText).toString();
  print('yjs_dart to yjs_dart, same edit: ${got == t.toString() ? 'OK' : 'MISMATCH'} '
      '(${t.toString().length} chars expected, ${got.length} received)');
}

void main() {
  dartOnly();
  final doc = Doc();
  applyUpdate(doc, File('$dir/yrs_song_snapshot.bin').readAsBytesSync());
  final before = firstText(doc);
  applyUpdate(doc, File('$dir/yrs_song_edit.bin').readAsBytesSync());
  final after = firstText(doc);
  final expect = '${before.substring(0, 8)}Yesus${before.substring(12)}';
  print('Yrs snapshot + edit read by yjs_dart: ${after == expect ? 'OK' : 'MISMATCH'} '
      '(${before.length} -> ${after.length} chars)');

  final all = File('$dir/yrs_all_snapshots.bin').readAsBytesSync();
  final rss0 = ProcessInfo.currentRss;
  final sw = Stopwatch()..start();
  final docs = <Doc>[];
  for (var o = 0; o < all.length;) {
    final n = ByteData.sublistView(all, o, o + 4).getUint32(0, Endian.little);
    final d = Doc();
    applyUpdate(d, Uint8List.sublistView(all, o + 4, o + 4 + n));
    docs.add(d);
    o += 4 + n;
  }
  print('yjs_dart: loaded ${docs.length} Yrs snapshots (${(all.length / 1e6).toStringAsFixed(1)} MB) in '
      '${sw.elapsedMilliseconds} ms, RSS +${((ProcessInfo.currentRss - rss0) / 1e6).toStringAsFixed(0)} MB');
}
