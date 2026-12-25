// Segment music: a YouTube playlist link becomes tracks with their titles, then shuffle and a
// crossfade are saved with the segment. The booth lists the link; nothing is downloaded.
import 'package:fixnum/fixnum.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' hide Align;
import 'package:mypresenter_ui/design/widgets.dart' show MpButton, MpSwitch, MpTextField;
import 'package:mypresenter_ui/edit/segment_media.dart' show SegmentEditor, isMusicLink;
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/plan/check.dart' show findingText;
import 'package:mypresenter_ui/plan/plan.dart' show Finding;
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

const _list = 'https://music.youtube.com/playlist?list=PLx';
final _songs = [
  for (final (id, title) in [('aaaaaaaaaaa', 'Bapa Engkau sungguh baik'), ('bbbbbbbbbbb', 'Kasih-Mu temukanku'),
      ('ccccccccccc', 'Hidup ini adalah kesempatan'), ('ddddddddddd', 'Dalam Yesus'), ('eeeeeeeeeee', 'Kau setia'),
      ('fffffffffff', 'Semua baik'), ('ggggggggggg', 'Bersyukur'), ('hhhhhhhhhhh', 'Hari ini'),
      ('iiiiiiiiiii', 'Tuhan baik'), ('jjjjjjjjjjj', 'Sungguh indah'), ('kkkkkkkkkkk', 'Hanya Engkau')])
    MusicLinkTrack(url: 'https://www.youtube.com/watch?v=$id', title: title, seconds: 240),
];

const _other = 'https://youtu.be/lllllllllll';
final _song = MusicLinkTrack(url: 'https://www.youtube.com/watch?v=lllllllllll', title: 'Tenang', seconds: 200);

/// The operator's trip: paste a playlist link, shuffle, set the crossfade, save; later another link
/// replaces the whole list. Returns what the booth got.
Future<List<Request>> segmentMusic(WidgetTester t, FakeCore core, List<Request> requests) async {
  window(t, const Size(1366, 768));
  core.protocolMinor = 76;
  final show = ShowController(core)
    ..onSnapshot(sundayRundownSnapshot())
    ..onTelemetry(rundownTelemetry());
  core.answer = (r) {
    if (r.hasInspectMusicLink()) {
      return r.inspectMusicLink.url == _list ? Response(musicLink: MusicLink(tracks: _songs))
          : r.inspectMusicLink.url == _other ? Response(musicLink: MusicLink(tracks: [_song])) : null;
    }
    if (r.hasListMedia()) return Response(mediaShelf: MediaShelf());
    if (!r.hasEditRundown()) return null;
    final next = r.editRundown.replace.deepCopy()..revision = r.editRundown.baseRevision + Int64.ONE;
    show.onEvent(Event(rundownChanged: RundownChanged(id: next.id, revision: next.revision, rundown: next)));
    return Response(done: Done(id: next.id, revision: next.revision));
  };
  await t.pumpWidget(app(show));
  await t.pumpAndSettle();
  await t.sendKeyEvent(LogicalKeyboardKey.f12);
  await t.pumpAndSettle();
  await editBoard(t, pictures: false);
  requests.clear();
  Finder button(String label) => find.byWidgetPredicate((w) => w is MpButton && (w.label == label || tipNamed(w.tooltip, label)));
  Finder toggle(String label) => find.byWidgetPredicate((w) => w is MpSwitch && w.label == label);
  Finder field(String name) => find.byWidgetPredicate((w) => w is MpTextField && w.name == name);
  Future<void> tap(Finder f) async {
    await t.ensureVisible(f.first);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }
  Future<void> type(String name, String text, {bool submit = true}) async {
    await tap(field(name));
    await t.enterText(field(name), text);
    if (submit) await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
  }

  Future<void> openMedia() async {
    final media = find.byWidgetPredicate((w) => w is MpButton && w.semanticLabel == 'Music, background & countdown, Firman');
    await t.ensureVisible(media);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: t.getCenter(media));
    await t.pumpAndSettle();
    await tap(media.hitTestable());
    await mouse.removePointer();
  }

  await openMedia();
  expect(find.byType(SegmentEditor), findsOneWidget);
  await tap(find.descendant(of: find.byType(SegmentEditor), matching: find.text('Background music')));
  await tap(toggle('Play segment music'));
  await type('YouTube link', 'https://example.com/song.mp3');
  expect(find.text('Paste a link from youtube.com, music.youtube.com or youtu.be.'), findsOneWidget);
  expect(requests.where((r) => r.hasInspectMusicLink()), isEmpty);
  await type('YouTube link', _list);
  expect(find.text('11 tracks added'), findsOneWidget);
  expect(find.text('Bapa Engkau sungguh baik'), findsOneWidget);
  expect(find.text('Hanya Engkau'), findsNothing, reason: 'a long list shows its start');
  await tap(button('Show all 11 tracks'));
  expect(find.text('Hanya Engkau'), findsOneWidget);
  await type('YouTube link', _list);
  expect(find.text('The list already has every track from this link'), findsOneWidget);
  await tap(button('Actions for Hanya Engkau'));
  await tap(find.text('Remove Hanya Engkau'));
  await tap(toggle('Shuffle the tracks'));
  await type('Crossfade between tracks (seconds)', '25');
  expect(find.text('Enter a crossfade from 0 to 20 seconds.'), findsWidgets);
  await type('Crossfade between tracks (seconds)', '5');
  await tap(button('Save segment'));
  final saved = requests.lastWhere((r) => r.hasEditRundown()).editRundown.replace.segments
      .firstWhere((s) => s.name == 'Firman').media;
  expect(saved.musicTracks, _songs.take(10).map((s) => s.url));
  expect(saved.musicTitles.length, 10, reason: 'the removed track takes its title along');
  expect(saved.musicTitles[_songs.first.url], 'Bapa Engkau sungguh baik');
  expect((saved.musicShuffle, saved.musicCrossfadeMs), (true, 5000));

  // Reopened, the saved list shows titles and the saved settings.
  await openMedia();
  await tap(find.descendant(of: find.byType(SegmentEditor), matching: find.text('Background music')));
  expect(find.text('Kasih-Mu temukanku'), findsOneWidget);
  expect(t.widget<MpSwitch>(toggle('Shuffle the tracks')).value, isTrue);
  expect(t.widget<MpTextField>(field('Crossfade between tracks (seconds)')).controller.text, '5');

  // Another link: one press empties the list, and the next paste already goes to the link field.
  await tap(button('Remove all tracks'));
  expect(find.text('Kasih-Mu temukanku'), findsNothing);
  expect(find.text('10 tracks removed'), findsOneWidget);
  expect(t.widget<MpTextField>(field('YouTube link')).focusNode.hasFocus, isTrue);
  final undo = find.descendant(of: find.byType(SegmentEditor), matching: button('Undo'));
  await tap(undo);
  expect(find.text('Kasih-Mu temukanku'), findsOneWidget);
  await tap(button('Remove all tracks'));
  await type('YouTube link', _other);
  expect(undo, findsNothing, reason: 'the new list took the place of the old one');
  await tap(button('Save segment'));
  final replaced = requests.lastWhere((r) => r.hasEditRundown()).editRundown.replace.segments
      .firstWhere((s) => s.name == 'Firman').media;
  expect(replaced.musicTracks, [_song.url]);
  expect(replaced.musicTitles, {_song.url: 'Tenang'});
  expect((replaced.musicShuffle, replaced.musicCrossfadeMs), (true, 5000), reason: 'only the list changes');
  await t.pumpAndSettle();
  expect(core.sent, isEmpty, reason: 'editing never touches Live');
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 10));
  return requests;
}

