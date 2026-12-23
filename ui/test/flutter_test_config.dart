import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:mypresenter_ui/backgrounds/catalog.dart';
import 'package:mypresenter_ui/editors/draw.dart' show drawFamily;

// The app loads a curated font from the assets when an editor first draws it. A load that ends after
// a test leaves a frame behind, so the tests draw every family by name, as on a computer without them.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  drawFamily = (f) => f;
  // A browser has no files. The Windows release runs one test there (tools/package/test-web-windows.ps1).
  if (!kIsWeb) BackgroundCatalog.read(File('assets/backgrounds/catalog.json').readAsStringSync());
  await testMain();
}
