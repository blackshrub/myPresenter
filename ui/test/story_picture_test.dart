import 'package:flutter_test/flutter_test.dart';
import 'package:mypresenter_ui/edit/story_picture.dart';

void main() {
  ({double card, List<double> blocks}) fit(List<int> cards, double width, double height) =>
      fitStory(cards, width, height, heading: 56, caption: 48, scale: 1);

  test('A usual service fits without scrolling, with the largest pictures', () {
    final large = fit([1, 1, 2, 1, 2, 1], 1128, 820), small = fit([1, 1, 2, 1, 2, 1], 730, 610);
    expect(large.card, greaterThan(250));
    expect(small.card, inInclusiveRange(148, 208));
    expect(large.blocks[2], large.card * 2 + StoryGaps.card);
    expect(large.blocks.every((w) => w <= 1128), isTrue);
  });

  test('A very long service scrolls with pictures of a good size', () {
    final fitted = fit([for (var i = 0; i < 12; i++) 6], 1128, 600);
    expect(fitted.card, 208);
    expect(fitted.blocks.every((w) => w <= 1128), isTrue);
  });

  test('An empty segment keeps the room for its name and actions', () {
    expect(fit([0, 1], 1128, 820).blocks.first, greaterThanOrEqualTo(StoryGaps.block));
  });
}
