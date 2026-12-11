import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../repositories/api_repository.dart';
import '../ui/breakpoints.dart';

/// Просмотр статистики (только администратор).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _data = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<ApiRepository>().stats();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            TextButton(onPressed: _load, child: const Text('Повторить')),
          ],
        ),
      );
    }
    final cards = [
      ('Товары', _data['products']),
      ('Удалённые товары', _data['products_deleted']),
      ('Бренды', _data['brands']),
      ('Категории', _data['categories']),
      ('Поставщики', _data['suppliers']),
      ('Покупатели', _data['customers']),
      ('Активные заказы', _data['orders_active']),
      ('Закрытые заказы', _data['orders_closed']),
    ];
    final size = Breakpoints.of(context);
    return GridView.count(
      crossAxisCount: size.statColumns,
      padding: size.insets(context),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: switch (size) {
        ScreenSize.mobile => 2.2,
        ScreenSize.tablet => 1.8,
        ScreenSize.desktop => 1.5,
        ScreenSize.wide => 1.5,
      },
      children: [
        for (final (label, value) in cards)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$value',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(label, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
