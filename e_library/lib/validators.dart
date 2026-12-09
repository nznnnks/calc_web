/// Проверка надёжности пароля: не менее 8 символов, цифра, специальный
/// символ. Используется и при регистрации (по мере ввода), и на сервере.
String? passwordError(String value) {
  if (value.length < 8) return 'Пароль должен быть не короче 8 символов';
  if (!RegExp(r'\d').hasMatch(value)) return 'Пароль должен содержать цифру';
  if (!RegExp(r'[^A-Za-z0-9\s]').hasMatch(value)) {
    return 'Пароль должен содержать специальный символ';
  }
  return null;
}

bool passwordHasDigit(String value) => RegExp(r'\d').hasMatch(value);
bool passwordHasSpecial(String value) =>
    RegExp(r'[^A-Za-z0-9\s]').hasMatch(value);

String? validateValue(String value, {bool number = false, bool email = false}) {
  final text = value.trim();
  if (text.isEmpty) return 'Обязательное поле';
  if (text.length > 160) return 'Не более 160 символов';
  if (number &&
      (int.tryParse(text) == null ||
          int.parse(text) < 1 ||
          int.parse(text) > 10000000)) {
    return 'Введите целое число от 1 до 10 000 000';
  }
  if (email && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
    return 'Некорректная почта';
  }
  return null;
}
