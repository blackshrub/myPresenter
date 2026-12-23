import '../api/pb/api.pb.dart' show PlaylistItem;

/// A segment of the rundown as the operator sees it (docs/philosophy.md: Rundown > Segment > Item).
/// shortcut: built from today's playlist, whose headers start the segments; build it from
/// Rundown.segments once the core serves rundowns.
class SegmentView {
  const SegmentView(this.name, this.items, {this.header});
  final String name;

  /// The header item's index; null for items before the first header.
  final int? header;

  /// Item indexes in playing order, stage notes included.
  final List<int> items;
}

/// The segments of [items]: each header starts one. Items before the first header form a segment
/// named [untitled]; an empty list has none.
List<SegmentView> segmentsOf(List<PlaylistItem> items, {required String untitled}) {
  final out = <SegmentView>[];
  String? name;
  int? header;
  var run = <int>[];
  void close() {
    if (name != null || run.isNotEmpty) out.add(SegmentView(name == null || name.isEmpty ? untitled : name, run, header: header));
  }

  for (var i = 0; i < items.length; i++) {
    if (items[i].hasHeader()) {
      close();
      name = items[i].header;
      header = i;
      run = [];
    } else {
      run.add(i);
    }
  }
  close();
  return out;
}

/// Items that go on air (not stage notes or placeholders' headers).
bool playableItem(PlaylistItem it) => !it.hasHeader() && !it.hasStageNote();
