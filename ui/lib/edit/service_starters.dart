import '../api/pb/api.pb.dart';
import '../l10n/strings.dart';

/// A built-in outline is copied into a new document. The booth assigns all
/// IDs at save. It never points at another church's songs or media.
enum ServiceStarter {
  sunday,
  prayer,
  christmas,
  seminar;

  String name(S s) => switch (this) {
    sunday => s.rdStarterWorship,
    prayer => s.rdStarterPrayer,
    christmas => s.rdStarterChristmas,
    seminar => s.rdStarterTalk,
  };

  List<Segment> segments(S s) {
    Segment slides(String title) => Segment(name: title, receives: Receives.RECEIVES_DECKS);
    Segment section(String title) => Segment(name: title);
    Segment announcements() => Segment(name: s.rdAnnouncements, receives: Receives.RECEIVES_ANNOUNCEMENTS,
        media: SegmentMedia(advance: true, repeat: true, seconds: 10));
    return switch (this) {
      sunday => [
        announcements(), section(s.rdWelcome), section(s.rdPraise), section(s.rdReading),
        slides(s.rdSermon), section(s.rdResponse), section(s.rdSending), section(s.rdClosing),
      ],
      prayer => [
        section(s.rdWelcome), section(s.rdPraise), slides(s.rdReflection), section(s.rdPrayer), section(s.rdClosing),
      ],
      christmas => [
        announcements(), section(s.rdWelcome), section(s.rdCarol), section(s.rdReading),
        slides(s.rdReflection), section(s.rdPrayer), section(s.rdSending),
      ],
      seminar => [
        announcements(), section(s.rdWelcome), slides(s.rdTalk), section(s.rdDiscussion), section(s.rdClosing),
      ],
    };
  }
}
