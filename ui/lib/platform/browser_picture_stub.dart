import 'package:flutter/foundation.dart' show Uint8List, ValueListenable;
import 'package:flutter/widgets.dart';

/// Native outputs use textures. This fallback also lets widget tests feed a JPEG.
class BrowserPicture extends StatelessWidget {
  const BrowserPicture({super.key, required this.jpeg, this.label});
  BrowserPicture.monitor({required this.jpeg, this.label}) : super(key: ObjectKey(jpeg));
  final ValueListenable<Uint8List> jpeg;
  final String? label;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Uint8List>(
    valueListenable: jpeg,
    builder: (context, bytes, _) => Image.memory(
      bytes, fit: BoxFit.contain, gaplessPlayback: true, semanticLabel: label,
    ),
  );
}
