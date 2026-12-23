import 'package:flutter/widgets.dart';

import '../design/theme.dart';
import '../design/widgets.dart';
import '../l10n/strings.dart';

/// Edit's pages. shortcut: the earlier workspaces (rundown, lyrics, screens) until Edit's storyboard,
/// inspector, templates and display presets replace them.
enum EditPage { rundown, lyrics, screens }

String editPageName(S s, EditPage p) => switch (p) {
  EditPage.rundown => s.rundown,
  EditPage.lyrics => s.editLyrics,
  EditPage.screens => s.screens,
};

/// Edit's pages as three tabs in the service map row's left cell.
class EditNav extends StatelessWidget {
  const EditNav({super.key, required this.page, required this.onPage});
  final EditPage page;
  final ValueChanged<EditPage> onPage;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final s = S.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final p in EditPage.values)
          Expanded(
            child: Pressable(
              onPressed: () => onPage(p),
              selected: p == page,
              semanticLabel: editPageName(s, p),
              builder: (context, st) => FocusRing(
                show: st.focused,
                radius: 0,
                child: Container(
                  color: p == page ? t.c.select : (st.hovered ? t.rowHover : null),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: MpSpace.s0),
                  child: Text(
                    editPageName(s, p),
                    style: p == page ? t.bodyStrong : t.body.copyWith(color: t.c.text2),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
