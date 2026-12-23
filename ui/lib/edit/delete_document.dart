part of 'storyboard.dart';

// The visible menu and the object's context menu share the same actions.
Widget _documentMenu(S s, String name, List<ObjectAction> actions, Widget child, {bool showMore = true}) {
  final label = s.deleteDocumentActions(name);
  final row = ObjectMenu(actions: actions, child: child);
  final more = ObjectMenu.withTrigger(
    actions: actions,
    trigger: (focus, toggle) => MpButton(
      icon: MpIcons.more,
      tooltip: label,
      semanticLabel: label,
      kind: ButtonKind.ghost,
      focusNode: focus,
      onPressed: toggle,
    ),
  );
  return Stack(fit: StackFit.passthrough, children: [
    row,
    if (showMore) Positioned(top: 0, bottom: 0, right: MpSpace.s1, child: Center(child: more)),
  ]);
}

String? _sourceUser(Lib lib, String id) {
  bool uses(Item item) => item.hasPresentation() && item.presentation.presentationId == id;
  for (final t in lib.templates) {
    if (t.segments.any((g) => g.items.any(uses))) return t.name;
  }
  for (final r in lib.rundowns) {
    if (r.segments.any((g) => g.items.any(uses))) return r.name;
  }
  for (final p in lib.allPlaylists) {
    if (p.items.any((i) => i.hasPresentation() && i.presentation.presentationId == id)) return p.name;
  }
  return null;
}

ObjectAction _deleteAction(BuildContext context, EditView view, Object document) {
  final s = S.of(context);
  final show = view.show;
  final (id, name, revision, label, body) = switch (document) {
    Rundown r => (r.id, r.name, r.revision, s.deleteRundown, s.deleteRundownBody),
    Template t => (t.id, t.name, t.revision, s.deleteTemplate, s.deleteTemplateBody),
    PresentationSummary p => (p.id, p.name, p.revision, s.deleteLibrarySource, s.deleteSourceBody),
    _ => throw ArgumentError.value(document),
  };
  final session = show.librarySession.value;
  String? blocked() {
    if (!show.boothConnected || show.remoteReadOnly) return s.deleteDocumentFailed;
    final lib = show.lib.value;
    final latest = switch (document) {
      Rundown() => lib.rundown(id)?.revision,
      Template() => lib.template(id)?.revision,
      _ => lib.presentations[id]?.revision,
    };
    if (session != show.librarySession.value || latest != revision) return s.deleteDocumentChanged;
    final air = show.air.value;
    if (document is PresentationSummary) {
      if (air.slide != null && air.presentationId == id) return s.deleteDocumentLive;
      final user = _sourceUser(lib, id);
      if (user != null) return s.deleteSourceInUse(user);
    } else if (air.serviceActive) {
      final live = show.liveSegment.value?.rundownId;
      final active = lib.rundown(live == null || live.isEmpty ? air.playlist : live);
      if (document is Rundown ? active?.id == id : active?.templateId == id) return s.deleteDocumentLive;
    }
    return null;
  }

  return ObjectAction(label, MpIcons.trash, () async {
    if (view._disposed || view._deleting) return;
    void refuse(String reason) => show.say(StatusNote(Note.refused, arg: reason));
    final reason = blocked();
    if (reason != null) return refuse(reason);
    final title = document is Rundown && document.date.isNotEmpty ? '$name · ${document.date}' : name;
    final accepted = await confirm(
      Overlay.of(context),
      title: s.deleteDocumentTitle(title),
      body: body,
      keep: s.editCancel,
      act: s.edDel,
      destructive: true,
      cancelOnChange: show.librarySession,
    );
    if (!accepted || view._disposed || view._deleting) return;
    final changed = blocked();
    if (changed != null) return refuse(changed);
    view._deleting = true;
    try {
      switch (document) {
        case Rundown():
          await show.editRundown(document, delete: true);
        case Template():
          await show.editTemplate(document, delete: true);
        case PresentationSummary():
          await show.deleteSource(document);
      }
      if (view._disposed || session != show.librarySession.value) return;
      if (document is PresentationSummary) {
        await view.plan.search();
      } else if (view.openId == id && (view.kind.value == EditKind.rundown || view.kind.value == EditKind.template)) {
        final lib = show.lib.value;
        final next = document is Template ? lib.templates.firstOrNull : null;
        final service = lib.rundowns.where((r) => !r.archived).firstOrNull;
        if (next != null) {
          view.show_(EditKind.template, id: next.id);
        } else if (service != null) {
          view.show_(EditKind.rundown, id: service.id);
        } else {
          view.open.value = null;
          view.plan.choosePlaylist('');
          view.show_(EditKind.library);
        }
      }
      if (!view._disposed) show.say(StatusNote(Note.editor, arg: s.deleteDocumentDone(name)));
    } on CoreError catch (e) {
      if (!view._disposed) {
        refuse(switch (e.message) {
          'DELETE_ON_AIR' => s.deleteDocumentLive,
          'PRESENTATION_IN_USE' => s.deleteSourceLinked,
          _ when e.code == ErrorCode.ERROR_CODE_STALE_REVISION || e.code == ErrorCode.ERROR_CODE_NOT_FOUND =>
            s.deleteDocumentChanged,
          _ => s.deleteDocumentFailed,
        });
      }
    } finally {
      view._deleting = false;
    }
  }, startsGroup: true);
}
