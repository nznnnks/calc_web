import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../auth/roles.dart';

/// Экран отказа при попытке открыть чужой адрес вручную (пункт 9) или при
/// получении 403 от сервера (пункт 12).
class DeniedScreen extends StatelessWidget {
  const DeniedScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final home = homeForRole(context.read<AuthController>().user?.role);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 64, color: Colors.redAccent),
            const SizedBox(height: 16),
            Text(
              'Доступ запрещён',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text('У вашей роли нет прав на этот раздел.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go(home),
              child: const Text('На главную'),
            ),
          ],
        ),
      ),
    );
  }
}
