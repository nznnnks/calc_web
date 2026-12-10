import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/cart_notifier.dart';

class CartButton extends StatelessWidget {
  const CartButton({super.key});

  @override
  Widget build(BuildContext context) {
    final count = context.watch<CartNotifier>().count;
    return IconButton(
      tooltip: 'Корзина: $count',
      icon: Badge(
        isLabelVisible: count > 0,
        label: Text('$count'),
        child: const Icon(Icons.shopping_bag_outlined),
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => ChangeNotifierProvider.value(
          value: context.read<CartNotifier>(),
          child: const _CartSheet(),
        ),
      ),
    );
  }
}

class _CartSheet extends StatelessWidget {
  const _CartSheet();
  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartNotifier>();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .6,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Корзина · ${cart.count}',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              Expanded(
                child: cart.items.isEmpty
                    ? const Center(child: Text('Корзина пока пуста'))
                    : ListView(
                        children: [
                          for (final entry in cart.items.entries)
                            ListTile(
                              title: Text(entry.key.title),
                              subtitle: Text(
                                '${entry.key.price} ₽ · ${entry.value} шт.',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Уменьшить',
                                    icon: const Icon(Icons.remove),
                                    onPressed: () => cart.remove(entry.key),
                                  ),
                                  Text('${entry.value}'),
                                  IconButton(
                                    tooltip: 'Увеличить',
                                    icon: const Icon(Icons.add),
                                    onPressed: entry.value >= entry.key.stock
                                        ? null
                                        : () => cart.add(entry.key),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              const Divider(),
              Text(
                'Итого: ${cart.total} ₽',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              const Text('Оформление заказов пока не подключено.'),
            ],
          ),
        ),
      ),
    );
  }
}
