import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/api/client.dart' show CoreError, Link;
import 'package:mypresenter_ui/api/pb/api.pb.dart';
import 'package:mypresenter_ui/edit/storyboard.dart';
import 'package:mypresenter_ui/l10n/strings.dart';
import 'package:mypresenter_ui/platform/web_attachment.dart';
import 'package:mypresenter_ui/state/show.dart';

import 'support.dart';

const destination = (planId: 'r1', segmentId: 'g4', name: 'Firman', kind: AddTextKind.song);
const receipt = (status: 201, id: 'pdf', version: 'proof');
DeckFile deck({String name = 'Service.pdf', int size = 3500, Future<DeckReceipt>? wait}) => (
  name: name, size: size,
  send: (doc, item, progress) async {
    expectSync(doc, destination.planId);
    expectSync(item, startsWith('upload-'));
    progress(42);
    progress(100);
    return wait == null ? receipt : await wait;
  },
  stage: (progress) async => throw StateError('A card upload never goes to the library'),
);

class _Transfer {
  _Transfer(this.show, this.core) {
    view = EditView(show)..show_(EditKind.rundown, id: 'r1')..addTo('g4');
    view.plan.library.value = 'PPT';
    core.answer = (request) {
      if (request.hasEditRundown()) {
        final doc = request.editRundown.replace.deepCopy()..revision = Int64(2 + edits++);
        for (final card in doc.segments[3].items) {
          card.level = ItemLevel.ITEM_LEVEL_RUNDOWN;
        }
        show.onEvent(Event(rundownChanged: RundownChanged(id: doc.id, revision: doc.revision, rundown: doc)));
        return Response(done: Done(id: doc.id, revision: doc.revision));
      }
      if (request.hasListPlanAttachments()) {
        final card = request.listPlanAttachments;
        return Response(planAttachments: PlanAttachmentList(files: [
          PlanAttachment(id: 'pdf', version: version, name: 'Service.pdf', mime: 'application/pdf', itemId: card.itemId),
        ]));
      }
      if (request.hasImportPlanAttachment()) {
        final body = request.importPlanAttachment;
        expectSync(body.card.itemId, segment.items.single.id);
        expectSync(body.version, version);
        imports++;
        return Response(deckImported: DeckImported(presentationId: 'plan-deck-pdf-$version', slides: 8));
      }
      return null;
    };
  }

  final ShowController show;
  final FakeCore core;
  late final EditView view;
  String version = 'proof';
  int edits = 0, imports = 0;
  Segment get segment => show.lib.value.rundown('r1')!.segments[3];

  static Future<_Transfer> open(WidgetTester tester) async {
    final (show, core) = await loadedRundown(tester, fake: FakeCore()..protocolMinor = 33);
    show.onTelemetry(rundownTelemetry(slide: 2));
    return _Transfer(show, core);
  }

  Future<void> done(WidgetTester tester) async {
    expect(core.sent, isEmpty);
    expect(show.air.value.slide, 2);
    view.dispose();
    await tester.pump(const Duration(seconds: 10));
  }
}

