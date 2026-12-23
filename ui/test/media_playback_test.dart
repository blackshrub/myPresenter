import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' hide Element;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError;
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align, Image;
import 'package:mypresenter_ui/api/saved.dart';
import 'package:mypresenter_ui/app.dart';
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/edit/media_playback.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/plan/plan.dart';
import 'package:mypresenter_ui/show/chrome.dart' show clockNow;
import 'package:mypresenter_ui/show/media_preview.dart';
import 'package:mypresenter_ui/show/slide_tile.dart' show MpCard;
import 'package:mypresenter_ui/show/slides_pane.dart' show SlidesPane;
import 'package:mypresenter_ui/show/strip.dart' show ServiceStrip;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

const _name = 'Donor darah.mp4';

class _Booth {
  _Booth({this.hasAudio = true});
  final bool hasAudio;
  final core = FakeCore()..protocolMinor = 21;
  late final show = ShowController(core);
  final edits = <Rundown>[];
  final requests = <MediaPosterRequest>[];
  final picture = File('test/fixtures/media-poster.jpg').readAsBytesSync();
  late MediaItem media;
  bool posterUnavailable = false;
  bool pictureCard = false;
  SegmentMedia? segmentMedia;

  void load() {
    final snapshot = sundayRundownSnapshot();
    if (segmentMedia != null) snapshot.rundowns.first.segments[2].media = segmentMedia!;
    for (final screen in snapshot.screens) {
      screen.width = screen.stage ? 1024 : 1920;
      screen.height = screen.stage ? 768 : 1080;
    }
    media = MediaItem(name: _name, path: 'D:/Media/$_name', standalone: true, playback: MediaPlayback(
      startMs: 3250, endMs: 31500, volumePercent: 85,
    ));
    if (pictureCard) {
      media = MediaItem(name: 'Welcome', path: 'D:/Media/welcome.jpg', standalone: true, playback: MediaPlayback(
        fill: true, onEnd: MediaEnd.MEDIA_END_HOLD,
      ));
    }
    snapshot.rundowns.first.segments[2].items.insert(1, Item(
      id: 'clip', level: ItemLevel.ITEM_LEVEL_RUNDOWN, media: media,
      operatorNote: 'Putar sesudah pengumuman.',
    ));
    core.answer = (r) {
      if (r.hasListMedia()) {
        return Response(mediaShelf: MediaShelf(assets: [
        MediaAsset(name: 'Poster donor', path: 'D:/Media/poster.jpg'),
        MediaAsset(name: _name, path: media.path, video: true),
        MediaAsset(name: 'New clip', path: 'D:/Media/new.mp4', video: true, background: true, foreground: true),
        MediaAsset(name: 'Only a backdrop', path: 'D:/Media/sky.jpg', background: true),
        ]));
      }
      if (r.hasMediaPoster()) {
        requests.add(r.mediaPoster);
        if (posterUnavailable && r.mediaPoster.path.endsWith('poster.jpg')) return Response();
        final video = isVideo(r.mediaPoster.path);
        return Response(mediaPoster: MediaPoster(
          jpeg: picture, duration: video ? 78 : null, hasAudioTrack: video && hasAudio, width: 1920, height: 1080,
          fileBytes: Int64(18490000), codec: video ? 'h264' : 'jpeg',
          motionFrames: r.mediaPoster.motion ? [picture, picture] : null,
        ));
      }
      if (!r.hasEditRundown()) return null;
      final change = r.editRundown;
      final next = change.replace.deepCopy()..revision = change.baseRevision + Int64.ONE;
      edits.add(next);
      update(next);
      return Response(done: Done(id: next.id, revision: next.revision));
    };
    show.onSnapshot(snapshot);
    core.sent.clear();
  }

  void update(Rundown r) => show.onEvent(Event(rundownChanged: RundownChanged(id: r.id, revision: r.revision, rundown: r)));

  Future<void> open(WidgetTester tester, {String lang = 'en', bool edit = true}) async {
    load();
    show.onTelemetry(edit ? rundownTelemetry(slide: 0) : (rundownTelemetry(id: 'media-item:abc', item: 'clip', slide: 0)
      ..slides = 1
      ..playingMedia = media.deepCopy()
      ..videoStart = 10
      ..time = 16
      ..videoEnd = 38.25));
    await tester.pumpWidget(MpApp(show: show, locale: Locale(lang), animationsOff: () => lang == 'id'));
    await tester.pump();
    await tester.runAsync(() => precacheImage(MemoryImage(picture), tester.element(find.byType(Overlay).first)));
    if (edit) {
      await tester.sendKeyEvent(LogicalKeyboardKey.f12);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(media.name).first);
      await tester.tap(find.text(media.name).first);
    }
    await tester.pumpAndSettle();
    await tester.pump();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Item get saved => edits.last.segments[2].items[1];
}

