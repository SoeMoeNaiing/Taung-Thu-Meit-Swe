import 'package:flutter_riverpod/flutter_riverpod.dart';

const String kFallbackGuestUserId = 'local-guest';

class CurrentUserIdNotifier extends Notifier<String> {
  @override
  String build() => kFallbackGuestUserId;

  void setUserId(String userId) {
    if (userId.isNotEmpty) {
      state = userId;
    }
  }
}

final currentUserIdProvider = NotifierProvider<CurrentUserIdNotifier, String>(
  CurrentUserIdNotifier.new,
);
