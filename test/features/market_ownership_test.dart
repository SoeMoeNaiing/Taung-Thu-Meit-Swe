import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/features/market/market_repository.dart';

models.Row _row({String? ownerUserId, List<String> permissions = const []}) {
  return models.Row.fromMap({
    r'$id': 'listing-1',
    r'$permissions': permissions,
    'data': {'owner_user_id': ?ownerUserId, 'product': 'Paddy'},
  });
}

void main() {
  group('isListingOwnedBy', () {
    test('owner_user_id wins when both identities are present', () {
      final mine = _row(
        ownerUserId: 'farmer-1',
        permissions: [Permission.delete(Role.user('session-other'))],
      );
      final theirs = _row(
        ownerUserId: 'farmer-2',
        permissions: [Permission.delete(Role.user('session-1'))],
      );

      expect(
        isListingOwnedBy(
          mine,
          currentUserId: 'farmer-1',
          sessionUserId: 'session-other',
        ),
        isTrue,
      );
      expect(
        isListingOwnedBy(
          theirs,
          currentUserId: 'farmer-1',
          sessionUserId: 'session-1',
        ),
        isFalse,
      );
    });

    test('trims whitespace around owner and current user ids', () {
      final row = _row(ownerUserId: '  farmer-1  ');
      expect(isListingOwnedBy(row, currentUserId: ' farmer-1 '), isTrue);
      expect(isListingOwnedBy(row, currentUserId: ' farmer-2 '), isFalse);
    });

    test('legacy rows without owner fall back to session permission', () {
      final legacy = _row(
        permissions: [Permission.delete(Role.user('session-1'))],
      );
      expect(
        isListingOwnedBy(
          legacy,
          currentUserId: 'farmer-1',
          sessionUserId: 'session-1',
        ),
        isTrue,
      );
      expect(
        isListingOwnedBy(
          legacy,
          currentUserId: 'farmer-1',
          sessionUserId: 'session-2',
        ),
        isFalse,
      );
      expect(isListingOwnedBy(legacy, currentUserId: 'farmer-1'), isFalse);
    });

    test('owner rows fall back to session permission for guest identities', () {
      final row = _row(
        ownerUserId: 'farmer-1',
        permissions: [Permission.delete(Role.user('session-1'))],
      );

      // Guest / missing farmer identities cannot use owner_user_id, so the
      // legacy session permission decides ownership.
      expect(
        isListingOwnedBy(
          row,
          currentUserId: 'local-guest',
          sessionUserId: 'session-1',
        ),
        isTrue,
      );
      expect(
        isListingOwnedBy(
          row,
          currentUserId: 'local-guest',
          sessionUserId: 'session-2',
        ),
        isFalse,
      );
      expect(isListingOwnedBy(row, sessionUserId: 'session-1'), isTrue);
      expect(
        isListingOwnedBy(row, currentUserId: '   ', sessionUserId: '  '),
        isFalse,
      );
    });

    test('returns false with no owner and no matching session', () {
      expect(isListingOwnedBy(_row()), isFalse);
      expect(
        isListingOwnedBy(
          _row(permissions: ['read("any")']),
          sessionUserId: 's',
        ),
        isFalse,
      );
    });
  });

  group('MarketRepository.owns', () {
    test('uses the current farmer identity for owned rows', () {
      final repo = MarketRepository(currentUserId: 'farmer-1');
      expect(repo.owns(_row(ownerUserId: 'farmer-1')), isTrue);
      expect(repo.owns(_row(ownerUserId: 'farmer-2')), isFalse);
    });

    test('guest identity without a session owns nothing', () {
      final guest = MarketRepository(currentUserId: 'local-guest');
      expect(
        guest.owns(
          _row(
            ownerUserId: 'local-guest',
            permissions: [Permission.delete(Role.user('session-1'))],
          ),
        ),
        isFalse,
      );
      expect(
        MarketRepository().owns(
          _row(permissions: [Permission.delete(Role.user('session-1'))]),
        ),
        isFalse,
      );
    });
  });
}