class _Recorder extends FakeCore {
  final requests = <Request>[];

  @override
  Future<Response> request(Request r, {Duration timeout = const Duration(seconds: 5)}) {
    requests.add(r.deepCopy());
    return super.request(r, timeout: timeout);
  }
}

void main() {
  test('Only YouTube links count as music links', () {
    expect(['https://www.youtube.com/watch?v=x', 'https://youtu.be/x', 'https://music.youtube.com/playlist?list=y']
        .every(isMusicLink), isTrue);
    expect(['http://youtu.be/x', 'https://youtube.com.evil.example/x', 'https://u@youtube.com/x', 'youtu.be/x']
        .any(isMusicLink), isFalse);
  });

  test('Readiness counts the songs still downloading and names one that failed', () async {
    final coming = Finding.fromCore(CheckFinding(kind: CheckKind.CHECK_KIND_MUSIC_DOWNLOADING, item: 1, segmentId: 'firman',
      text: 'https://www.youtube.com/watch?v=aaaaaaaaaaa', value: 3, limit: 17))!;
    final failed = Finding.fromCore(CheckFinding(kind: CheckKind.CHECK_KIND_MUSIC_FAILED, item: 1, segmentId: 'firman',
      text: 'Seasons (Live)'))!;
    // The other songs still play and the booth tries again: a song to review, not a card to fix.
    expect((coming.fails, failed.fails), (false, false));
    final en = await S.delegate.load(const Locale('en'));
    final id = await S.delegate.load(const Locale('id'));
    expect(findingText(en, coming), 'Music, background & countdown · YouTube songs are downloading · 3 of 17 ready');
    expect(findingText(id, failed), 'Musik, latar & hitung mundur · Lagu tidak dapat diunduh · Seasons (Live). Booth mencoba lagi.');
  });

  testWidgets('A YouTube playlist becomes shuffled segment music with a crossfade', (tester) async {
    final core = _Recorder();
    await segmentMusic(tester, core, core.requests);
  });
}
