import 'package:appwrite/appwrite.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taung_thu_meit_swe/core/services/disease/disease_data_service.dart';
import 'package:taung_thu_meit_swe/core/services/shops/shop_order_repository.dart';

void main() {
  // Validation runs before any Appwrite transaction/network call, so a bare
  // client is enough to exercise the mandatory phone guard.
  final repo = ShopOrderRepository(TablesDB(Client()));
  final shop = Shop(id: 'shop-1', name: 'Taungoo Agro', status: 'verified');
  final product = Product(
    id: 'product-1',
    name: 'Fungicide',
    price: 5000,
    stock: 5,
    shopId: shop.id,
  );

  test(
    'rejects blank or invalid farmer phone before touching Appwrite',
    () async {
      for (final phone in [
        '',
        '   ',
        '123',
        '09abc12345',
        '1234567890123456',
      ]) {
        await expectLater(
          repo.placeOrderReceipt(
            userId: 'farmer-1',
            shop: shop,
            product: product,
            farmerPhone: phone,
            quantity: 1,
          ),
          throwsA(
            isA<OrderException>()
                .having((e) => e.code, 'code', 'missing_phone')
                .having((e) => e.message, 'message', contains('phone')),
          ),
          reason: 'phone: "$phone"',
        );
        await expectLater(
          repo.placeOrder(
            userId: 'farmer-1',
            shop: shop,
            product: product,
            farmerPhone: phone,
          ),
          throwsA(
            isA<OrderException>().having(
              (e) => e.code,
              'code',
              'missing_phone',
            ),
          ),
        );
      }
    },
  );

  test(
    'validates user and quantity before checking phone or Appwrite',
    () async {
      await expectLater(
        repo.placeOrderReceipt(
          userId: '  ',
          shop: shop,
          product: product,
          farmerPhone: '0912345678',
        ),
        throwsA(
          isA<OrderException>().having((e) => e.code, 'code', 'missing_user'),
        ),
      );
      await expectLater(
        repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: shop,
          product: product,
          farmerPhone: '0912345678',
          quantity: 0,
        ),
        throwsA(
          isA<OrderException>().having(
            (e) => e.code,
            'code',
            'invalid_quantity',
          ),
        ),
      );
      await expectLater(
        repo.placeOrderReceipt(
          userId: 'farmer-1',
          shop: shop,
          product: product,
          farmerPhone: '',
          quantity: 0,
        ),
        throwsA(
          isA<OrderException>().having(
            (e) => e.code,
            'code',
            'invalid_quantity',
          ),
        ),
      );
    },
  );

  test('accepts Myanmar digits and separators for the required phone', () async {
    // A valid phone passes validation and reaches Appwrite's transaction call,
    // which cannot succeed with the unconfigured test client.
    await expectLater(
      repo.placeOrderReceipt(
        userId: 'farmer-1',
        shop: shop,
        product: product,
        farmerPhone: '၀၉ ၁၂၃၄-၅၆၇၈',
      ),
      throwsA(
        isNot(
          isA<OrderException>().having((e) => e.code, 'code', 'missing_phone'),
        ),
      ),
    );
  });
}
