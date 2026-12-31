import '../../core/services/backend/public_api_models.dart';

/// Source of an entry shown in the shared Latest News feed.
enum NewsFeedKind { announcement, news }

/// Presentation model shared by the merged Latest News, News and
/// Announcements lists.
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

/// Merges active news updates and announcements into one newest-first feed.
///
/// Pass [now] to defensively filter out entries outside their
/// `[publishAt, expiresAt)` window; repositories already filter active rows,
/// so the shared feed screen can omit it when rendering provider data.
List<NewsFeedEntry> buildLatestNewsFeed({
  required Iterable<NewsUpdate> news,
  required Iterable<Announcement> announcements,
  DateTime? now,
}) {
  final cutoff = now?.toUtc();
  final entries = <NewsFeedEntry>[
    for (final update in news)
      if (cutoff == null || update.isActiveAt(cutoff))
        NewsFeedEntry.news(update),
    for (final announcement in announcements)
      if (cutoff == null || announcement.isActiveAt(cutoff))
        NewsFeedEntry.announcement(announcement),
  ];
  entries.sort((a, b) {
    final byDate = b.sortDate.compareTo(a.sortDate);
    if (byDate != 0) return byDate;
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    return a.id.compareTo(b.id);
  });
  return entries;
}