Future<void> _tap(WidgetTester tester, String label) async {
  final button = find.text(label).last;
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder _field(String name) => find.descendant(
  of: find.byWidgetPredicate((w) => w is MpTextField && w.name == name),
  matching: find.byType(EditableText),
);

void main() {
  setUpAll(loadFonts);
  setUp(() => clockNow = () => DateTime(2026, 12, 13, 8, 18, 34));

  test('Media names distinguish collections, formats and nested folders across platforms', () {
    final shelf = [
      MediaAsset(path: '/media/intro.mp4', name: 'Intro', collection: 'Music'),
      MediaAsset(path: '/archive/intro.mp4', name: 'Intro', collection: 'Last year'),
      MediaAsset(path: 'banner.jpg', name: 'Banner'),
      MediaAsset(path: 'banner.mov', name: 'BANNER'),
      MediaAsset(path: r'D:\Files\Sunday\Slides\1.png', name: '1'),
      MediaAsset(path: '/tmp/Friday/Slides/1.png', name: '1'),
      MediaAsset(path: 'cover.png', name: 'Cover'),
    ];
    final labels = mediaDisambiguation([...shelf, shelf.first]);
    expect(labels.values, ['Music', 'Last year', 'JPG', 'MOV', 'Sunday/Slides', 'Friday/Slides']);
    expect(matchesMedia(shelf[4], 'sunday', labels[shelf[4].path]), isTrue);
    expect(matchesMedia(shelf[4], 'files', labels[shelf[4].path]), isFalse);
    expect(matchesMedia(shelf.last, 'cover.png', null), isTrue);
    final caseOnly = mediaDisambiguation([
      MediaAsset(path: '/home/sunday/teams/Logo.png', name: 'Logo'),
      MediaAsset(path: '/home/sunday/teams/logo.png', name: 'logo'),
    ]);
    expect(caseOnly.values, ['Logo.png', 'logo.png']);
  });

  test('Clip times keep milliseconds and reject partial or out of range inputs', () {
    for (final value in [0, 1, 50, 89999, 3600000, 3642015, 0xffffffff]) {
      expect(parseClipTime(clipTime(value, precise: true, separator: ',')), value);
    }
    expect(parseClipTime('01:24,50'), 84500);
    expect(parseClipTime('84.5'), 84500);
    for (final invalid in ['1:60', '1:60:10', '', ':', '-2', '2.', '0:0.0005', '4294967.296']) {
      expect(parseClipTime(invalid), isNull);
    }
    expect(Finding.fromCore(CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_DECODE))!.fails, isTrue);
    expect(Finding.fromCore(CheckFinding(kind: CheckKind.CHECK_KIND_MEDIA_RANGE))!.fails, isTrue);
  });

  testWidgets('Enlarging a cached page shows it on the first frame and never substitutes a different page', (tester) async {
    final booth = _Booth()..load();
    final cache = LibraryPosters(booth.core);
    addTearDown(cache.dispose);
    Widget preview(String location, String path) => Directionality(
      textDirection: TextDirection.ltr,
      child: WithLibraryPoster(
        key: ValueKey(location), cache: cache, media: MediaAsset(path: path),
        loading: const Text('Loading'),
        builder: (_, poster) => Text(poster == null ? 'Unavailable' : 'Selected page'),
      ),
    );
    await tester.pumpWidget(preview('grid', 'page1.jpg'));
    await tester.pumpAndSettle();
    expect(find.text('Selected page'), findsOneWidget);
    await tester.pumpWidget(preview('dialog', 'page1.jpg'));
    expect(find.text('Selected page'), findsOneWidget);
    expect(booth.requests, hasLength(1));
    booth.posterUnavailable = true;
    await tester.pumpWidget(preview('dialog', 'poster.jpg'));
    expect(find.text('Selected page'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Unavailable'), findsOneWidget);
    await booth.close(tester);
  });

  test('Reconnect compares layout precision and implicit defaults, never optional choices', () {
    final draft = DisplayPreset(look: LookInfo(screens: [
      ScreenLookInfo(screenId: 'led', themed: false, design: ScreenDesign(pictureRect: [.08, .01, .9, .86])),
    ]));
    final stored = DisplayPreset.fromBuffer(draft.writeToBuffer());
    stored.look.screens.first.clearThemed();
    expect(sameSavedValue(draft, stored), isTrue);
    expect(draft.look.screens.first.hasThemed(), isTrue);
    stored.look.screens.first.design.pictureFill = false;
    expect(sameSavedValue(draft, stored), isFalse);
    expect(sameSavedValue(StageLink(section: false), StageLink()), isFalse);
    expect(sameSavedValue(MediaPlayback(volumePercent: 0), MediaPlayback()), isFalse);
    expect(sameSavedValue(MediaPlayback(pauseMusic: false), MediaPlayback()), isFalse);
    expect(sameSavedValue(SegmentMedia(advance: false), SegmentMedia()), isFalse);
    expect(sameSavedValue(SegmentMedia(countdown: SegmentCountdown(bold: false, finishText: '', targetMinute: 0)),
        SegmentMedia(countdown: SegmentCountdown(targetMinute: 0))), isTrue);
    expect(sameSavedValue(SegmentCountdown(targetMinute: 0), SegmentCountdown()), isFalse);
  });

  testWidgets('Lost playback reply checks the exact saved clip without resending or changing Live', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    await booth.open(tester);
    await _tap(tester, 'Edit playback');
    await tester.enterText(_field('Start'), '0:01.2');
    await tester.enterText(_field('End'), '0:03.75');
    await tester.pumpAndSettle();
    var writes = 0;
    final answer = booth.core.answer!;
    booth.core.answer = (request) {
      if (!request.hasEditRundown()) return answer(request);
      if (++writes == 2) {
        final edit = request.editRundown;
        final saved = edit.replace.deepCopy()..revision = edit.baseRevision + Int64.ONE;
        saved.segments[2].items[1].media.playback..clearFill()..clearOnEnd();
        booth.update(saved);
      }
      throw CoreError(ErrorCode.ERROR_CODE_CORE_UNAVAILABLE, 'connection closed');
    };
    await _tap(tester, 'Apply to card');
    expect(find.textContaining('has not confirmed'), findsOneWidget);
    expect(writes, 1);
    await _tap(tester, 'Apply to card');
    expect(find.textContaining('has not confirmed'), findsNothing);
    expect(find.text('Apply to card'), findsNothing);
    expect(writes, 2);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  for (final picture in [false, true]) {
    testWidgets('Double-click media opens the ${picture ? 'layout' : 'clip editor'} on its own card', (tester) async {
      window(tester, const Size(1366, 768));
      final booth = _Booth()..pictureCard = picture;
      booth.core.protocolMinor = 56;
      await booth.open(tester);
      final board = find.byType(Storyboard);
      final view = tester.widget<Storyboard>(board).view;
      final other = find.descendant(of: board, matching: find.text('Lagu Pembuka')).first;
      await tester.ensureVisible(other);
      await tester.pumpAndSettle();
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(view.plan.selectedItem.value, sundayIndex('a'));
      final card = find.descendant(of: board, matching: find.text(booth.media.name)).first;
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      final point = tester.getCenter(card);
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(point, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      if (picture) {
        expect(view.cardStyle.value?.item.itemId, 'clip');
        expect(view.cardStyle.value?.media?.path, booth.media.path);
      } else {
        expect(_field('Start'), findsOneWidget);
        expect(find.text('Apply to card'), findsOneWidget);
      }
      expect(view.mediaTarget.value, isNull);
      expect(booth.edits, isEmpty);
      expect(booth.core.sent, isEmpty);
      await booth.close(tester);
    });
  }

  testWidgets('Trim on the card, preview off air, validate and save exactly once', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    await booth.open(tester);
    expect(booth.requests.last.startMs, 3250);
    await _tap(tester, 'Edit playback');
    expect(find.text('Use playback defaults'), findsOneWidget);
    if (Platform.isLinux) {
      await expectLater(find.byType(Overlay).first, matchesGoldenFile('goldens/v2_clip_1366.png'));
    }
    await tester.enterText(_field('Start'), '1:26');
    await tester.pumpAndSettle();
    expect(find.text('Set the end after the start and within the video.'), findsOneWidget);
    await tester.tap(find.text('Apply to card'));
    expect(booth.edits, isEmpty);
    await tester.enterText(_field('Start'), '0:09,125');
    await tester.enterText(_field('End'), '24.25');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(booth.requests.last.startMs, 24249);
    await _tap(tester, 'Fill');
    await _tap(tester, 'Hold last frame');
    await _tap(tester, 'Trigger next cue');
    expect(find.text('The next cue goes on air automatically'), findsOneWidget);
    await tester.enterText(_field('Audio fade (ms)'), '300');
    await tester.enterText(_field('Volume (%)'), '0');
    await tester.pumpAndSettle();
    expect(_field('Audio fade (ms)'), findsNothing);
    await _tap(tester, 'Play clip');
    final motion = booth.requests.where((r) => r.motion);
    expect(motion.first.startMs, 9125);
    expect(motion.first.endMs, 10125);
    expect(motion.length, lessThanOrEqualTo(2));
    await _tap(tester, 'Apply to card');
    expect(booth.edits, hasLength(1));
    expect(booth.saved.media.playback, MediaPlayback(
      fill: true, startMs: 9125, endMs: 24250, volumePercent: 0, audioFadeMs: 300, onEnd: MediaEnd.MEDIA_END_NEXT,
    ));
    expect(booth.saved.operatorNote, 'Putar sesudah pengumuman.');
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Review a complete trim, hold its last frame and replay without taking Live', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    booth.core.protocolMinor = 34;
    await booth.open(tester);
    await _tap(tester, 'Edit playback');
    await tester.enterText(_field('End'), '5.625');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Play clip'));
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    final motion = booth.requests.where((r) => r.motion);
    expect(motion.map((r) => r.startMs), [3250, 4250]);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(motion.map((r) => (r.startMs, r.endMs)), [(3250, 4250), (4250, 5250), (5250, 5625)]);
    expect(booth.requests.last.startMs, 5624);
    expect(find.text('Replay clip'), findsOneWidget);
    await tester.tap(find.text('Replay clip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(find.text('Resume clip'), findsOneWidget);
    expect(find.text('0:03.75 / 1:18'), findsOneWidget);
    await tester.tap(find.text('Resume clip'));
    await tester.pump();
    expect(motion.toList()[5].startMs, 3750);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    final count = motion.length;
    await tester.pump(const Duration(seconds: 4));
    expect(motion.length, count);
    expect(booth.core.sent, isEmpty);
    expect(booth.edits, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Seek without moving a cut, mark the desired scene and save both ends', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    booth.core.protocolMinor = 34;
    await booth.open(tester, lang: 'id');
    await _tap(tester, 'Atur pemutaran');
    final rect = tester.getRect(find.byKey(const ValueKey('clip-timeline')));
    Offset point(double fraction) => Offset(rect.left + 12 + (rect.width - 24) * fraction, rect.center.dy);
    await tester.tapAt(point(.25));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_field('Mulai')).controller.text, '0:03,25');
    expect(tester.widget<EditableText>(_field('Akhir')).controller.text, '0:31,5');
    await _tap(tester, 'Mulai di sini');
    // Drag the head away from the blue handle. Then drag the handle itself.
    final head = Offset(point(.25).dx, rect.top + 6);
    await tester.dragFrom(head, point(.5) - point(.25));
    await tester.pumpAndSettle();
    expect(find.text('0:39 / 1:18'), findsOneWidget);
    expect(tester.widget<EditableText>(_field('Mulai')).controller.text, '0:19,5');
    await tester.dragFrom(point(.25), point(.125) - point(.25));
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_field('Mulai')).controller.text, '0:09,75');
    await tester.dragFrom(point(.125), point(.25) - point(.125));
    await tester.pumpAndSettle();
    await tester.tapAt(point(.75));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_field('Mulai')).controller.text, '0:19,5');
    expect(tester.widget<EditableText>(_field('Akhir')).controller.text, '0:58,5');
    expect(booth.edits, isEmpty);
    await _tap(tester, 'Terapkan ke kartu');
    expect(booth.saved.media.playback.startMs, 19500);
    expect(booth.saved.media.playback.endMs, 58500);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('A short trim zooms without changing the cut, the source or Live', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..core.protocolMinor = 34;
    await booth.open(tester);
    await _tap(tester, 'Edit playback');
    expect(find.text('Zoom to selection'), findsNothing);
    final track = find.byKey(const ValueKey('clip-timeline'));
    final rect = tester.getRect(track);
    Offset point(double f) => Offset(rect.left + 12 + f * (rect.width - 24), rect.center.dy);
    String time(String name) => tester.widget<EditableText>(_field(name)).controller.text;
    await tester.enterText(_field('End'), '3.37');
    await tester.pumpAndSettle();
    await _tap(tester, 'Zoom to selection');
    expect(tester.getRect(track), rect);
    expect(time('Start'), '0:03.25');
    expect(time('End'), '3.37');
    // The 120 ms cut fits between 3.190 and 3.430 on the enlarged timeline.
    // Editing the first handle must leave the second at the same pixel.
    await tester.dragFrom(point(.25), point(.125) - point(.25));
    await tester.pumpAndSettle();
    await tester.dragFrom(point(.75), point(.875) - point(.75));
    await tester.pumpAndSettle();
    expect(time('Start'), '0:03.22');
    expect(time('End'), '0:03.4');
    await tester.tapAt(point(.5));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('0:03.312 / 1:18'), findsOneWidget);
    await _tap(tester, 'Show full timeline');
    await tester.tapAt(point(.5));
    await tester.pumpAndSettle();
    expect(find.text('0:39 / 1:18'), findsOneWidget);
    await _tap(tester, 'Zoom to selection');
    expect(find.text('0:03.22 / 1:18'), findsOneWidget);
    await tester.enterText(_field('End'), '9.1');
    await tester.pumpAndSettle();
    expect(find.text('Show full timeline'), findsNothing);
    expect(find.text('0:09.1 / 1:18'), findsOneWidget);
    expect(booth.edits, isEmpty);
    await _tap(tester, 'Apply to card');
    expect(booth.saved.media.playback.startMs, 3220);
    expect(booth.saved.media.playback.endMs, 9100);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Both trim marks stay visible with the player above Apply on a small booth screen', (tester) async {
    window(tester, const Size(800, 600));
    final booth = _Booth()..core.protocolMinor = 34;
    await booth.open(tester, lang: 'id');
    await _tap(tester, 'Atur pemutaran');
    final apply = find.widgetWithText(MpButton, 'Terapkan ke kartu');
    for (final name in ['Putar klip', 'Mulai di sini', 'Akhiri di sini']) {
      final control = find.widgetWithText(MpButton, name);
      expect(control.hitTestable(), findsOneWidget, reason: name);
      expect(tester.getBottomRight(control).dy, lessThan(tester.getTopLeft(apply).dy));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
    expect(booth.requests.firstWhere((r) => r.motion).startMs, 3250);
    expect(find.text('Jeda'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(apply, findsNothing);
    expect(booth.core.sent, isEmpty);
    expect(booth.edits, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Mark in while watching, keep watching until out and recover a failed preview', (tester) async {
    window(tester, const Size(1000, 720), text: 1.25);
    final booth = _Booth()..core.protocolMinor = 34;
    await booth.open(tester);
    await _tap(tester, 'Edit playback');
    var fail = true;
    final answer = booth.core.answer;
    booth.core.answer = (r) {
      if (r.hasMediaPoster() && r.mediaPoster.motion && fail) {
        fail = false;
        return Response();
      }
      return answer?.call(r);
    };
    await _tap(tester, 'Play clip');
    expect(find.text('Preview stopped. Try to play the clip again.'), findsOneWidget);
    await tester.tap(find.text('Play clip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyI);
    await tester.pump();
    expect(find.text('Pause'), findsOneWidget);
    expect(tester.widget<EditableText>(_field('Start')).controller.text, '0:03.75');
    await tester.pump(const Duration(seconds: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO);
    await tester.pumpAndSettle();
    expect(tester.widget<EditableText>(_field('End')).controller.text, '0:04.75');
    expect(find.text('Play clip'), findsOneWidget);
    expect(find.text('Pause'), findsNothing);
    await _tap(tester, 'Apply to card');
    expect(booth.saved.media.playback.startMs, 3750);
    expect(booth.saved.media.playback.endMs, 4750);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Muted and silent clips can save without hidden audio settings getting in the way', (tester) async {
    window(tester, const Size(1366, 768));
    final muted = _Booth();
    await muted.open(tester);
    await _tap(tester, 'Edit playback');
    await tester.enterText(_field('Audio fade (ms)'), '9999');
    await tester.pumpAndSettle();
    expect(find.text('Volume 0–150%. Fade 0–5000 ms.'), findsOneWidget);
    await tester.enterText(_field('Volume (%)'), '0');
    await tester.pumpAndSettle();
    expect(_field('Audio fade (ms)'), findsNothing);
    expect(find.text('Volume 0–150%. Fade 0–5000 ms.'), findsNothing);
    await _tap(tester, 'Apply to card');
    expect(muted.saved.media.playback.volumePercent, 0);
    expect(muted.saved.media.playback.hasAudioFadeMs(), isFalse);
    await muted.close(tester);

    final silent = _Booth(hasAudio: false);
    await silent.open(tester);
    await _tap(tester, 'Edit playback');
    expect(find.text('No audio track'), findsWidgets);
    expect(_field('Volume (%)'), findsNothing);
    expect(_field('Audio fade (ms)'), findsNothing);
    await tester.enterText(_field('Start'), '4');
    await tester.pumpAndSettle();
    await _tap(tester, 'Apply to card');
    expect(silent.saved.media.playback.startMs, 4000);
    expect(silent.saved.media.playback.volumePercent, 85);
    expect(silent.core.sent, isEmpty);
    await silent.close(tester);
  });

  testWidgets('Enlarged Indonesian draft cancels, restores focus and protects a newer edit', (tester) async {
    window(tester, const Size(1366, 768), text: 1.5);
    final booth = _Booth();
    await booth.open(tester, lang: 'id');
    await _tap(tester, 'Atur pemutaran');
    expect(tester.widget<MpButton>(find.byWidgetPredicate((w) => w is MpButton && w.label == 'Terapkan ke kartu')).onPressed, isNull);
    await _tap(tester, 'Penuhi');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, 'Lanjut menyunting');
    expect(find.text('Terapkan ke kartu'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await _tap(tester, 'Buang perubahan');
    expect(find.text('Terapkan ke kartu'), findsNothing);
    expect(booth.edits, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('Terapkan ke kartu'), findsOneWidget);
    await _tap(tester, 'Penuhi');
    final newer = booth.show.lib.value.rundown('r1')!.deepCopy()..revision = Int64(2);
    newer.segments[2].items[1].media.playback.startMs = 7200;
    booth.update(newer);
    await tester.pumpAndSettle();
    await _tap(tester, 'Terapkan ke kartu');
    expect(find.textContaining('Buka ulang kartu'), findsOneWidget);
    expect(booth.edits, isEmpty);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Browse a full video before replacing a file without sending a cue or changing the card', (tester) async {
    window(tester, const Size(1120, 700), text: 1.25);
    final booth = _Booth()..core.protocolMinor = 37;
    await booth.open(tester);
    await _tap(tester, 'Replace file');
    await _tap(tester, 'New clip');
    final button = find.byType(LibraryPreviewButton);
    expect(button.hitTestable(), findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 610));
    final timeline = find.byKey(const ValueKey('clip-timeline'));
    expect(timeline.hitTestable(), findsOneWidget);
    final track = tester.getRect(timeline);
    expect(find.text('new.mp4'), findsWidgets);
    final playback = booth.requests.where((r) => r.motion);
    expect(playback.first.startMs, 0);
    expect(playback.every((r) => r.path.endsWith('new.mp4') && r.endMs - r.startMs <= 1000), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    final monitor = tester.element(find.byWidgetPredicate(
      (w) => w is Image && w.gaplessPlayback && w.image is MemoryImage,
    ).last);
    await tester.tapAt(tester.getCenter(timeline));
    await tester.pump();
    expect(monitor.mounted, isTrue, reason: 'Keep the last frame while waiting for the seek');
    await tester.pump(const Duration(milliseconds: 220));
    expect(booth.requests.any((r) => !r.motion && (r.startMs - 39000).abs() <= 1), isTrue);
    expect(monitor.mounted, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(playback.any((r) => (r.startMs - 39100).abs() <= 1), isTrue);
    expect(monitor.mounted, isTrue);
    expect(tester.getRect(timeline), track);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(tester.getRect(timeline), track);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(playback.last.startMs, lessThanOrEqualTo(1000));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(timeline, findsNothing);
    expect(button, findsOneWidget);
    final count = playback.length;
    await tester.pump(const Duration(seconds: 2));
    expect(playback.length, count);
    await tester.ensureVisible(find.text('Poster donor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Poster donor').first, buttons: 2);
    await tester.pumpAndSettle();
    await _tap(tester, 'Preview');
    await tester.pumpAndSettle();
    expect(find.text('poster.jpg'), findsWidgets);
    expect(timeline, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(booth.edits, isEmpty);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Escape cancels replacement even after focus returns to the workspace', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..core.protocolMinor = 37;
    await booth.open(tester);
    await _tap(tester, 'Replace file');
    await _tap(tester, 'New clip');
    expect(find.byType(LibraryPreviewButton), findsOneWidget);
    final workspace = tester.widgetList<FocusScope>(find.byType(FocusScope))
        .map((scope) => scope.focusNode).whereType<FocusScopeNode>()
        .singleWhere((node) => node.debugLabel == 'show');
    workspace.requestScopeFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPreviewButton), findsNothing);
    expect(find.text('Replace file'), findsOneWidget);
    expect(booth.edits, isEmpty);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Replacing a video keeps its volume, drops both trim points and preserves the card', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    await booth.open(tester);
    await _tap(tester, 'Replace file');
    expect(find.text('Only a backdrop'), findsNothing);
    await _tap(tester, 'New clip');
    expect(find.textContaining('new video plays in full'), findsOneWidget);
    await _tap(tester, 'Replace file');
    expect(booth.saved.media.path, 'D:/Media/new.mp4');
    expect(booth.saved.media.playback.volumePercent, 85);
    expect(booth.saved.media.playback.startMs, 0);
    expect(booth.saved.media.playback.hasEndMs(), isFalse);
    expect(booth.saved.operatorNote, 'Putar sesudah pengumuman.');
    expect(booth.edits, hasLength(1));
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Pictures and slides only offer timing when the segment plays automatically', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..pictureCard = true;
    booth.core.protocolMinor = 31;
    await booth.open(tester);
    expect(find.text('Picture advance'), findsNothing);
    expect(find.text('Music on this card'), findsNothing);
    expect(find.text('Replace file'), findsOneWidget);
    final r = booth.show.lib.value.rundown('r1')!.deepCopy();
    void refresh(bool autoplay) {
      r.revision += Int64.ONE;
      r.segments[2].media = SegmentMedia(advance: autoplay, seconds: 8);
      booth.update(r.deepCopy());
    }
    r.segments[2].items[1].media.playback..onEnd = MediaEnd.MEDIA_END_NEXT..imageSeconds = 13;
    refresh(false);
    await tester.pumpAndSettle();
    expect(find.textContaining('13 s'), findsNothing);
    expect(find.text('Picture advance'), findsNothing);
    refresh(true);
    await tester.pumpAndSettle();
    expect(find.text('Picture advance'), findsOneWidget);
    expect(find.text('13 s'), findsOneWidget);
    await _tap(tester, 'Picture advance');
    expect(_field('Image duration (s)'), findsOneWidget);
    refresh(false);
    await tester.pumpAndSettle();
    expect(_field('Image duration (s)'), findsNothing);
    expect(find.text('Apply to card'), findsNothing);
    refresh(true);
    await tester.pumpAndSettle();
    await _tap(tester, 'Bacaan Alkitab');
    expect(find.text('Slide timing'), findsOneWidget);
    await _tap(tester, 'Slide timing');
    expect(find.textContaining('Music, background & countdown ·'), findsNothing);
    expect(find.text('Apply to card'), findsNothing);
    await _tap(tester, 'Use segment timing · 8 s per slide');
    await _tap(tester, 'After a set time');
    expect(find.text('Apply to card'), findsOneWidget);
    refresh(false);
    await tester.pumpAndSettle();
    expect(find.text('Slide timing'), findsNothing);
    expect(find.text('Apply to card'), findsNothing);
    expect(booth.edits, isEmpty);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Music can pause on a picture without exposing or resetting a saved interval', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..pictureCard = true
      ..segmentMedia = SegmentMedia(advance: false, musicTracks: ['music.wav']);
    booth.core.protocolMinor = 31;
    await booth.open(tester);
    final r = booth.show.lib.value.rundown('r1')!.deepCopy();
    r.revision += Int64.ONE;
    r.segments[2].items[1].media.playback..onEnd = MediaEnd.MEDIA_END_NEXT..imageSeconds = 13;
    booth.update(r);
    await tester.pumpAndSettle();
    await _tap(tester, 'Music on this card');
    expect(find.text('Picture advance'), findsNothing);
    expect(_field('Image duration (s)'), findsNothing);
    await _tap(tester, 'Follow segment music');
    await _tap(tester, 'Pause music on this card');
    await _tap(tester, 'Apply to card');
    final p = booth.saved.media.playback;
    expect(p.pauseMusic, isTrue);
    expect(p.fill, isTrue);
    expect(p.onEnd, MediaEnd.MEDIA_END_NEXT);
    expect(p.imageSeconds, 13);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Picture advance works by keyboard and Enter only saves a valid number on this card', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..pictureCard = true..segmentMedia = SegmentMedia(advance: true, seconds: 8);
    booth.core.protocolMinor = 31;
    await booth.open(tester);
    await _tap(tester, 'Picture advance');
    expect(_field('Image duration (s)'), findsNothing);
    await _tap(tester, 'Keep on screen');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final seconds = _field('Image duration (s)');
    expect(tester.widget<EditableText>(seconds).focusNode.hasFocus, isTrue);
    await tester.enterText(seconds, '0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(find.text('Enter a whole number from 1 to 86,400 seconds'), findsOneWidget);
    expect(booth.edits, isEmpty);
    await tester.enterText(seconds, '13');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(booth.edits, hasLength(1));
    expect(booth.saved.media.playback.imageSeconds, 13);
    expect(booth.saved.media.playback.fill, isTrue);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Resetting timing leaves framing intact and Escape returns to the card', (tester) async {
    window(tester, const Size(1120, 720), text: 1.35);
    final booth = _Booth()..pictureCard = true..segmentMedia = SegmentMedia(advance: true, seconds: 8);
    booth.core.protocolMinor = 31;
    await booth.open(tester, lang: 'id');
    await _tap(tester, 'Pergantian gambar');
    await _tap(tester, 'Tetap tampil');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Terapkan ke kartu'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Terapkan ke kartu'), findsNothing);
    await _tap(tester, 'Pergantian gambar');
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Pakai setelan bawaan') && w.label == null));
    await tester.pumpAndSettle();
    await _tap(tester, 'Terapkan ke kartu');
    expect(booth.saved.media.playback.fill, isTrue);
    expect(booth.saved.media.playback.onEnd, MediaEnd.MEDIA_END_INHERIT);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('A failed picture cannot replace a card until its preview opens', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..posterUnavailable = true;
    await booth.open(tester);
    await _tap(tester, 'Replace file');
    await _tap(tester, 'Poster donor');
    expect(find.text('Preview unavailable'), findsOneWidget);
    expect(find.widgetWithText(MpButton, 'Replace file'), findsNothing);
    expect(booth.edits, isEmpty);
    final attempts = booth.requests.where((r) => r.path.endsWith('poster.jpg'));
    expect(attempts, hasLength(1));
    booth.posterUnavailable = false;
    await _tap(tester, 'Retry preview');
    expect(attempts, hasLength(2), reason: 'one request serves the gallery, file details and button');
    expect(find.text('Preview unavailable'), findsNothing);
    await _tap(tester, 'Replace file');
    expect(booth.saved.media.path, 'D:/Media/poster.jpg');
    expect(booth.edits, hasLength(1));
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Replace on one card retains its note and drops the video settings', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    await booth.open(tester);
    await _tap(tester, 'Replace file');
    await _tap(tester, 'Poster donor');
    await _tap(tester, 'Replace file');
    expect(booth.saved.media.path, 'D:/Media/poster.jpg');
    expect(booth.saved.media.hasPlayback(), isFalse);
    expect(booth.saved.operatorNote, 'Putar sesudah pengumuman.');
    expect(booth.edits, hasLength(1));
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('Video end action names the playable destination and respects the segment boundary', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    booth.core.protocolMinor = 34;
    await booth.open(tester);
    await _tap(tester, 'Edit playback');
    await _tap(tester, 'Hold the last frame');
    await _tap(tester, 'Play the next card');
    expect(find.text('At the end of the video, “Bacaan Alkitab” goes on air'), findsOneWidget);
    final r = booth.show.lib.value.rundown('r1')!.deepCopy();
    final segment = r.segments[2];
    segment.items.removeRange(2, segment.items.length);
    segment.items.add(Item(id: 'note', stageNote: 'Speaker'));
    segment.media = SegmentMedia(advance: false, repeat: true);
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(find.textContaining('The last frame stays on screen.'), findsOneWidget);
    expect(find.textContaining('“Lagu Kedua” goes on air'), findsNothing);
    segment.media.advance = true;
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(find.text('At the end of the video, “Lagu Pembuka” goes on air'), findsOneWidget);
    await _tap(tester, 'Apply to card');
    expect(booth.saved.media.playback.onEnd, MediaEnd.MEDIA_END_NEXT);
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('The on-air title follows its own card and never labels the old video as a new file', (tester) async {
    window(tester, const Size(1152, 720));
    final booth = _Booth();
    booth.core.protocolMinor = 46;
    await booth.open(tester, edit: false);
    final doc = booth.show.lib.value.rundown('r1')!.deepCopy();
    final card = doc.segments[2].items[1];
    final pane = find.byType(SlidesPane);
    Future<void> saveAndRead(String expected) async {
      doc.revision += Int64.ONE;
      booth.update(doc.deepCopy());
      await tester.pumpAndSettle();
      expect(find.descendant(of: pane, matching: find.text(expected)), findsWidgets);
      final tile = find.descendant(of: pane, matching: find.byType(MpCard)).first;
      expect(tester.widget<MpCard>(tile).semanticLabel, contains(expected));
      expect(booth.show.air.value.playingMedia!.path, booth.media.path);
      expect(booth.core.sent, isEmpty);
    }
    card.planningTitle = 'Blood drive invitation';
    await saveAndRead('Blood drive invitation');
    card..planningTitle = 'Sunday poster'..media = MediaItem(name: 'Poster', path: 'D:/Media/poster.jpg', standalone: true);
    await saveAndRead(_name);
    await booth.close(tester);
  });

  testWidgets('Both media cards fit above the controls in a narrow Live window', (tester) async {
    window(tester, const Size(1120, 700));
    final booth = _Booth()..segmentMedia = SegmentMedia(advance: true, seconds: 7, repeat: true);
    booth.core.protocolMinor = 38;
    await booth.open(tester, edit: false, lang: 'id');
    final doc = booth.show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    doc.segments[2].items.insert(2, Item(id: 'poster', media: MediaItem(
      name: 'Welcome', path: 'D:/Media/welcome.jpg', standalone: true,
    )));
    booth.update(doc);
    booth.show.onTelemetry(rundownTelemetry(id: 'media-item:abc', item: 'clip', slide: 0)
      ..slides = 1..playingMedia = booth.media.deepCopy()..videoStart = 10..time = 16..videoEnd = 38.25
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'clip',
          started: 10, nextItemId: 'poster', advancing: true, media: booth.segmentMedia));
    final cards = find.descendant(of: find.byType(SlidesPane), matching: find.byType(MpCard));
    for (final text in [1.0, 1.25]) {
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await tester.pumpAndSettle();
      expect(cards, findsNWidgets(2));
      final first = tester.getRect(cards.first), second = tester.getRect(cards.last);
      expect(first.overlaps(second), isFalse);
      expect(second.bottom, lessThan(tester.getTopLeft(find.byType(ServiceStrip)).dy));
      expect(second.height, greaterThan(100));
      expect(tester.widget<MpCard>(cards.last).subtitle, 'Welcome');
    }
    expect(booth.core.sent, isEmpty);
    await booth.close(tester);
  });

  testWidgets('The Live tile takes the saved clip and the replay control stays on the confirmed file', (tester) async {
    window(tester, const Size(1024, 560));
    final booth = _Booth();
    booth.core.protocolMinor = 50;
    await booth.open(tester, edit: false);
    final r = booth.show.lib.value.rundown('r1')!.deepCopy();
    final saved = r.segments[2].items[1].media;
    saved.playback..startMs = 4000..endMs = 6500;
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(booth.core.sent, isEmpty);
    final tile = find.byWidgetPredicate((w) => w is MpCard && w.title == 'Video');
    await tester.tap(tile.first);
    await tester.pump();
    expect(booth.core.sent.single.goItemId, 'clip');
    expect(booth.core.sent.single.expected.revision, r.revision);
    await tester.pump(const Duration(seconds: 2));
    saved.path = 'D:/Media/new.mp4';
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(find.textContaining('New file · new.mp4'), findsOneWidget);
    final sameClip = rundownTelemetry(id: 'media-item:abc', item: 'clip', slide: 0)
      ..slides = 1..playingMedia = booth.media.deepCopy()..videoStart = 10..time = 16..videoEnd = 38.25;
    booth.core.hold = true;
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Replay the clip on air')));
    await tester.pump();
    expect(booth.core.sent.last.goSlide.presentationId, 'media-item:abc');
    booth.show.onTelemetry(sameClip);
    await tester.pump();
    expect(booth.show.pending.value, isNotNull, reason: 'Ignore an old frame before the reply');
    booth.core.release();
    await tester.pump();
    booth.show.onTelemetry(sameClip);
    await tester.pump(const Duration(milliseconds: 35));
    expect(booth.show.pending.value, isNull, reason: 'Same-slide replay must not lock the card for one second');
    await tester.tap(find.widgetWithText(MpButton, 'Show new file live'));
    await tester.pump();
    expect(booth.core.sent.last.goItemId, 'clip');
    expect(booth.core.sent.last.expected.revision, r.revision);
    await booth.close(tester);
  });

  testWidgets('A saved trim can go live explicitly without changing replay or taking a replacement file', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    booth.core.protocolMinor = 34;
    await booth.open(tester, edit: false);
    booth.show.onTelemetry(rundownTelemetry(id: 'media-item:abc', item: 'clip', slide: 0)
      ..slides = 1..playingMedia = booth.media.deepCopy()..videoStart = 10..time = 16..videoEnd = 38.25
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'clip', started: 10));
    final r = booth.show.lib.value.rundown('r1')!.deepCopy();
    final saved = r.segments[2].items[1].media;
    saved.playback..startMs = 4000..endMs = 6500..onEnd = MediaEnd.MEDIA_END_NEXT;
    final moved = r.deepCopy()..revision += Int64.ONE;
    moved.segments[3].items.add(moved.segments[2].items.removeAt(1));
    booth.update(moved);
    await tester.pumpAndSettle();
    expect(find.text('Show new version live'), findsNothing);
    r.revision = moved.revision;
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(find.textContaining('Saved · 0:04–0:06.5 · Play the next card'), findsOneWidget);
    expect(booth.core.sent, isEmpty);
    tester.view.physicalSize = const Size(800, 600);
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    await tester.pumpAndSettle();
    final take = find.widgetWithText(MpButton, 'Show new version live');
    expect(tester.getTopLeft(take).dy, greaterThan(tester.getBottomLeft(find.textContaining('Saved · 0:04')).dy));
    expect(tester.getSize(take).height, greaterThanOrEqualTo(40));
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Replay the clip on air')));
    await tester.pump();
    expect(booth.core.sent.single.goSlide.presentationId, 'media-item:abc');
    await tester.pump(const Duration(seconds: 2));
    await _tap(tester, 'Show new version live');
    expect(booth.core.sent.last.goItemId, 'clip');
    booth.show.onTelemetry(rundownTelemetry(id: 'media-item:new', item: 'clip', slide: 0)
      ..slides = 1..playingMedia = saved.deepCopy()..videoStart = 20..time = 21.26..videoEnd = 22.5);
    await tester.pumpAndSettle();
    expect(find.text('Show new version live'), findsNothing);
    expect(find.text('0:02.5'), findsOneWidget);
    expect(find.text('0:01.2'), findsOneWidget);
    saved.path = 'D:/Media/new.mp4';
    r.revision += Int64.ONE;
    booth.update(r.deepCopy());
    await tester.pumpAndSettle();
    expect(find.text('Show new version live'), findsNothing);
    expect(find.textContaining('Replay uses the current clip.'), findsOneWidget);
    expect(booth.core.sent, hasLength(2));
    await booth.close(tester);
  });

  testWidgets('A paused picture shows time left and a saved interval can be taken without a clip replay', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth()..pictureCard = true..segmentMedia = SegmentMedia(advance: true, seconds: 4);
    booth.core.protocolMinor = 36;
    await booth.open(tester, edit: false);
    final playing = booth.media.deepCopy()..playback = MediaPlayback(onEnd: MediaEnd.MEDIA_END_NEXT, imageSeconds: 4);
    final current = rundownTelemetry(id: 'media-item:abc', item: 'clip', slide: 0)
      ..slides = 1..playingMedia = playing
      ..segment = SegmentState(rundownId: 'r1', segmentId: 'g3', itemId: 'clip', started: 12,
        paused: true, secondsLeft: 3, advancing: true, media: booth.segmentMedia);
    booth.show.onTelemetry(current);
    final r = booth.show.lib.value.rundown('r1')!.deepCopy()..revision += Int64.ONE;
    final saved = r.segments[2].items[1].media..playback = (playing.playback.deepCopy()..imageSeconds = 7);
    booth.update(r);
    await tester.pumpAndSettle();
    expect(find.text('3 s left'), findsOneWidget);
    expect(find.text('Saved · Advance after 7 s'), findsOneWidget);
    expect(find.text('Restart card'), findsNothing);
    expect(booth.core.sent, isEmpty);
    await _tap(tester, 'Show new version live');
    expect(booth.core.sent.single.goItemId, 'clip');
    booth.show.onTelemetry(current.deepCopy()..playingMedia = saved.deepCopy()..segment.secondsLeft = 7);
    await tester.pumpAndSettle();
    expect(find.text('Show new version live'), findsNothing);
    expect(find.text('7 s left'), findsOneWidget);
    await booth.close(tester);
  });

  testWidgets('Live restarts the on-air clip and Space follows the rundown', (tester) async {
    window(tester, const Size(1366, 768));
    final booth = _Booth();
    await booth.open(tester, edit: false);
    expect(find.text('0:06'), findsOneWidget);
    expect(find.text('0:28.25'), findsOneWidget);
    expect(booth.show.next!.item, booth.show.liveItem! + 1);
    await tester.tap(find.byWidgetPredicate((w) => w is MpButton && tipNamed(w.tooltip, 'Restart video')));
    await tester.pump();
    expect(booth.core.sent.single.goSlide.presentationId, 'media-item:abc');
    expect(booth.show.next!.item, booth.show.liveItem! + 1);
    await booth.close(tester);
  });
}
