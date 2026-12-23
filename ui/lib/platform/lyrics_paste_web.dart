import 'dart:js_interop';

import 'package:web/web.dart' as web;

// Native browser paste bypasses Flutter's PasteTextIntent. Observe the type of
// input before the editor changes. Never read or cancel the clipboard event.
void Function() observeLyricsPaste(void Function() onPaste) {
  final listener = ((web.Event event) {
    if (event.isA<web.InputEvent>() && (event as web.InputEvent).inputType == 'insertFromPaste') onPaste();
  }).toJS;
  web.document.addEventListener('beforeinput', listener, true.toJS);
  return () => web.document.removeEventListener('beforeinput', listener, true.toJS);
}
