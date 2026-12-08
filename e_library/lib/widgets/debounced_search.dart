import 'dart:async';

import 'package:material_ui/material_ui.dart';

class DebouncedSearch extends StatefulWidget {
  final String value, hint;
  final ValueChanged<String> onChanged;
  const DebouncedSearch({
    super.key,
    required this.value,
    required this.hint,
    required this.onChanged,
  });
  @override
  State<DebouncedSearch> createState() => _DebouncedSearchState();
}

class _DebouncedSearchState extends State<DebouncedSearch> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  Timer? _timer;
  @override
  void didUpdateWidget(covariant DebouncedSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _timer?.cancel();
      if (_controller.text != widget.value) _controller.text = widget.value;
    }
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _controller,
    decoration: InputDecoration(
      labelText: widget.hint,
      prefixIcon: const Icon(Icons.search),
      border: const OutlineInputBorder(),
    ),
    onChanged: (value) {
      _timer?.cancel();
      _timer = Timer(
        const Duration(milliseconds: 350),
        () => widget.onChanged(value),
      );
    },
  );
  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }
}
