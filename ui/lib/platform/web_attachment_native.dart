import 'web_attachment.dart' show DeckFile;

Future<DeckFile?> pickWebDeck({bool media = false}) async => null;
void Function() watchWebDeckDrop(
  bool Function(double, double) inside, void Function(bool) highlight, void Function(DeckFile?) dropped,
) => () {};