void main() {
  late S labels;
  setUpAll(() async { labels = await S.delegate.load(const Locale('en')); });

  testWidgets('Add presentation stays in its original segment while the operator switches tasks', (tester) async {
    final x = await _Transfer.open(tester);
    final tx = x.view.deckTransfer;
    final events = <String?>[];
    tx.addListener(() => events.add(tx.progress));
    final response = Completer<DeckReceipt>();
    final operation = tx.upload(destination, deck(wait: response.future), labels);
    await tester.pump();
    expect(x.segment.items.single.placeholder, 'Service');
    expect(tx.busy, isTrue);
    expect(x.view.plan.coverage.waiting, isEmpty);
    await tx.upload(destination, deck(), labels);
    expect(x.edits, 1);
    x.view.addTo('g3');
    x.core.link.value = Link.slow;
    response.complete(receipt);
    await operation;
    expect(tx.error, isNull);
    expect(events, containsAllInOrder([labels.deckSending(42), labels.deckScanning, labels.deckArriving, labels.deckPreparing]));
    expect(x.segment.items.single.presentation.presentationId, 'plan-deck-pdf-proof');
    expect(x.imports, 1);
    expect(x.view.target.value, 'g3');
    expect(x.view.library.value, isTrue);
    await x.done(tester);
  });

  testWidgets('A picture from the Web becomes a Media card in its segment', (tester) async {
    final x = await _Transfer.open(tester);
    final answer = x.core.answer!;
    x.core.answer = (request) {
      if (request.hasListPlanAttachments()) {
        return Response(planAttachments: PlanAttachmentList(files: [PlanAttachment(id: 'png', version: 'proof',
          name: 'Poster.png', mime: 'image/png', itemId: request.listPlanAttachments.itemId)]));
      }
      if (request.hasImportPlanAttachment()) {
        expectSync(request.importPlanAttachment.card.itemId, x.segment.items.single.id);
        return Response(done: Done(id: '/booth/media/Poster.png'));
      }
      return answer(request);
    };
    final tx = x.view.deckTransfer;
    await tx.upload(destination, deck(name: 'Poster.gif'), labels, media: true);
    expect((tx.error, x.edits), (labels.driveMediaLimit, 0));
    await tx.upload(destination, deck(name: 'Poster.png', size: 30 * 1024 * 1024), labels, media: true);
    expect((tx.error, x.edits), (labels.driveMediaLimit, 0), reason: 'a picture is limited to 24 MB');
    await tx.upload(destination, deck(name: 'Poster.png', wait: Future.value((status: 201, id: 'png', version: 'proof'))),
        labels, media: true);
    expect(tx.error, isNull);
    final card = x.segment.items.single;
    expect((card.libraryCategory, card.media.path, card.media.name), ('Media', '/booth/media/Poster.png', 'Poster'));
    await x.done(tester);
  });

  testWidgets('Reviewing a revised Web upload keeps the card intact until approval', (tester) async {
    final x = await _Transfer.open(tester);
    x.core.protocolMinor = 49;
    final tx = x.view.deckTransfer;
    await tx.upload(destination, deck(), labels);
    final original = x.segment.items.single.deepCopy();
    final edits = x.edits;
    x.version = 'revision';
    DeckImported? result;
    await tx.upload(destination, deck(wait: Future.value((status: 201, id: 'pdf', version: 'revision'))),
        labels, review: original, onPreview: (v) => result = v);
    expect(tx.error, isNull);
    expect(result?.presentationId, 'plan-deck-pdf-revision');
    expect(x.segment.items.single, original);
    expect(x.edits, edits);
    await x.done(tester);
  });

  testWidgets('PDFium failure at the booth keeps the uploaded file and explains recovery', (tester) async {
    final x = await _Transfer.open(tester);
    final previous = x.core.answer;
    x.core.answer = (request) {
      if (request.hasImportPlanAttachment()) {
        throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'PDF import needs pdfium (pdfium.dll next to myPresenter)');
      }
      return previous?.call(request);
    };
    await x.view.deckTransfer.upload(destination, deck(), labels);
    expect(x.view.deckTransfer.error, labels.planPdfUnavailable);
    expect(x.segment.items.single.placeholder, 'Service');
    await x.done(tester);
  });

  testWidgets('An unreadable PDF opens its reservation. Retry keeps one card, title and PIC note', (tester) async {
    final x = await _Transfer.open(tester);
    final tx = x.view.deckTransfer;
    final answer = x.core.answer!;
    x.core.answer = (request) {
      if (request.hasImportPlanAttachment()) {
        throw CoreError(ErrorCode.ERROR_CODE_REJECTED, 'not a readable PDF: PdfiumLibraryInternalError(FormatError)');
      }
      return answer(request);
    };
    await tx.upload(destination, deck(), labels);
    expect(tx.error, labels.planPdfUnreadable);
    expect(x.view.materials.unreadable(PlanAttachment(id: 'pdf', version: 'proof')), isTrue);
    expect(x.view.materials.unreadable(PlanAttachment(id: 'pdf', version: 'corrected')), isFalse);
    final held = x.segment.items.single;
    expect(x.view.library.value, isFalse);
    expect(x.view.locationFor(x.view.plan.selectedItem.value!, '')?.itemId, held.id);
    final updated = x.show.lib.value.rundown('r1')!.deepCopy();
    updated.segments[3].items.single.operatorNote = 'After the prayer';
    await x.show.editRundown(updated);
    x.core.answer = answer;
    await tx.upload(destination, deck(wait: Future.value((status: 415, id: null, version: null))), labels, retry: held);
    expect(x.segment.items.single.id, held.id);
    x.version = 'corrected';
    await tx.upload(destination, deck(name: 'Fixed.pdf',
        wait: Future.value((status: 201, id: 'pdf', version: 'corrected'))), labels, retry: held);
    expect(tx.error, isNull);
    expect(x.segment.items.single.id, held.id);
    expect(x.segment.items.single.operatorNote, 'After the prayer');
    expect(x.segment.items.single.planningTitle, 'Service');
    expect(x.segment.items.single.presentation.presentationId, 'plan-deck-pdf-corrected');
    expect(x.imports, 1);
    await tx.upload(destination, deck(), labels, retry: held);
    expect(tx.error, labels.planAttachmentCardChanged);
    expect(x.imports, 1);
    await x.done(tester);
  });

  testWidgets('Invalid, rejected and oversized decks leave no empty card', (tester) async {
    final x = await _Transfer.open(tester);
    final tx = x.view.deckTransfer;
    await tx.upload(destination, deck(name: 'file.ppt'), labels);
    await tx.upload(destination, deck(size: 65 * 1024 * 1024), labels);
    expect(x.edits, 0);
    await tx.upload(destination, deck(wait: Future.value((status: 415, id: null, version: null))), labels);
    expect(tx.error, labels.deckInvalid);
    expect(x.segment.items, isEmpty);
    expect(x.imports, 0);
    await x.done(tester);
  });

  testWidgets('A corrected or removed card is never overwritten by a delayed transfer', (tester) async {
    final x = await _Transfer.open(tester);
    final response = Completer<DeckReceipt>();
    final operation = x.view.deckTransfer.upload(destination, deck(wait: response.future), labels);
    await tester.pump();
    final updated = x.show.lib.value.rundown('r1')!.deepCopy();
    updated.segments[3].items.single.placeholder = 'New instructions';
    await x.show.editRundown(updated);
    response.complete(receipt);
    await operation;
    expect(x.view.deckTransfer.error, labels.planAttachmentCardChanged);
    expect(x.segment.items.single.placeholder, 'New instructions');
    expect(x.imports, 0);
    await x.done(tester);
  });

  testWidgets('A missing gateway confirmation keeps the original card for recovery', (tester) async {
    final x = await _Transfer.open(tester);
    final tx = x.view.deckTransfer;
    await tx.upload(destination, deck(wait: Future.value((status: 502, id: null, version: null))), labels);
    expect(tx.error, labels.deckDelayed);
    expect(x.segment.items.single.placeholder, 'Service');
    expect(x.view.plan.coverage.waiting, isNotEmpty);
    expect(x.imports, 0);
    final pending = x.segment.items.single;
    await tx.upload(destination, deck(), labels, retry: pending);
    expect(x.segment.items.single.id, pending.id);
    expect(x.segment.items.single.hasPresentation(), isTrue);
    expect(x.edits, 2); // One reservation followed by placement.
    await x.done(tester);
  });

  testWidgets('The booth must confirm this upload version before it is imported', (tester) async {
    final x = await _Transfer.open(tester);
    x.version = 'different';
    await x.view.deckTransfer.upload(destination, deck(), labels);
    expect(x.view.deckTransfer.error, labels.planAttachmentCardChanged);
    expect(x.imports, 0);
    expect(x.edits, 1);
    await x.done(tester);
  });

  testWidgets('Unavailable control cannot start or finish a presentation transfer', (tester) async {
    final x = await _Transfer.open(tester);
    x.core.link.value = Link.lost;
    await x.view.deckTransfer.upload(destination, deck(), labels);
    expect(x.edits, 0);
    x.core.link.value = Link.ok;
    final response = Completer<DeckReceipt>();
    final operation = x.view.deckTransfer.upload(destination, deck(wait: response.future), labels);
    await tester.pump();
    x.core.link.value = Link.lost;
    response.complete(receipt);
    await operation;
    expect(x.view.deckTransfer.error, labels.webControlUnavailable);
    expect(x.edits, 1);
    expect(x.imports, 0);
    await x.done(tester);
  });
}
