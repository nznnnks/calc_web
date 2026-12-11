import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../auth/auth_controller.dart';
import '../repositories/api_repository.dart' show ApiFailure;
import '../ui/breakpoints.dart';
import '../validators.dart';

class RegisterScreen extends StatefulWidget {
  final String? redirect;
  const RegisterScreen({super.key, this.redirect});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  Map<String, String> _serverErrors = {};

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _serverErrors = {};
    });
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthController>().register(
        _username.text.trim(),
        _password.text,
        _name.text.trim(),
      );
      if (!mounted) return;
      context.go(
        Uri(
          path: '/login',
          queryParameters: widget.redirect == null
              ? null
              : {'redirect': widget.redirect!},
        ).toString(),
      );
    } on ApiFailure catch (e) {
      if (mounted) {
        setState(() {
          if (e.fields.isEmpty) {
            _error = e.message;
          } else {
            _serverErrors = e.fields;
            _form.currentState!.validate();
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Не удалось зарегистрироваться: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final password = _password.text;
    final checks = [
      ('Не менее 8 символов', password.length >= 8),
      ('Есть цифра', passwordHasDigit(password)),
      ('Есть специальный символ', passwordHasSpecial(password)),
    ];
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: Breakpoints.of(context).padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Breakpoints.of(context).formMaxWidth,
            ),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Регистрация',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (_error != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      TextFormField(
                        controller: _name,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          labelText: 'Имя',
                          border: const OutlineInputBorder(),
                          errorText: _serverErrors['name'],
                        ),
                        validator: (v) => validateValue(v ?? ''),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _username,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          labelText: 'Имя пользователя',
                          border: const OutlineInputBorder(),
                          errorText: _serverErrors['username'],
                        ),
                        validator: (v) => validateValue(v ?? ''),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _password,
                        enabled: !_busy,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: 'Пароль',
                          border: const OutlineInputBorder(),
                          errorText: _serverErrors['password'],
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility
                                  : Icons.visibility_off,
                            ),
                          ),
                        ),
                        // Проверка выполняется по мере ввода, а не только по
                        // нажатию кнопки: каждый символ пересчитывает чеклист.
                        onChanged: (_) => setState(() {}),
                        validator: (v) => passwordError(v ?? ''),
                      ),
                      const SizedBox(height: 12),
                      for (final (label, ok) in checks)
                        Row(
                          children: [
                            Icon(
                              ok ? Icons.check_circle : Icons.radio_button_unchecked,
                              size: 18,
                              color: ok ? Colors.green : Colors.grey,
                            ),
                            const SizedBox(width: 8),
                            Text(label),
                          ],
                        ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _confirm,
                        enabled: !_busy,
                        obscureText: _obscure,
                        decoration: const InputDecoration(
                          labelText: 'Повторите пароль',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Обязательное поле';
                          if (v != _password.text) return 'Пароли не совпадают';
                          return null;
                        },
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? 'Создание…' : 'Зарегистрироваться'),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => context.go(
                                Uri(
                                  path: '/login',
                                  queryParameters: widget.redirect == null
                                      ? null
                                      : {'redirect': widget.redirect!},
                                ).toString(),
                              ),
                        child: const Text('Уже есть аккаунт? Войти'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
