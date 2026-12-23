import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/auth/session_provider.dart';
import '../../core/services/disease/disease_data_service.dart';
import '../../core/services/shops/shop_order_repository.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('ကျွန်ုပ်၏ အော်ဒါများ')),
      body: _OrdersBody(key: ValueKey(userId), userId: userId),
    );
  }
}

class _OrdersBody extends ConsumerStatefulWidget {
  const _OrdersBody({super.key, required this.userId});
  final String userId;

  @override
  ConsumerState<_OrdersBody> createState() => _OrdersBodyState();
}

class _OrdersBodyState extends ConsumerState<_OrdersBody> {
  Future<_OrdersBundle>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _future = _load();
    });
  }

  Future<_OrdersBundle> _load() async {
    final repo = ref.read(shopOrderRepositoryProvider);
    final data = ref.read(diseaseDataServiceProvider);

    final orders = await repo.listForUser(widget.userId);
    final shops = await data.fetchAllShops();
    final products = await data.fetchAllProducts();

    final shopById = {for (final s in shops) s.id: s};
    final productById = {for (final p in products) p.id: p};

    return _OrdersBundle(
      orders: orders,
      shopById: shopById,
      productById: productById,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: _future == null
          ? const Center(child: CircularProgressIndicator())
          : FutureBuilder<_OrdersBundle>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return ListView(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text('Error: ${snap.error}',
                            style: TextStyle(color: scheme.error)),
                      ),
                    ],
                  );
                }
                final b = snap.data!;
                if (b.orders.isEmpty) {
                  return ListView(
                    children: const [
                      SizedBox(height: 120),
                      Center(child: Text('အော်ဒါ မရှိသေးပါ')),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: b.orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final o = b.orders[i];
                    return _OrderTile(
                      order: o,
                      shopName: b.shopById[o.shopId]?.name ?? o.shopId,
                      productName: b.productById[o.itemId]?.name ?? o.itemId,
                    );
                  },
                );
              },
            ),
    );
  }
}

class _OrdersBundle {
  _OrdersBundle({
    required this.orders,
    required this.shopById,
    required this.productById,
  });
  final List<OrderRow> orders;
  final Map<String, Shop> shopById;
  final Map<String, Product> productById;
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({
    required this.order,
    required this.shopName,
    required this.productName,
  });
  final OrderRow order;
  final String shopName;
  final String productName;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(productName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text(
                  '${order.totalMmk} ကျပ်',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('${order.quantity} × — ဆိုင်: $shopName',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(order.status,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    )),
          ],
        ),
      ),
    );
  }
}
