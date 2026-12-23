import 'dart:io';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/backgrounds/browser.dart' show BackgroundTile;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/show/playlist_pane.dart';

import 'live_safety_test.dart' show live, done, key;
import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('Backgrounds are visible and searchable without a card or imported files', (t) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 85);
    var shelfReads = 0;
    final previous = core.answer;
    core.answer = (r) {
      if (!r.hasListMedia()) return previous?.call(r);
      shelfReads++;
      return Response(mediaShelf: MediaShelf());
    };
    Future<void> open(String name) async {
      await t.tap(find.text(name).first);
      await t.pumpAndSettle();
    }
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    await open('Library');
    await open('Backgrounds');
    final shown = find.byType(BackgroundTile).evaluate().map((e) => (e.widget as BackgroundTile).name).toList();
    expect(shown, isNotEmpty);
    await t.tap(find.byType(BackgroundTile).at(1));
    await t.pumpAndSettle();
    expect(find.text(shown[1]), findsNWidgets(2), reason: 'under its tile and beside the large picture');
    final search = find.descendant(of: find.byType(LibraryPage), matching: find.byType(EditableText)).first;
    await t.enterText(search, 'engraved crown');
    await t.pumpAndSettle();
    expect(find.text('Engraved crown'), findsWidgets);
    expect(find.text(shown[1]), findsNothing);
    expect(shelfReads, 0);
    await open('Background files');
    expect(shelfReads, 1);
    expect(find.byType(BackgroundTile), findsNothing);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Canva page imports as an announcement video without changing Live', (t) async {
    final (_, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 60);
    final existing = core.answer;
    final poster = File('test/fixtures/media-poster.jpg').readAsBytesSync();
    var imported = false;
    core.answer = (r) {
      if (r.hasImportMedia()) {
        if (r.importMedia.canvaUrl.isNotEmpty) {
          return Response(canvaMedia: CanvaMediaPreview(id: 'canva-pages', name: 'Pengumuman', pages: [
            CanvaMediaPage(thumbnail: poster), CanvaMediaPage(thumbnail: poster, motion: true, audio: true, millis: 5200),
          ]));
        }
        expect(r.importMedia.canvaPackage, 'canva-pages');
        expect(r.importMedia.canvaPage, 2);
        expect(r.importMedia.canvaVideo, isTrue);
        imported = true;
        return Response(done: Done(id: 'announcement.mp4'));
      }
      if (r.hasListMedia()) {
        return Response(mediaShelf: MediaShelf(assets: [
          if (imported) MediaAsset(name: 'Announcement', path: 'announcement.mp4', video: true, foreground: true),
        ]));
      }
      if (r.hasMediaPoster()) return Response(mediaPoster: MediaPoster(jpeg: poster));
      return existing?.call(r);
    };
    t.view.physicalSize = const Size(1366, 768);
    Future<void> tap(Finder target) async {
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }
    Finder button(String tooltip) => find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, tooltip));
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    await tap(find.text('Library').first);
    await tap(find.text('Posters & videos').first);
    await tap(button('Media from Canva'));
    await t.enterText(find.byType(EditableText).last, 'https://canva.link/example12345');
    await t.pumpAndSettle();
    await tap(find.text('Check pages'));
    expect(find.text('Video'), findsNothing);
    expect(find.text('Page 1 of 2'), findsOneWidget);
    await tap(find.text('Change link'));
    final link = t.widget<EditableText>(find.byType(EditableText).last);
    expect(link.focusNode.hasFocus, isTrue);
    expect(link.controller.text, 'https://canva.link/example12345');
    await tap(find.text('Check pages'));
    await tap(button('Next page'));
    expect(find.text('Page 2 of 2'), findsOneWidget);
    await key(t, LogicalKeyboardKey.arrowLeft);
    await t.pumpAndSettle();
    expect(find.text('Page 1 of 2'), findsOneWidget);
    await key(t, LogicalKeyboardKey.arrowRight);
    await t.pumpAndSettle();
    await tap(find.text('Video'));
    expect(find.text('Import poster'), findsNothing);
    await tap(find.text('Import video'));
    expect(imported, isTrue);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Edit follows the visible card once, then keeps the operator selection on return', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    final view = t.widget<Storyboard>(find.byType(Storyboard)).view;
    expect(view.plan.selectedItem.value, show.liveItem);
    final next = find.descendant(of: find.byType(Storyboard), matching: find.text('Lagu Kedua')).first;
    await t.ensureVisible(next);
    await t.tap(next);
    await t.pumpAndSettle();
    final selected = view.plan.selectedItem.value;
    expect(selected, isNotNull);
    expect(selected, isNot(show.liveItem));
    await key(t, LogicalKeyboardKey.f12);
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    expect(view.plan.selectedItem.value, selected);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Edit reveals the card browsed below the fold without advancing Live', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    t.view.physicalSize = const Size(800, 600);
    show.viewed.value = show.playlist!.items.length - 1;
    await t.pumpAndSettle();
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    final card = find.descendant(of: find.byType(Storyboard), matching: find.text('Pengumuman 01.jpg'));
    expect(card.hitTestable(), findsOneWidget);
    expect(show.air.value.presentationId, 'a');
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  testWidgets('Edit shows a planned type only while the slot has no content', (t) async {
    final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
    final r = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    r.segments[2].items.first.libraryCategory = 'Song';
    r.segments[3].items.add(Item(id: 'waiting', placeholder: 'Sunday sermon', libraryCategory: 'PPT'));
    show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
    await t.pumpAndSettle();
    await key(t, LogicalKeyboardKey.f12);
    await t.pumpAndSettle();
    Finder detail(String value) => find.descendant(of: find.byType(Storyboard), matching: find.text(value));
    expect(detail('Lyrics · 9 slides'), findsOneWidget);
    expect(detail('Presentations'), findsOneWidget);
    expect(edits, isEmpty);
    expect(core.sent, isEmpty);
    await done(t);
  });

  for (final entry in const {'Songs': 'Song', 'Liturgy': 'Liturgi', 'Scripture': 'Ayat',
      'Text': 'Teks rundown', 'Posters & videos': 'Media'}.entries) {
    final kind = entry.key;
    testWidgets('Library · $kind uses the selected segment ID after a move and never takes Live', (t) async {
      final (show, core, edits) = await live(t, rundownTelemetry(slide: 0), fake: FakeCore()..protocolMinor = 35);
      if (entry.value != 'Media') {
        show.onEvent(Event(presentationChanged: PresentationChanged(
          id: 'b', revision: Int64(2), summary: PresentationSummary(id: 'b', name: 'Lagu Kedua',
          library: entry.value, revision: Int64(2), slides: 3))));
      }
      final existing = core.answer;
      final poster = File('test/fixtures/media-poster.jpg').readAsBytesSync();
      core.answer = (r) {
        if (r.hasSearchLibrary()) {
          return Response(libraryHits: LibraryHits(hits: [
            LibraryHit(id: 'b', name: 'Lagu Kedua', library: r.searchLibrary.library, slides: 3, title: true),
          ]));
        }
        if (r.hasListMedia()) {
          return Response(mediaShelf: MediaShelf(assets: [
            MediaAsset(name: 'Announcements', path: 'poster.jpg'),
            MediaAsset(name: 'Clouds', path: 'sky.jpg', background: true),
          ]));
        }
        if (r.hasMediaPoster()) return Response(mediaPoster: MediaPoster(jpeg: poster));
        return existing?.call(r);
      };
      t.view.physicalSize = const Size(1366, 768);
      Future<void> tap(Finder target) async {
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }
      await key(t, LogicalKeyboardKey.f12);
      await t.pumpAndSettle();
      await tap(find.text('Library').first);
      final add = find.text('Add to rundown…');
      final search = find.descendant(of: find.byType(LibraryPage), matching: find.byType(EditableText)).first;
      if (kind != 'Songs') {
        await t.enterText(search, 'Only a song has this name');
        await t.pumpAndSettle();
        await tap(find.text('Backgrounds'));
        expect(t.widget<EditableText>(search).controller.text, isEmpty);
        expect(add, findsNothing);
        await tap(find.text(kind));
      }
      expect(add, findsOneWidget);
      await tap(add);
      await key(t, LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.byType(MpMenu), findsNothing);
      expect(edits, isEmpty);
      await key(t, LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      final r = show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
      r.segments.add(r.segments.removeAt(3));
      show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));
      await t.pumpAndSettle();
      await tap(find.byWidgetPredicate((w) => w is MpButton && (w.semanticLabel?.startsWith('Add to Firman,') ?? false)));
      final added = edits.single.replace.segments.singleWhere((s) => s.id == 'g4').items.single;
      expect(added.libraryCategory, entry.value);
      if (kind == 'Posters & videos') {
        expect(added.media.path, 'poster.jpg');
        expect(added.media.standalone, isTrue);
      } else {
        expect(added.presentation.presentationId, 'b');
      }
      final title = added.hasMedia() ? added.media.name : added.presentation.name;
      final row = find.descendant(of: find.byType(Storyboard), matching: find.text(title)).last;
      expect(row.hitTestable(), findsOneWidget, reason: 'The result must be visible even in the last segment.');
      expect(find.byType(Storyboard), findsOneWidget);
      expect(show.air.value.presentationId, 'a');
      expect(core.sent, isEmpty);
      await done(t);
    });
  }
}
