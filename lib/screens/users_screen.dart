import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../auth/roles.dart';
import '../repositories/api_repository.dart';

/// Управление пользователями и ролями (только администратор).
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  final _saving = <String>{};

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
      final items = await context.read<ApiRepository>().users();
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

  Future<void> _changeRole(Map<String, dynamic> user, String role) async {
    if (user['role'] == role) return;
    setState(() => _saving.add('${user['id']}'));
    try {
      await context
          .read<ApiRepository>()
          .updateUser('${user['id']}', role: role);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _saving.remove('${user['id']}'));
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final u in _items)
          Card(
            child: ListTile(
              leading: const Icon(Icons.person),
              title: Text('${u['name'] ?? u['username']}'),
              subtitle: Text('@${u['username']}'),
              trailing: DropdownButton<String>(
                value: '${u['role']}',
                items: [
                  for (final entry in roleLabels.entries)
                    DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                ],
                onChanged: _saving.contains('${u['id']}')
                    ? null
                    : (v) => _changeRole(u, v ?? 'customer'),
              ),
            ),
          ),
      ],
    );
  }
}
