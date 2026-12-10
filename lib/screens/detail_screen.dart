import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/entity.dart';
import '../models/product.dart';
import '../models/brand.dart';
import '../repositories/shop_seed.dart';
import '../state/catalog_notifier.dart';
import '../state/cart_notifier.dart';
import '../widgets/cart_button.dart';

class DetailScreen<T extends Entity> extends StatelessWidget {
  final String backLocation;
  const DetailScreen({super.key, required this.backLocation});
  @override
  Widget build(BuildContext context) {
    final state = context.watch<DetailNotifier<T>>();
    final item = state.item;
    return Scaffold(
      appBar: AppBar(
        actions: const [CartButton()],
        title: const Text('Карточка'),
        leading: IconButton(
          tooltip: 'К списку',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go(backLocation),
        ),
      ),
      body: switch (state.status) {
        LoadStatus.idle ||
        LoadStatus.loading => const Center(child: CircularProgressIndicator()),
        LoadStatus.error => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(state.error ?? 'Ошибка загрузки'),
              TextButton(onPressed: state.load, child: const Text('Повторить')),
            ],
          ),
        ),
        LoadStatus.success =>
          item == null
              ? const Center(child: Text('Запись не найдена'))
              : SingleChildScrollView(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Card(
                        margin: const EdgeInsets.all(24),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.label,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                              const SizedBox(height: 16),
                              Text('ID: ${item.id}'),
                              if (item.isDeleted)
                                Text('Удалено: ${item.deletedAt}'),
                              if (item is Product) ...[
                                Text('Артикул: ${item.sku}'),
                                Text(
                                  'Категория: ${categories[item.categoryId]}',
                                ),
                                Text('Цена: ${item.price} ₽'),
                                Text('В наличии: ${item.stock} шт.'),
                                Text('Год выпуска: ${item.year}'),
                                Text(item.description),
                                if (!item.isDeleted)
                                  FilledButton.icon(
                                    onPressed: item.stock <= 0
                                        ? null
                                        : () => context
                                              .read<CartNotifier>()
                                              .add(item),
                                    icon: const Icon(Icons.add_shopping_cart),
                                    label: const Text('В корзину'),
                                  ),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: () =>
                                      context.go('/brands/${item.brandId}'),
                                  child: Text(
                                    'Бренд: ${seedBrands.where((b) => b.id == item.brandId).map((b) => b.name).firstOrNull ?? item.brandId}',
                                  ),
                                ),
                              ],
                              if (item is Brand) ...[
                                Text('Страна: ${item.country}'),
                                Text('Год основания: ${item.foundedYear}'),
                                if (item.description.isNotEmpty)
                                  Text(item.description),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
      },
    );
  }
}
