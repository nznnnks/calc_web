import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../repositories/api_repository.dart';
import '../ui/breakpoints.dart';

String orderStatusLabel(String status) =>
    status == 'active' ? 'Активен' : 'Закрыт';

String formatDue(String iso) {
  final dt = DateTime.tryParse(iso);
  if (dt == null) return iso;
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Просмотр собственных заказов покупателем + продление срока.
class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});
  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  List<Map<String, dynamic>> _products = [];
  final _busy = <String>{};
  String? _productId;
  int _days = 7;
  bool _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadProducts();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await context.read<ApiRepository>().orders();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _loadProducts() async {
    try {
      final products = await context
          .read<ApiRepository>()
          .references('products');
      if (!mounted) return;
      setState(() => _products = products);
    } catch (_) {
      // справочник товаров не критичен для списка заказов
    }
  }

  Future<void> _create() async {
    if (_productId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите товар')));
      return;
    }
    setState(() => _creating = true);
    try {
      await context.read<ApiRepository>().placeOrder(_productId!, days: _days);
      if (mounted) {
        setState(() => _productId = null);
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _extend(String id) async {
    setState(() => _busy.add(id));
    try {
      await context.read<ApiRepository>().extendOrder(id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Срок продлён на 7 дней')),
        );
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Widget _createForm() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton<String>(
              value: _productId,
              hint: const Text('Товар'),
              items: [
                for (final p in _products)
                  DropdownMenuItem(
                    value: '${p['id']}',
                    child: Text('${p['name'] ?? ''}'),
                  ),
              ],
              onChanged: _creating
                  ? null
                  : (v) => setState(() => _productId = v),
            ),
            DropdownButton<int>(
              value: _days,
              items: [
                for (final d in [7, 14, 30])
                  DropdownMenuItem(value: d, child: Text('$d дн.')),
              ],
              onChanged: _creating
                  ? null
                  : (v) => setState(() => _days = v ?? 7),
            ),
            FilledButton.icon(
              onPressed: _creating ? null : _create,
              icon: const Icon(Icons.add_shopping_cart),
              label: Text(_creating ? 'Создание…' : 'Оформить заказ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = Breakpoints.of(context).insets(context);
    return ListView(
      padding: padding,
      children: [
        _createForm(),
        const SizedBox(height: 16),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Повторить')),
              ],
            ),
          )
        else if (_items.isEmpty)
          const Center(child: Text('У вас пока нет заказов'))
        else if (Breakpoints.of(context).usesTables)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Товар')),
                DataColumn(label: Text('Срок')),
                DataColumn(label: Text('Статус')),
                DataColumn(label: Text('Действия')),
              ],
              rows: [
                for (final o in _items)
                  DataRow(
                    cells: [
                      DataCell(Text('${o['product_name'] ?? ''}')),
                      DataCell(Text(formatDue('${o['due'] ?? ''}'))),
                      DataCell(Text(orderStatusLabel('${o['status'] ?? ''}'))),
                      DataCell(
                        o['status'] == 'active'
                            ? FilledButton.tonal(
                                onPressed: _busy.contains(o['id'])
                                    ? null
                                    : () => _extend('${o['id']}'),
                                child: const Text('Продлить'),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
              ],
            ),
          )
        else
          for (final o in _items)
            Card(
              child: ListTile(
                title: Text('${o['product_name'] ?? ''}'),
                subtitle: Text(
                  'Срок: ${formatDue('${o['due'] ?? ''}')}\n'
                  'Статус: ${orderStatusLabel('${o['status'] ?? ''}')}',
                ),
                isThreeLine: true,
                trailing: o['status'] == 'active'
                    ? FilledButton.tonal(
                        onPressed: _busy.contains(o['id'])
                            ? null
                            : () => _extend('${o['id']}'),
                        child: const Text('Продлить'),
                      )
                    : null,
              ),
            ),
      ],
    );
  }
}

/// Оформление и закрытие заказов менеджером.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _customers = [];
  List<Map<String, dynamic>> _products = [];
  final _busy = <String>{};
  bool _creating = false;
  String? _customerId;
  String? _productId;
  int _days = 7;

  @override
  void initState() {
    super.initState();
    _load();
    _loadRefs();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await context.read<ApiRepository>().orders();
      if (!mounted) return;
      setState(() {
        _orders = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _loadRefs() async {
    try {
      final api = context.read<ApiRepository>();
      final customers = await api.customers();
      final products = await api.references('products');
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _products = products;
      });
    } catch (_) {
      // справочники не критичны для отображения списка
    }
  }

  String _name(Map<String, dynamic> r) => '${r['name'] ?? ''}';

  Future<void> _create() async {
    if (_customerId == null || _productId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Выберите покупателя и товар')));
      return;
    }
    setState(() => _creating = true);
    try {
      await context
          .read<ApiRepository>()
          .createOrder(_customerId!, _productId!, days: _days);
      if (mounted) {
        setState(() {
          _customerId = null;
          _productId = null;
        });
        await _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _close(String id) async {
    setState(() => _busy.add(id));
    try {
      await context.read<ApiRepository>().closeOrder(id);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _extend(String id) async {
    setState(() => _busy.add(id));
    try {
      await context.read<ApiRepository>().extendOrder(id);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: Breakpoints.of(context).insets(context),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                DropdownButton<String>(
                  value: _customerId,
                  hint: const Text('Покупатель'),
                  items: [
                    for (final c in _customers)
                      DropdownMenuItem(
                        value: '${c['id']}',
                        child: Text('${c['name'] ?? c['username']}'),
                      ),
                  ],
                  onChanged: _creating
                      ? null
                      : (v) => setState(() => _customerId = v),
                ),
                DropdownButton<String>(
                  value: _productId,
                  hint: const Text('Товар'),
                  items: [
                    for (final p in _products)
                      DropdownMenuItem(
                        value: '${p['id']}',
                        child: Text(_name(p)),
                      ),
                  ],
                  onChanged: _creating
                      ? null
                      : (v) => setState(() => _productId = v),
                ),
                DropdownButton<int>(
                  value: _days,
                  items: [
                    for (final d in [7, 14, 30])
                      DropdownMenuItem(value: d, child: Text('$d дн.')),
                  ],
                  onChanged: _creating
                      ? null
                      : (v) => setState(() => _days = v ?? 7),
                ),
                FilledButton.icon(
                  onPressed: _creating ? null : _create,
                  icon: const Icon(Icons.add),
                  label: Text(_creating ? 'Создание…' : 'Оформить заказ'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (_loading)
          const Center(child: CircularProgressIndicator())
        else if (_error != null)
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!),
                TextButton(onPressed: _load, child: const Text('Повторить')),
              ],
            ),
          )
        else if (_orders.isEmpty)
          const Center(child: Text('Заказов нет'))
        else if (Breakpoints.of(context).usesTables)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columns: const [
                DataColumn(label: Text('Товар')),
                DataColumn(label: Text('Покупатель')),
                DataColumn(label: Text('Срок')),
                DataColumn(label: Text('Статус')),
                DataColumn(label: Text('Действия')),
              ],
              rows: [
                for (final o in _orders)
                  DataRow(
                    cells: [
                      DataCell(Text('${o['product_name'] ?? ''}')),
                      DataCell(Text('${o['customer_name'] ?? ''}')),
                      DataCell(
                        Text(formatDue(o['due']?.toString() ?? '')),
                      ),
                      DataCell(
                        Text(
                          orderStatusLabel(o['status']?.toString() ?? ''),
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (o['status'] == 'active') ...[
                              IconButton(
                                tooltip: 'Продлить',
                                onPressed: _busy.contains(o['id'])
                                    ? null
                                    : () => _extend('${o['id']}'),
                                icon: const Icon(Icons.more_time),
                              ),
                              IconButton(
                                tooltip: 'Закрыть',
                                onPressed: _busy.contains(o['id'])
                                    ? null
                                    : () => _close('${o['id']}'),
                                icon: const Icon(Icons.check_circle_outline),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          )
        else
          for (final o in _orders)
            Card(
              child: ListTile(
                title: Text('${o['product_name'] ?? ''}'),
                subtitle: Text(
                  'Покупатель: ${o['customer_name'] ?? ''}\n'
                  'Срок: ${formatDue(o['due']?.toString() ?? '')} · '
                  '${orderStatusLabel(o['status']?.toString() ?? '')}',
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (o['status'] == 'active') ...[
                      IconButton(
                        tooltip: 'Продлить',
                        onPressed: _busy.contains(o['id'])
                            ? null
                            : () => _extend('${o['id']}'),
                        icon: const Icon(Icons.more_time),
                      ),
                      IconButton(
                        tooltip: 'Закрыть',
                        onPressed: _busy.contains(o['id'])
                            ? null
                            : () => _close('${o['id']}'),
                        icon: const Icon(Icons.check_circle_outline),
                      ),
                    ],
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
