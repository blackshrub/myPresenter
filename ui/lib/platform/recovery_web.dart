import 'dart:js_interop';
import 'dart:math';

import 'package:web/web.dart' as web;

const _key = 'mypresenter.editor.v1';
const _scope = 'mypresenter.editor.owner';

void forget(String Function(String saved) withoutDrafts) {
  try {
    web.window.localStorage.removeItem(_scope);
    final kept = withoutDrafts(web.window.localStorage.getItem(_key) ?? '');
    if (kept.isEmpty) {
      web.window.localStorage.removeItem(_key);
    } else {
      web.window.localStorage.setItem(_key, kept);
    }
  } catch (_) {
    // Storage may be disabled in a private browser.
  }
}

({String? Function() read, void Function(String) write, Future<void> Function() drain, void Function() Function(void Function()) listen})? storage(void Function() onError) {
  final store = web.window.localStorage;
  final owner = store.getItem(_scope) ?? '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 30)}';
  store.setItem(_scope, owner);
  return (
    read: () => store.getItem(_key),
    drain: () async {},
    write: (bytes) {
      // A tab left open at disconnect may not write into a new login.
      if (store.getItem(_scope) != owner) throw StateError('Session changed');
      if (bytes.isEmpty) {
        store.removeItem(_key);
      } else {
        store.setItem(_key, bytes);
      }
    },
    listen: (flush) {
      final callback = ((web.Event _) => flush()).toJS;
      web.window.addEventListener('pagehide', callback);
      web.document.addEventListener('visibilitychange', callback);
      return () {
        web.window.removeEventListener('pagehide', callback);
        web.document.removeEventListener('visibilitychange', callback);
      };
    },
  );
}
