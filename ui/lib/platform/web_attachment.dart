import 'web_attachment_native.dart' if (dart.library.js_interop) 'web_attachment_browser.dart' as adapter;

/// Keep the browser's File outside the model. The gateway returns a receipt,
/// not a local path, and the booth must verify this exact version.
typedef DeckReceipt = ({int status, String? id, String? version});
/// The gateway's name for a file it keeps for the booth's library until the booth fetches it.
typedef MediaReceipt = ({int status, String? upload});
typedef DeckFile = ({
  String name,
  int size,
  Future<DeckReceipt> Function(String document, String item, void Function(int) progress) send,
  Future<MediaReceipt> Function(void Function(int) progress) stage,
});

/// A PDF or PPTX file, or with [media] a picture or MP4 video.
Future<DeckFile?> pickWebDeck({bool media = false}) => adapter.pickWebDeck(media: media);

void Function() watchWebDeckDrop(
  bool Function(double, double) inside, void Function(bool) highlight, void Function(DeckFile?) dropped,
) => adapter.watchWebDeckDrop(inside, highlight, dropped);
