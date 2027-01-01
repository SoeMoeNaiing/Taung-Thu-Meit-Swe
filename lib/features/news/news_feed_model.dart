import '../../core/services/backend/public_api_models.dart';

/// Source of an entry shown in the shared Latest News feed.
enum NewsFeedKind { announcement, news }

/// Maximum age for an entry to remain in Latest News.
const Duration latestNewsMaxAge = Duration(days: 7);

/// Maximum number of entries shown in Latest News.
const int latestNewsMaxItems = 10;

/// Presentation model shared by the merged Latest News and Announcements
/// lists.
///
/// It keeps the original announcement/news identity so widgets can preserve
/// the existing `announcement_card_<id>` and `news_card_<id>` keys.
class NewsFeedEntry {
  const NewsFeedEntry._({
    required this.kind,
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.townships,
    required this.publishAt,
    required this.expiresAt,
    required this.sourceName,
    required this.sourceUrl,
  });

  factory NewsFeedEntry.announcement(Announcement announcement) {
    return NewsFeedEntry._(
      kind: NewsFeedKind.announcement,
      id: announcement.id,
      title: announcement.title,
      body: announcement.body,
      category: announcement.category,
      townships: announcement.townships,
      publishAt: announcement.publishAt,
      expiresAt: announcement.expiresAt,
      sourceName: null,
      sourceUrl: null,
    );
  }

  factory NewsFeedEntry.news(NewsUpdate update) {
    return NewsFeedEntry._(
      kind: NewsFeedKind.news,
      id: update.id,
      title: update.title,
      body: update.body,
      category: update.category,
      townships: update.townships,
      publishAt: update.publishAt,
      expiresAt: update.expiresAt,
      sourceName: update.sourceName,
      sourceUrl: update.sourceUrl,
    );
  }

  final NewsFeedKind kind;
  final String id;
  final String title;
  final String body;
  final String? category;
  final List<String> townships;
  final DateTime? publishAt;
  final DateTime? expiresAt;
  final String? sourceName;
  final String? sourceUrl;

  bool get isAnnouncement => kind == NewsFeedKind.announcement;

  /// Newest-first ordering key. Undated entries sort as the oldest.
  DateTime get sortDate =>
      (publishAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
          .toUtc();

  /// Card key that keeps backward compatibility with the announcement list.
  String get cardKey =>
      isAnnouncement ? 'announcement_card_$id' : 'news_card_$id';
}

/// Merges recent news updates and announcements into one newest-first feed.
///
/// An entry is included only when it is active at [now] and was published
/// within [maxAge] (7 days by default). Entries without [publishAt] are not
/// verifiably recent and stay out of Latest News. The sorted result is capped
/// at [maxItems] (10 by default).
List<NewsFeedEntry> buildLatestNewsFeed({
  required Iterable<NewsUpdate> news,
  required Iterable<Announcement> announcements,
  DateTime? now,
  Duration maxAge = latestNewsMaxAge,
  int maxItems = latestNewsMaxItems,
}) {
  final current = (now ?? DateTime.now()).toUtc();
  final earliest = current.subtract(maxAge);
  bool isRecent(LocationScopedUpdate update) {
    if (!update.isActiveAt(current)) return false;
    final published = update.publishAt?.toUtc();
    if (published == null) return false;
    if (published.isBefore(earliest) || published.isAfter(current)) {
      return false;
    }
    return true;
  }

  final entries = <NewsFeedEntry>[
    for (final update in news)
      if (isRecent(update)) NewsFeedEntry.news(update),
    for (final announcement in announcements)
      if (isRecent(announcement)) NewsFeedEntry.announcement(announcement),
  ];
  entries.sort((a, b) {
    final byDate = b.sortDate.compareTo(a.sortDate);
    if (byDate != 0) return byDate;
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    return a.id.compareTo(b.id);
  });
  if (maxItems > 0 && entries.length > maxItems) {
    return List.unmodifiable(entries.take(maxItems));
  }
  return entries;
}
