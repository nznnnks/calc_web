import 'package:material_ui/material_ui.dart';

import '../ui/breakpoints.dart';

class TableColumnSpec<T> {
  final String label;
  final String? sortField;
  final bool numeric;
  final Widget Function(T) build;
  const TableColumnSpec({
    required this.label,
    required this.build,
    this.sortField,
    this.numeric = false,
  });
}

class EntityTable<T> extends StatelessWidget {
  final List<TableColumnSpec<T>> columns;
  final List<T> items;
  final int Function(T) idOf;
  final Set<int> selected;
  final ValueChanged<int>? onToggleSelect;
  final String? sortField;
  final bool sortAscending;
  final ValueChanged<String>? onSort;
  final List<Widget> Function(T)? actions;
  const EntityTable({
    super.key,
    required this.columns,
    required this.items,
    required this.idOf,
    this.selected = const {},
    this.onToggleSelect,
    this.sortField,
    this.sortAscending = true,
    this.onSort,
    this.actions,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (!Breakpoints.of(context).usesTables) {
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (onToggleSelect != null)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Выбрать запись'),
                        value: selected.contains(idOf(item)),
                        onChanged: (_) => onToggleSelect!(idOf(item)),
                      ),
                    for (final column in columns)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              column.label,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            column.build(item),
                          ],
                        ),
                      ),
                    if (actions != null) Wrap(children: actions!(item)),
                  ],
                ),
              ),
            );
          },
        );
      }
      final index = columns.indexWhere((c) => c.sortField == sortField);
      return SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            sortColumnIndex: index < 0 ? null : index,
            sortAscending: sortAscending,
            columns: [
              for (final c in columns)
                DataColumn(
                  label: Text(c.label),
                  numeric: c.numeric,
                  onSort: c.sortField == null || onSort == null
                      ? null
                      : (_, _) => onSort!(c.sortField!),
                ),
              if (actions != null) const DataColumn(label: Text('Действия')),
            ],
            rows: [
              for (final item in items)
                DataRow(
                  selected: selected.contains(idOf(item)),
                  onSelectChanged: onToggleSelect == null
                      ? null
                      : (_) => onToggleSelect!(idOf(item)),
                  cells: [
                    for (final c in columns) DataCell(c.build(item)),
                    if (actions != null)
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: actions!(item),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    },
  );
}
