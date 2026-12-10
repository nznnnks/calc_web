import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../models/product.dart';
import '../models/brand.dart';
import '../models/entity.dart';
import '../models/catalog_query.dart';
import '../repositories/shop_seed.dart';
import '../state/catalog_notifier.dart';
import '../state/cart_notifier.dart';
import '../widgets/cart_button.dart';
import '../widgets/debounced_search.dart';
import '../widgets/entity_table.dart';
import '../widgets/pagination_bar.dart';

class CatalogScreen<T extends Entity> extends StatelessWidget {
  final bool brands;
  final Uri uri;
  const CatalogScreen({super.key, required this.brands, required this.uri});
  String get path => brands ? '/brands' : '/products';
  void _navigate(BuildContext context, CatalogQuery q) =>
      context.go(q.location(path));

  Future<bool> _confirm(BuildContext context, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Подтверждение'),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _act(BuildContext context, T item, EntityAction action) async {
    final notifier = context.read<CatalogNotifier<T>>();
    if (action != EntityAction.restore &&
        !await _confirm(
          context,
          action == EntityAction.hardDelete
              ? 'Удалить «${item.label}» навсегда?'
              : 'Переместить «${item.label}» в удалённые?',
        )) {
      return;
    }
    if (context.mounted) await notifier.act(item.id, action);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CatalogNotifier<T>>();
    final q = state.query;
    if (state.status == LoadStatus.success &&
        CatalogQuery.fromUri(uri, brands: brands).page != q.page) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted && GoRouterState.of(context).uri == uri) {
          Router.neglect(context, () => context.go(q.location(path)));
        }
      });
    }
    void sort(String field) => _navigate(
      context,
      q.copyWith(
        sortField: field,
        sortAscending: q.sortField == field ? !q.sortAscending : true,
      ),
    );
    final columns = brands
        ? <TableColumnSpec<T>>[
            TableColumnSpec(
              label: 'Бренд',
              sortField: 'name',
              build: (e) => _link(context, e),
            ),
            TableColumnSpec(
              label: 'Страна',
              sortField: 'country',
              build: (e) => Text((e as Brand).country),
            ),
            TableColumnSpec(
              label: 'Основан',
              sortField: 'foundedYear',
              numeric: true,
              build: (e) => Text('${(e as Brand).foundedYear}'),
            ),
          ]
        : <TableColumnSpec<T>>[
            TableColumnSpec(
              label: 'Товар',
              sortField: 'title',
              build: (e) => _link(context, e),
            ),
            TableColumnSpec(
              label: 'Артикул',
              build: (e) => Text((e as Product).sku),
            ),
            TableColumnSpec(
              label: 'Цена',
              sortField: 'price',
              numeric: true,
              build: (e) => Text('${(e as Product).price} ₽'),
            ),
            TableColumnSpec(
              label: 'В наличии',
              sortField: 'stock',
              numeric: true,
              build: (e) => Text('${(e as Product).stock}'),
            ),
            TableColumnSpec(
              label: 'Год',
              sortField: 'year',
              numeric: true,
              build: (e) => Text('${(e as Product).year}'),
            ),
          ];
    return Scaffold(
      appBar: AppBar(
        title: Text(
          MediaQuery.sizeOf(context).width < 600
              ? 'ROLL'
              : brands
              ? 'ROLL · Бренды'
              : 'ROLL · Снаряжение',
        ),
        actions: [
          TextButton(
            onPressed: () => context.go('/products'),
            child: const Text('Товары'),
          ),
          TextButton(
            onPressed: () => context.go('/brands'),
            child: const Text('Бренды'),
          ),
          const CartButton(),
          const SizedBox(width: 12),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .42,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      brands
                          ? 'Бренды для скейтбординга'
                          : 'Каталог снаряжения',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    DebouncedSearch(
                      value: q.search,
                      hint: brands
                          ? 'Поиск по бренду или стране'
                          : 'Поиск по названию или артикулу',
                      onChanged: (value) =>
                          _navigate(context, q.copyWith(search: value)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!brands) ...[
                          _select<int>(
                            'Категория',
                            q.categoryId,
                            categories,
                            (v) =>
                                _navigate(context, q.copyWith(categoryId: v)),
                          ),
                          _select<int>('Бренд', q.brandId, {
                            for (final b in seedBrands) b.id: b.name,
                          }, (v) => _navigate(context, q.copyWith(brandId: v))),
                          _number(
                            context,
                            'Цена от',
                            q.priceFrom,
                            (v) => q.copyWith(priceFrom: v),
                          ),
                          _number(
                            context,
                            'Цена до',
                            q.priceTo,
                            (v) => q.copyWith(priceTo: v),
                          ),
                        ] else
                          _select<String>('Страна', q.country, {
                            for (final c
                                in seedBrands.map((b) => b.country).toSet())
                              c: c,
                          }, (v) => _navigate(context, q.copyWith(country: v))),
                        SizedBox(
                          width: 225,
                          child: SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Показать удалённые'),
                            value: q.includeDeleted,
                            onChanged: (v) => _navigate(
                              context,
                              q.copyWith(includeDeleted: v),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _navigate(
                            context,
                            CatalogQuery(sortField: brands ? 'name' : 'title'),
                          ),
                          child: const Text('Сбросить фильтры'),
                        ),
                      ],
                    ),
                    if (q.priceFrom != null &&
                        q.priceTo != null &&
                        q.priceFrom! > q.priceTo!)
                      const Text(
                        'Начальная цена выше конечной: проверьте диапазон.',
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (q.search.isNotEmpty)
                          Chip(label: Text('Поиск: ${q.search}')),
                        if (q.categoryId != null)
                          Chip(
                            label: Text(
                              'Категория: ${categories[q.categoryId] ?? q.categoryId}',
                            ),
                          ),
                        if (q.brandId != null)
                          Chip(
                            label: Text(
                              'Бренд: ${seedBrands.where((b) => b.id == q.brandId).map((b) => b.name).firstOrNull ?? q.brandId}',
                            ),
                          ),
                        if (q.priceFrom != null)
                          Chip(label: Text('От ${q.priceFrom} ₽')),
                        if (q.priceTo != null)
                          Chip(label: Text('До ${q.priceTo} ₽')),
                        if (q.country != null)
                          Chip(label: Text('Страна: ${q.country}')),
                        if (q.includeDeleted)
                          const Chip(label: Text('С удалёнными')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (state.hasSelection)
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Выбрано: ${state.selected.length}'),
                  TextButton.icon(
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Удалить выбранные'),
                    onPressed: state.busy
                        ? null
                        : () async {
                            if (await _confirm(
                                  context,
                                  'Переместить выбранные записи в удалённые?',
                                ) &&
                                context.mounted) {
                              await state.deleteSelected();
                            }
                          },
                  ),
                ],
              ),
            if (state.error != null && state.status != LoadStatus.error)
              Text(
                state.error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            Expanded(
              child: switch (state.status) {
                LoadStatus.idle || LoadStatus.loading => const Center(
                  child: CircularProgressIndicator(),
                ),
                LoadStatus.error => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(state.error ?? 'Ошибка загрузки'),
                      TextButton(
                        onPressed: state.load,
                        child: const Text('Повторить'),
                      ),
                    ],
                  ),
                ),
                LoadStatus.success =>
                  state.result.items.isEmpty
                      ? const Center(
                          child: Text(
                            'Ничего не найдено. Измените условия поиска.',
                          ),
                        )
                      : EntityTable<T>(
                          columns: columns,
                          items: state.result.items,
                          idOf: (e) => e.id,
                          selected: state.selected,
                          onToggleSelect: state.busy
                              ? null
                              : state.toggleSelection,
                          sortField: q.sortField,
                          sortAscending: q.sortAscending,
                          onSort: sort,
                          actions: (e) => [
                            if (e is Product && !e.isDeleted)
                              IconButton(
                                tooltip: 'Добавить в корзину',
                                icon: const Icon(Icons.add_shopping_cart),
                                onPressed: e.stock <= 0
                                    ? null
                                    : () => context.read<CartNotifier>().add(e),
                              ),
                            if (e.isDeleted)
                              IconButton(
                                tooltip: 'Восстановить',
                                icon: const Icon(Icons.restore),
                                onPressed: state.busy
                                    ? null
                                    : () => _act(
                                        context,
                                        e,
                                        EntityAction.restore,
                                      ),
                              )
                            else
                              IconButton(
                                tooltip: 'Логическое удаление',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: state.busy
                                    ? null
                                    : () => _act(
                                        context,
                                        e,
                                        EntityAction.softDelete,
                                      ),
                              ),
                            IconButton(
                              tooltip: 'Удалить навсегда',
                              icon: const Icon(Icons.delete_forever),
                              onPressed: state.busy
                                  ? null
                                  : () => _act(
                                      context,
                                      e,
                                      EntityAction.hardDelete,
                                    ),
                            ),
                          ],
                        ),
              },
            ),
            if (state.status == LoadStatus.success)
              PaginationBar<T>(
                result: state.result,
                onPage: (v) => _navigate(context, q.copyWith(page: v)),
                onSize: (v) => _navigate(context, q.copyWith(size: v)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _link(BuildContext context, T e) => TextButton(
    onPressed: () => context.go(
      Uri(
        path: '$path/${e.id}',
        queryParameters: uri.queryParameters,
      ).toString(),
    ),
    child: Text('${e.label}${e.isDeleted ? ' (удалено)' : ''}'),
  );

  Widget _select<V>(
    String label,
    V? value,
    Map<V, String> values,
    ValueChanged<V?> changed,
  ) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<V>(
      key: ValueKey('$label:$value'),
      isExpanded: true,
      initialValue: values.containsKey(value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<V>(child: const Text('Все')),
        for (final e in values.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: changed,
    ),
  );

  Widget _number(
    BuildContext context,
    String label,
    int? value,
    CatalogQuery Function(int?) change,
  ) => SizedBox(
    width: 125,
    child: TextFormField(
      key: ValueKey('$label:$value'),
      initialValue: value?.toString() ?? '',
      keyboardType: TextInputType.number,
      decoration: InputDecoration(labelText: label, helperText: 'Enter'),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (v) =>
          v != null &&
              v.isNotEmpty &&
              (int.tryParse(v) == null || int.parse(v) < 0)
          ? 'Введите цену'
          : null,
      onFieldSubmitted: (v) {
        final parsed = int.tryParse(v.trim());
        if (v.trim().isEmpty || (parsed != null && parsed >= 0)) {
          _navigate(context, change(parsed));
        }
      },
    ),
  );
}
