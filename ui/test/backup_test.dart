import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/pb/api.pb.dart' show BackupProgress, HealthFinding, HealthLevel, Response, StudioSettings, UpdateSettings, UpdateState;
import 'package:mypresenter_ui/design/widgets.dart';
import 'package:mypresenter_ui/health/gauge.dart';
import 'package:mypresenter_ui/health/panel.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/backup.dart';
import 'package:mypresenter_ui/settings/backup.dart';
import 'package:mypresenter_ui/settings/fields.dart' show ChoiceMenu;

import 'health_test.dart' show level;
import 'settings_test.dart' show ctrl, setupLoaded, tapIn;
import 'support.dart';

class _Port implements BackupPort {
  final files = <String, String>{
    'heartbeat': 'on',
    'machine': 'MYMACHINE123',
    'booth': 'MYBOOTH123',
    'code': '1234567890ABCDEF12345678',
  };
  @override
  String? read(String name) => files[name];
  @override
  void write(String name, String? value) {
    if (value == null) {
      files.remove(name);
    } else {
      files[name] = value;
    }
  }

  String? picked = r'E:\Services';
  @override
  String? folder(String title) => picked;
}

void main() {
  setUpAll(loadFonts);
  late _Port port;
  setUp(() {
    port = _Port();
    backupPort = port;
  });
  tearDown(() => backupPort = null);

  Future<void> tap(WidgetTester tester, String label) async {
    await tapIn(tester, label);
    await tester.pumpAndSettle();
  }

  testWidgets('Start empty is visible and stays in place on a short first-run window', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.settings.operator.language = 'id';
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    final empty = find.text('Mulai kosong').hitTestable();
    final before = tester.getRect(empty);
    await tester.tap(empty);
    await tester.pumpAndSettle();
    expect(tester.getRect(empty), before);
    expect(find.text('Lanjut: Output').hitTestable(), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Choose a protected ProPresenter folder explicitly on first run', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.clearPropresenter();
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    port.picked = null;
    await tap(tester, 'Import from ProPresenter');
    expect(find.text('Next: Outputs'), findsOneWidget);
    expect(core.requests.any((r) => r.hasImportPropresenter()), isFalse);
    port.picked = '/Volumes/Media/ProPresenter';
    await tap(tester, 'Import from ProPresenter');
    expect(find.text(port.picked!), findsOneWidget);
    for (final label in ['Next: Audio', 'Save and import']) {
      await tap(tester, label);
    }
    expect(core.requests.singleWhere((r) => r.hasImportPropresenter()).importPropresenter.folder, port.picked);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Replacing a library from a chosen folder needs a second confirmation', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, core) = await setupLoaded(tester);
    core.info.clearPropresenter();
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    await tap(tester, 'Import and backups');
    await tap(tester, 'Import from ProPresenter');
    expect(find.textContaining(port.picked!), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(core.requests.any((r) => r.hasImportPropresenter()), isFalse);
    await tap(tester, 'Import from ProPresenter');
    await tester.tap(find.text('Import from ProPresenter').last);
    await tester.pumpAndSettle();
    expect(core.requests.singleWhere((r) => r.hasImportPropresenter()).importPropresenter.folder, port.picked);
    await tester.pumpWidget(const SizedBox());
  });

  for (final lang in ['en', 'id']) {
    testWidgets('Readiness opens only the failed backup controls ($lang)', (tester) async {
      window(tester, lang == 'id' ? const Size(1920, 1032) : const Size(1093, 566));
      final (show, core) = await setupLoaded(tester);
      core.info.settings.operator.language = lang;
      final s = await S.delegate.load(Locale(lang));
      final report = level(HealthLevel.HEALTH_LEVEL_WARNING, 90)
        ..findings.add(HealthFinding(id: 'library_backup_failed'))
        ..backup = BackupProgress(mode: 'event', state: 'error');
      core.answer = (r) => r.hasGetHealth() ? Response(health: report) : null;
      port.files['progress.json'] = '{"mode":"event","state":"error"}';
      await tester.pumpWidget(app(show, locale: Locale(lang)));
      await tester.pumpAndSettle();
      for (final folder in [true, false]) {
        await tester.tap(find.byType(HealthGauge));
        await tester.pumpAndSettle();
        final link = find.text(folder ? s.healthBackupFolder : s.healthBackupSync);
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        if (folder) {
          await tester.tap(link);
        } else {
          Focus.of(tester.element(link)).requestFocus();
          await tester.pump();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        }
        await tester.pumpAndSettle();
        expect(find.byType(HealthPanel), findsNothing);
        expect(find.text(s.setBackupFolder).hitTestable(), folder ? findsOneWidget : findsNothing);
        expect(find.text(s.moveSyncNow), folder ? findsNothing : findsOneWidget);
        expect(find.textContaining(s.moveSyncError), folder ? findsNothing : findsOneWidget);
        expect(find.text(port.files['code']!), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(BoothTransfer), findsNothing);
      }
      expect(port.files['command.json'], isNull);
      expect(core.requests.any((r) => r.hasSetSettings() || r.hasRestoreBackup()), isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('New installation offers all restore sources and verifies before activation ($lang)', (tester) async {
      window(tester, lang == 'en' ? const Size(1366, 768) : const Size(1093, 680), text: lang == 'en' ? 1 : 1.4);
      final (show, core) = await setupLoaded(tester, firstRun: true);
      core.info.settings.operator.language = lang;
      await tester.pumpWidget(app(show, locale: Locale(lang)));
      await tester.pumpAndSettle();
      final s = S.of(
        tester.element(find.text(lang == 'en' ? 'Welcome to myPresenter' : 'Selamat datang di myPresenter').first),
      );
      await tap(tester, s.moveStart);
      expect(find.bySemanticsLabel(RegExp(s.moveLan)), findsWidgets);
      for (final item in [s.moveLan, s.moveCloud, s.moveLocal, s.moveRoutine]) {
        await tap(tester, item);
        expect(
          find.widgetWithText(MpButton, s.moveAccept).evaluate().single.widget,
          isA<MpButton>().having((b) => b.onPressed, 'disabled', isNull),
        );
        if (item == s.moveLocal) {
          await tap(tester, s.moveBrowse);
          expect(find.text(r'E:\Services'), findsOneWidget);
        }
        if (item == s.moveRoutine) break;
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
      await tester.enterText(
        find.descendant(of: find.byType(BoothTransfer), matching: find.byType(EditableText)),
        'TESTCODE',
      );
      await tester.pump();
      await tap(tester, s.moveAccept);
      expect(jsonDecode(port.files.remove('command.json')!), {'mode': 'event', 'receive': true, 'value': 'TESTCODE'});
      port.files['progress.json'] = '{"state":"downloading","mode":"event","done":"1250000","total":"5000000","speed":"625000","rundown":"Christmas service"}';
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('625.0 KB/s'), findsOneWidget);
      port.files['progress.json'] = '{"state":"retrying","mode":"event","done":"1250000","total":"5000000"}';
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining(s.moveRetrying), findsOneWidget);
      expect(find.textContaining('25% · '), findsOneWidget);
      expect(find.textContaining('KB/s'), findsNothing);
      expect(find.widgetWithText(MpButton, s.editCancel), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      port.files['progress.json'] = '{"state":"ready","mode":"event"}';
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(s.moveInstalled), findsOneWidget);
      expect(core.requests.where((r) => r.hasSetSettings()), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('A new PC keeps the full cloud deadline and verified bytes in view during a retry', (tester) async {
    window(tester, const Size(1093, 680), text: 1.4);
    final (show, core) = await setupLoaded(tester, firstRun: true);
    core.info.settings.operator.language = 'id';
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    final s = S.of(tester.element(find.text('Selamat datang di myPresenter').first));
    await tap(tester, s.moveStart);
    await tap(tester, s.moveCloud);
    await tester.enterText(
      find.descendant(of: find.byType(BoothTransfer), matching: find.byType(EditableText)),
      'TEST',
    );
    await tester.pump();
    await tap(tester, s.moveAccept);
    expect(jsonDecode(port.files.remove('command.json')!), {'mode': 'move', 'receive': true, 'value': 'TEST'});
    final expires = DateTime.now().add(const Duration(hours: 4)).millisecondsSinceEpoch ~/ 1000;
    port.files['progress.json'] =
        '{"state":"retrying","mode":"move","expires":"$expires","done":"75000000000","total":"300000000000"}';
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining(s.moveExpires).hitTestable(), findsOneWidget);
    expect(find.textContaining('25% · 75.00 GB / 300.00 GB').hitTestable(), findsOneWidget);
    await tap(tester, s.editCancel);
    expect(port.files.containsKey('cancel'), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('On a short window all pages and the expanded backup fields are in reach during a transfer', (tester) async {
    window(tester, const Size(1024, 560));
    final (show, core) = await setupLoaded(tester);
    core.protocolMinor = 77;
    core.info.settings.operator.language = 'id';
    core.info.settings.update = UpdateSettings();
    core.info.settings.studio = StudioSettings();
    core.info.update = UpdateState(version: '0.4.14');
    port.files['progress.json'] = '{"state":"uploading","mode":"event","rundown":"Ibadah Minggu","done":"4000000","total":"10000000","speed":"1000000"}';
    await tester.pumpWidget(app(show, locale: const Locale('id')));
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    expect(find.text('Pembaruan').hitTestable(), findsOneWidget);
    await tap(tester, 'Impor dan cadangan');
    await tap(tester, 'Pengaturan cadangan');
    expect(find.text('Cadangan yang disimpan').hitTestable(), findsOneWidget);
    await tap(tester, 'Pengaturan cadangan');
    expect(find.text('Cadangan yang disimpan'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Backup shows the automatic service as text until there is a choice or a saved service to clear', (tester) async {
    window(tester, const Size(1920, 1032));
    final (show, _) = await setupLoaded(tester);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    await tap(tester, 'Import and backups');
    await tap(tester, 'Backup settings and recovery code');
    const automatic = 'Automatic · Next service';
    final menu = find.widgetWithText(ChoiceMenu<String>, automatic);
    expect(find.text(automatic), findsOneWidget);
    expect(menu, findsNothing);
    expect(port.files.containsKey('selected'), isFalse);
    port.files['selected'] = 'old';
    await tester.pump(const Duration(seconds: 1));
    expect(menu, findsOneWidget);
    expect(port.files['selected'], 'old');
    await tap(tester, automatic);
    await tester.tap(find.text(automatic).last);
    await tester.pumpAndSettle();
    expect(port.files.containsKey('selected'), isFalse);
    expect(menu, findsNothing);
    show.onSnapshot(sundayRundownSnapshot());
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('The old PC offers three complete transfers and hides the code by default', (tester) async {
    window(tester, const Size(1366, 768));
    final (show, _) = await setupLoaded(tester);
    port.files['progress.json'] = '{"state":"uploading","mode":"event","rundown":"Ibadah Minggu","done":"4000000","total":"10000000","speed":"1000000"}';
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.comma);
    await tester.pumpAndSettle();
    await tap(tester, 'Import and backups');
    await tap(tester, 'Backup settings and recovery code');
    expect(find.textContaining('40%'), findsOneWidget);
    expect(find.text(port.files['code']!), findsNothing);
    await tap(tester, 'Show');
    expect(find.text(port.files['code']!), findsOneWidget);
    port.files['progress.json'] = '{"state":"synced","mode":"event"}';
    await tester.pump(const Duration(seconds: 1));
    await tap(tester, 'Move to a new computer');
    expect(find.text('Routine cloud backup'), findsNothing);
    expect(find.text('Cloud for 6 hours'), findsOneWidget);
    expect(find.text('Local folder or external drive'), findsOneWidget);
    await tap(tester, 'Cloud for 6 hours');
    await tap(tester, 'Start transfer');
    expect(jsonDecode(port.files.remove('command.json')!)['mode'], 'move');
    port.files['progress.json'] = '{"state":"retrying","mode":"move","done":"75000000000","total":"300000000000"}';
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('25% · 75.00 GB / 300.00 GB'), findsOneWidget);
    port.files['progress.json'] = '{"state":"cloudFull","mode":"move"}';
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Insufficient cloud storage'), findsOneWidget);
    expect(find.textContaining('Insufficient cloud storage').hitTestable(), findsOneWidget);
    port.files['progress.json'] = '{"state":"diskFull","mode":"move"}';
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Free space on the destination drive'), findsOneWidget);
    await tap(tester, 'Back');
    await tap(tester, 'Direct transfer over LAN');
    await tap(tester, 'Start transfer');
    expect(jsonDecode(port.files.remove('command.json')!), {'mode': 'lan', 'receive': false, 'value': ''});
    port.files['pair'] = '192.168.1.2:57232 ABCD-ABCD-ABCD-ABCD-ABCD';
    port.files['progress.json'] = '{"state":"pairing","mode":"lan"}';
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(port.files['pair']!), findsOneWidget);
    await tap(tester, 'Cancel');
    expect(port.files.containsKey('cancel'), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Restored library is kept until displays and audio are reviewed', (tester) async {
    window(tester, const Size(1366, 768));
    port.files['review'] = '';
    final (show, core) = await setupLoaded(tester, firstRun: true);
    await tester.pumpWidget(app(show));
    await tester.pumpAndSettle();
    expect(find.textContaining('Library restored.'), findsOneWidget);
    expect(find.text('Start empty'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    for (final label in ['Next: Outputs', 'Next: Audio', 'Save settings']) {
      await tap(tester, label);
    }
    expect(core.info.settings.firstRun, isFalse);
    expect(core.requests.where((r) => r.hasImportPropresenter()), isEmpty);
    await tester.pumpWidget(const SizedBox());
  });
}
