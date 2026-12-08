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
