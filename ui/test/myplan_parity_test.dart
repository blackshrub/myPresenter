import 'dart:convert';
import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/edit/lyrics.dart' show lyricsOf, parseLyrics, rebuild;
import 'package:mypresenter_ui/state/show.dart';

void main() {
  test('a merged myPlan lyric keeps the same cue and repeat order in the desktop editor', () {
    final fixture = jsonDecode(File('../contracts/myplan/lyric-merge.json').readAsStringSync());
    final before = Presentation()..mergeFromProto3Json(fixture['before']);
    final after = Presentation()..mergeFromProto3Json(fixture['after']);
    final split = before.deepCopy();
    split.groups.single.slides
      ..clear()
      ..addAll((fixture['splitSlides'] as List).map((s) => Slide()..mergeFromProto3Json(s)));
    expect(Doc(split, Int64(2)).order.map((s) => s.slide.id),
        ['first', 'inserted', 'second', 'first', 'inserted', 'second']);
    final remaining = before.deepCopy();
    remaining.groups.single.slides.removeWhere((s) => fixture['deletedSlideIds'].contains(s.id));
    expect(Doc(remaining, Int64(2)).order.map((s) => s.slide.id), ['second', 'second']);
    expect(rebuild(before, parseLyrics(lyricsOf(remaining))).toProto3Json(), remaining.toProto3Json());
    final rebuilt = rebuild(before, parseLyrics(lyricsOf(after)));
    expect(rebuilt.toProto3Json(), fixture['after']);
    final opened = Doc(Presentation.fromBuffer(after.writeToBuffer()), Int64(2));
    expect(opened.order.map((s) => s.slide.id), ['first', 'first']);
    expect(rebuild(after, parseLyrics(lyricsOf(after))).toProto3Json(), fixture['after']);
  });

  test('myPlan rundown opens, plays in card order and survives an operator edit', () {
    final payload = jsonDecode(File('../contracts/myplan/rundown.json').readAsStringSync());
    final plan = Rundown()..mergeFromProto3Json(payload);
    expect(plan.toProto3Json(), payload);
    final cards = plan.segments.expand((s) => s.items);
    final welcome = cards.first;
    expect(welcome.hasDurationSeconds(), isTrue);
    expect(welcome.placement.hasSlideIndex(), isTrue);
    expect(plan.hasTargetEndMinute(), isTrue);
    expect(plan.segments.first.media.hasMusicVolumePercent(), isTrue);
    expect(cards.firstWhere((i) => i.hasMedia()).media.playback.hasPauseMusic(), isTrue);
    final singing = cards.firstWhere((i) => i.hasPresentation());
    expect(plannedSeconds(serviceDuration(singing.durationSeconds)), 125);
    expect(cards.fold<int>(0, (sum, i) => sum + i.durationSeconds), 382);
    final song = Presentation()..mergeFromProto3Json(jsonDecode(File('../contracts/myplan/lyrics.json').readAsStringSync()));
    final order = Doc(song, Int64.ONE).orderForItem(singing.presentation);
    expect(order.map((s) => s.slide.id), ['c1', 'blank', 'v1', 'v2', 'c1', 'blank']);

    final additions = jsonDecode(File('../contracts/myplan/lyric-additions.json').readAsStringSync());
    final before = song.deepCopy();
    song.groups.first.slides.add(Slide()..mergeFromProto3Json(additions['slide']));
    song.groups.insert(1, Group()..mergeFromProto3Json(additions['section']));
    // Rebuild through the desktop editor. Its generated ID is local, but the
    // definition position and selected arrangement must match the PIC's edit.
    final edited = rebuild(before, parseLyrics(lyricsOf(song)));
    expect(edited.groups.map((g) => g.name), ['Verse', 'Pre-Chorus', 'Chorus']);
    final addedId = edited.groups[1].id;
    expect(edited.arrangements.first.groups.map((id) => id == addedId ? 'pc' : id), additions['order']);
    final noMap = before.deepCopy()
      ..clearSelectedArrangement()
      ..arrangements.clear();
    final defaultOrder = Doc(rebuild(noMap, parseLyrics(lyricsOf(song))), Int64(2));
    expect(defaultOrder.presentation.arrangements, isEmpty);
    expect(defaultOrder.order.map((s) => s.group.name),
        ['Verse', 'Verse', 'Verse', 'Pre-Chorus', 'Chorus', 'Chorus']);

    song.arrangements.first.groups
      ..clear()
      ..addAll(List<String>.from(additions['order']));
    final grown = Doc(Presentation.fromBuffer(song.writeToBuffer()), Int64(2));
    expect(grown.order.map((s) => s.slide.id), additions['playback']);
    expect(grown.orderForItem(singing.presentation).map((s) => s.slide.id), ['c1', 'blank', 'v1', 'v2', 'v3', 'c1', 'blank']);

    singing.operatorNote = 'Dari PIC';
    singing.sungLanguage = 'en';
    final reading = cards.firstWhere((i) => i.libraryCategory == 'Liturgi');
    reading.liturgyText = 'Naskah PIC\nAmin';
    final talk = cards.firstWhere((i) => i.id == 'deck');
    expect([talk.speaker, talk.topic], ['Pdt. Yohanes', 'Hidup dalam kasih']);
    talk.speaker = 'Pdt. Yohanes Wibowo';
    final guest = cards.firstWhere((i) => i.hasLaptop());
    expect(itemLabel(playlistItemOf(guest)), 'Laptop pembicara');
    guest.laptop = 'Laptop Ibu Maria';
    plan.clearTargetEndMinute();
    final saved = Rundown.fromBuffer(plan.writeToBuffer());
    payload['segments'][0]['items'][1]['operatorNote'] = 'Dari PIC';
    payload['segments'][0]['items'][1]['sungLanguage'] = 'en';
    payload['segments'][0]['items'][2]['liturgyText'] = 'Naskah PIC\nAmin';
    payload['segments'][2]['items'][3]['speaker'] = 'Pdt. Yohanes Wibowo';
    payload['segments'][2]['items'][4]['laptop'] = 'Laptop Ibu Maria';
    payload.remove('targetEndMinute');
    expect(saved.toProto3Json(), payload);
  });
}
