import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'web_attachment.dart' show DeckFile, DeckReceipt, MediaReceipt;

DeckFile _deck(web.File file) => (
  name: file.name, size: file.size,
  send: (document, item, progress) => _send(file, document, item, progress),
  stage: (progress) => _stage(file, progress),
);

Future<DeckFile?> pickWebDeck({bool media = false}) async {
  final picker = web.HTMLInputElement()
    ..type = 'file'
    ..accept = media ? '.png,.jpg,.jpeg,.webp,.mp4' : '.pdf,.pptx';
  picker.style.display = 'none';
  final chosen = Completer<web.File?>();
  picker.addEventListener('change', ((web.Event _) => chosen.complete(picker.files?.item(0))).toJS);
  picker.addEventListener('cancel', ((web.Event _) => chosen.complete(null)).toJS);
  web.document.body?.append(picker);
  try {
    picker.click();
    final file = await chosen.future;
    return file == null ? null : _deck(file);
  } finally {
    picker.remove();
  }
}

void Function() watchWebDeckDrop(
  bool Function(double, double) inside, void Function(bool) highlight, void Function(DeckFile?) dropped,
) {
  void drag(web.DragEvent event) {
    final data = event.dataTransfer;
    if (data == null || !data.types.toDart.any((t) => t.toDart == 'Files')) return;
    // A missed drop must not navigate the operator away from the show.
    event.preventDefault();
    final over = inside(event.clientX.toDouble(), event.clientY.toDouble());
    if (!over) {
      data.dropEffect = 'none';
      highlight(false);
      return;
    }
    if (event.type == 'drop') {
      highlight(false);
      final file = data.files.length == 1 ? data.files.item(0) : null;
      dropped(file == null ? null : _deck(file));
    } else {
      data.dropEffect = 'copy';
      highlight(true);
    }
  }
  final listener = drag.toJS;
  final leave = ((web.DragEvent event) { if (event.relatedTarget == null) highlight(false); }).toJS;
  web.document.addEventListener('dragover', listener, true.toJS);
  web.document.addEventListener('drop', listener, true.toJS);
  web.document.addEventListener('dragleave', leave, true.toJS);
  return () {
    web.document.removeEventListener('dragover', listener, true.toJS);
    web.document.removeEventListener('drop', listener, true.toJS);
    web.document.removeEventListener('dragleave', leave, true.toJS);
  };
}

/// Upload the native File directly, so a large presentation never crosses
/// the Dart heap or the WebSocket that drives the screens.
Future<DeckReceipt> _send(web.File file, String document, String item, void Function(int) progress) async {
  final endpoint = Uri(pathSegments: ['', 'access', 'documents', document, 'items', item, 'attachments']);
  final (status, body) = await _post(file, endpoint, progress);
  if (status == 200 || status == 201) {
    final data = jsonDecode(body);
    if (data case {'id': final String id, 'version': final String version}
        when data['document'] == document && data['item'] == item && id.isNotEmpty && version.isNotEmpty) {
      return (status: status, id: id, version: version);
    }
  }
  return (status: status, id: null, version: null);
}

/// A picture or video for the booth's library, not for a card.
Future<MediaReceipt> _stage(web.File file, void Function(int) progress) async {
  final (status, body) = await _post(file, Uri(path: '/access/media'), progress);
  if (status == 201) {
    if (jsonDecode(body) case {'upload': final String upload} when upload.isNotEmpty) return (status: status, upload: upload);
  }
  return (status: status, upload: null);
}

Future<(int, String)> _post(web.File file, Uri endpoint, void Function(int) progress) async {
  final xhr = web.XMLHttpRequest()..open('POST', endpoint.toString());
  final sent = Completer<int>();
  xhr.timeout = 1_020_000;
  xhr.setRequestHeader('X-File-Name', Uri.encodeComponent(file.name));
  xhr.upload.onprogress = ((web.ProgressEvent event) {
    if (event.lengthComputable && event.total > 0) {
      progress((event.loaded * 100 / event.total).floor());
    }
  }).toJS;
  xhr.onloadend = ((web.Event _) => sent.complete(xhr.status)).toJS;
  xhr.send(file);
  final status = await sent.future;
  return (status, xhr.responseText);
}
