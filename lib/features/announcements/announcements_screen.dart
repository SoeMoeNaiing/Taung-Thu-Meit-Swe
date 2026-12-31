import 'package:flutter/material.dart';

import '../news/news_feed_screen.dart';

/// Compatibility entry point for the official agriculture department
/// announcements list.
///
/// The route and `announcements_screen` key stay stable while the screen
/// itself now lives inside the shared News & announcements hub, opening on
/// the Announcements tab.
class AnnouncementsScreen extends StatelessWidget {
  const AnnouncementsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const NewsFeedScreen(
      key: Key('announcements_screen'),
      initialTab: NewsFeedTab.announcements,
    );
  }
}
