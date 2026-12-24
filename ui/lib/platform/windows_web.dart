import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> openSite(String address) async {
  web.window.open(address, '_blank', 'noopener,noreferrer');
  return true;
}

// An accessible Flutter field can be attached a frame before its HTML
// input takes focus. Keystrokes addressed to the page cannot edit that input.
bool get browserInputPending => web.document.hasFocus() && web.document.activeElement == web.document.body;

// If accessibility is enabled after the first text focus, Flutter keeps
// editing in a separate browser input. Label that input at focus time too.
// Use the same name as the operator footer, never the field's value.
void bindBrowserFieldNames(String? Function() name) {
  web.document.addEventListener('focusin', ((web.Event event) {
    final field = web.document.activeElement;
    if (field == null || !field.matches('flt-text-editing-host input:not([type=submit]), flt-text-editing-host textarea') ||
        field.hasAttribute('aria-label') || field.hasAttribute('aria-labelledby')) {
      return;
    }
    final label = name();
    if (label != null && label.isNotEmpty) field.setAttribute('aria-label', label);
  }).toJS);
}

// Only the language is a browser preference. The gateway owns the session.
const _languageKey = 'myPresenter.language';

String browserLanguage() {
  try {
    return web.window.localStorage.getItem(_languageKey) == 'id' ? 'id' : 'en';
  } catch (_) {
    return 'en';
  }
}

void saveBrowserLanguage(String language) {
  try {
    web.window.localStorage.setItem(_languageKey, language);
  } catch (_) {
    // Storage can be disabled. The current tab still changes language.
  }
}

// Flutter Web can report animations enabled even when the browser requests less motion.
final _reducedMotion = web.window.matchMedia('(prefers-reduced-motion: reduce)');
bool windowsAnimationsOff() => _reducedMotion.matches;

// Local paths belong to the booth computer.
Future<String?> pickPicture(String title) async => null;
Future<String?> pickMedia(String title) async => null;
Future<List<String>> pickSlidePictures(String title) async => const [];
Future<List<String>> pickMediaFiles(String title) async => const [];
Future<List<String>> pickAnyFiles(String title) async => const [];
Future<String?> pickMediaDuringShow(String title) async => null;
Future<String?> pickDeckFile(String title, {String filter = ''}) async => null;
Future<String?> pickVideo(String title) async => null;
Future<String?> pickPlanAttachment(String title) async => null;
