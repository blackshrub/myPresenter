import 'package:flutter/widgets.dart';

import '../design/icons.dart';
import '../design/theme.dart';
import '../design/widgets.dart';
import 'guide.dart' show fold;

/// The small part of markdown the guide and the assistant's answers use: headings, paragraphs,
/// numbered and bulleted lists, **bold** UI names and links to other guide pages. Prose stays at
/// 50 to 60 characters a line at most (guidelines.md, line length): [maxWidth] caps it.
class Markdown extends StatelessWidget {
  const Markdown(this.text, {super.key, this.onLink, this.keys = false, this.maxWidth = 640, this.query = '', this.match});
  final String text;
  final String query;
  final GlobalKey? match;

  /// A link to another guide page ("16-help.md") was clicked.
  final void Function(String target)? onLink;

  /// The keys page: "- Space, →: next slide" rows show the keys as key caps.
  final bool keys;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final t = MpTheme.of(context);
    final children = <Widget>[];
    // Keep the whole article, including steps before the hit. Prefer the
    // exact phrase, then the first block containing the most search terms.
    final term = fold(query.trim());
    final words = term.split(RegExp(r'\s+')).toSet();
    int best = -1, score = 0;
    var gap = 0.0;
    void add(Widget w, String raw, {double before = MpSpace.s1}) {
      if (children.isNotEmpty) children.add(SizedBox(height: before > gap ? before : gap));
      if (match != null && term.isNotEmpty && score <= words.length) {
        final line = fold(raw.replaceAll('**', ''));
        final points = line.contains(term) ? words.length + 1 : words.where(line.contains).length;
        if (points > score) {
          best = children.length;
          score = points;
        }
      }
      children.add(w);
      gap = 0;
    }

    final lines = text.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '').split('\n');
    var para = <String>[];
    void flush() {
      if (para.isEmpty) return;
      final body = para.join(' ');
      add(_rich(context, body, t.body), body);
      para = [];
    }

    for (final raw in lines) {
      final l = raw.trim();
      final numbered = RegExp(r'^(\d+)\. (.*)$').firstMatch(l);
      if (l.isEmpty) {
        flush();
        gap = MpSpace.s2;
      } else if (l.startsWith('## ')) {
        flush();
        add(Semantics(header: true, child: Text(l.substring(3), style: t.subtitle)), l, before: MpSpace.s4);
      } else if (l.startsWith('### ')) {
        flush();
        add(Semantics(header: true, child: Text(l.substring(4), style: t.bodyStrong)), l, before: MpSpace.s3);
      } else if (l.startsWith('# ')) {
        flush();
        add(Semantics(header: true, child: Text(l.substring(2), style: t.title)), l, before: 0);
      } else if (numbered != null) {
        flush();
        add(_item(context, '${numbered[1]}.', numbered[2]!), l);
      } else if (l.startsWith('- ') || l.startsWith('* ')) {
        flush();
        final body = l.substring(2);
        final split = body.indexOf(': ');
        add(keys && split > 0 ? _keyRow(context, body.substring(0, split), body.substring(split + 2)) : _item(context, '•', body), body);
      } else {
        para.add(l);
      }
    }
    flush();
    if (best >= 0) {
      children[best] = Container(
        key: match,
        decoration: BoxDecoration(color: t.c.select, border: Border(left: BorderSide(color: t.c.accent, width: 2))),
        padding: const EdgeInsets.symmetric(horizontal: MpSpace.s2, vertical: MpSpace.s1),
        child: children[best],
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  Widget _item(BuildContext context, String mark, String body) {
    final t = MpTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 24, child: Text(mark, style: t.bodyStrong.copyWith(color: t.c.text2))),
        Expanded(child: _rich(context, body, t.body)),
      ],
    );
  }

  Widget _keyRow(BuildContext context, String keyText, String what) {
    final t = MpTheme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 220,
          child: Wrap(
            spacing: MpSpace.s0,
            runSpacing: MpSpace.s0,
            children: [for (final k in keyText.split(', ')) KeyCap(k)],
          ),
        ),
        const SizedBox(width: MpSpace.s2),
        Expanded(child: _rich(context, what, t.body)),
      ],
    );
  }

  /// **bold**, [link](target) and `code` inside one block.
  Widget _rich(BuildContext context, String s, TextStyle base) {
    final t = MpTheme.of(context);
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*(.+?)\*\*|\[(.+?)\]\((.+?)\)|`(.+?)`|((?:Ctrl\+|Alt\+)?[↑↓←→])');
    var at = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > at) spans.add(TextSpan(text: s.substring(at, m.start)));
      if (m[1] != null) {
        spans.add(TextSpan(text: m[1], style: const TextStyle(fontWeight: MpFont.wStrong)));
      } else if (m[2] != null) {
        final target = m[3]!;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Semantics(
              container: true,
              link: true,
              child: Pressable(
                button: false,
                onPressed: onLink == null ? null : () => onLink!(target),
                builder: (context, st) => FocusRing(
                  show: st.focused,
                  child: Padding(
                    padding: const EdgeInsets.all(MpSpace.s0),
                    child: Text(
                      m[2]!,
                      style: base.copyWith(color: st.hovered ? t.c.accent : t.c.text1, decoration: TextDecoration.underline),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      } else if (m[5] case final arrow?) {
        // The operator font can lack arrow glyphs. Use the same icons as key rows.
        spans.add(WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: keys || arrow.contains('+')
              ? KeyCap(arrow)
              : Semantics(label: arrow, child: MpIcon(KeyCap.arrows[arrow]!, color: base.color)),
        ));
      } else {
        spans.add(TextSpan(text: m[4]));
      }
      at = m.end;
    }
    if (at < s.length) spans.add(TextSpan(text: s.substring(at)));
    return Text.rich(TextSpan(style: base, children: spans));
  }
}
