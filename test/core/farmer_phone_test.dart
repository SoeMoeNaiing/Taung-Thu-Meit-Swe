import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/shops/farmer_phone.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';

void main() {
  test('converts Myanmar digits to ASCII digits', () {
    expect(toAsciiDigits('၀၁၂၃၄၅၆၇၈၉'), '0123456789');
    expect(toAsciiDigits('09 ၁၂၃၄'), '09 1234');
    expect(toAsciiDigits('no digits'), 'no digits');
  });

  test('normalizes spaces, dashes, dots and parentheses', () {
    expect(normalizeFarmerPhone('09 1234 5678'), '0912345678');
    expect(normalizeFarmerPhone('09-1234-5678'), '0912345678');
    expect(normalizeFarmerPhone('(09) 1234.5678'), '0912345678');
    expect(normalizeFarmerPhone('  +95 9 123 4567  '), '+9591234567');
    expect(normalizeFarmerPhone('၀၉ ၁၂၃၄ ၅၆၇၈'), '0912345678');
    expect(normalizeFarmerPhone('\t09\n1234 5678'), '0912345678');
  });

  test('rejects empty and implausible phone numbers', () {
    for (final invalid in [
      '',
      '   ',
      '123',
      '123456', // only 6 digits
      '1234567890123456', // 16 digits
      '09abc12345',
      '+',
      '++9591234567',
      '09_1234',
      '+ 09 1234',
      '၁၂၃',
    ]) {
      expect(normalizeFarmerPhone(invalid), isNull, reason: invalid);
      expect(isValidFarmerPhone(invalid), isFalse, reason: invalid);
    }
    expect(isValidFarmerPhone('0912345678'), isTrue);
    expect(isValidFarmerPhone('+9591234567'), isTrue);
    expect(isValidFarmerPhone('1234567'), isTrue);
  });

  test('order rows expose whether a farmer phone was recorded', () {
    final withPhone = OrderRow.fromRow({
      'order_id': 'ORD-1',
      'owner_user_id': 'farmer-1',
      'shop_id': 'shop-1',
      'item_id': 'product-1',
      'quantity': 2,
      'total_mmk': 5000,
      'status': 'pending',
      'farmer_phone': '0912345678',
    }, 'row-1');
    expect(withPhone.hasFarmerPhone, isTrue);
    expect(withPhone.farmerPhone, '0912345678');
    expect(withPhone.quantity, 2);
    expect(withPhone.totalMmk, 5000);

    for (final raw in [null, '', '   ']) {
      final legacy = OrderRow.fromRow({
        'order_id': 'ORD-OLD',
        'farmer_phone': raw,
      }, 'row-old');
      expect(legacy.hasFarmerPhone, isFalse, reason: '$raw');
    }
  });
}
