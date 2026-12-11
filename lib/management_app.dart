import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import 'shop_database.dart';
import 'validators.dart';
import 'auth/auth_controller.dart';
import 'auth/roles.dart';
import 'repositories/api_repository.dart' show ApiFailure;
import 'ui/breakpoints.dart';

class ManagementApp extends StatelessWidget {
  ManagementApp({super.key});
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/products'),
      GoRoute(
        path: '/:type',
        builder: (c, s) =>
            ManagementList(type: s.pathParameters['type']!, uri: s.uri),
      ),
      GoRoute(
        path: '/:type/new',
        builder: (c, s) => RecordForm(type: s.pathParameters['type']!),
      ),
      GoRoute(
        path: '/:type/:id/edit',
        builder: (c, s) => RecordForm(
          type: s.pathParameters['type']!,
          id: s.pathParameters['id'],
        ),
      ),
      GoRoute(
        path: '/:type/:id',
        builder: (c, s) => RecordDetail(
          type: s.pathParameters['type']!,
          id: s.pathParameters['id']!,
        ),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => ShopDatabase(),
    child: MaterialApp.router(
      title: 'ROLL — управление каталогом',
      routerConfig: router,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff193b30)),
      ),
    ),
  );
}

List<String> fieldsFor(String type) => switch (type) {
  'products' => [
    'name',
    'sku',
    'price',
    'stock',
    'supplier',
    'brands',
    'categories',
  ],
  'brands' => ['name', 'country', 'year', 'supplier'],
  'categories' => ['name', 'description'],
  'suppliers' => ['name', 'email', 'phone'],
  _ => ['name', 'email', 'phone', 'cardNumber', 'cardPoints'],
};
const labels = {
  'name': 'Название / имя',
  'sku': 'Артикул',
  'price': 'Цена',
  'stock': 'Количество',
  'supplier': 'Поставщик',
  'brands': 'Бренды',
  'categories': 'Категории',
  'country': 'Страна',
  'year': 'Год основания',
  'description': 'Описание',
  'email': 'Электронная почта',
  'phone': 'Телефон',
  'cardNumber': 'Номер карты клиента',
  'cardPoints': 'Баллы карты',
};
bool isNumeric(String field) =>
    ['price', 'stock', 'year', 'cardPoints'].contains(field);
bool isRelation(String field) =>
    ['supplier', 'brands', 'categories'].contains(field);

class ManagementList extends StatefulWidget {
  final String type;
  final Uri uri;
  const ManagementList({super.key, required this.type, required this.uri});
  @override
  State<ManagementList> createState() => _ManagementListState();
}

class _ManagementListState extends State<ManagementList> {
  final selected = <String>{};
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<ShopDatabase>().loadPage(
        widget.type,
        widget.uri.queryParameters,
      );
      context.read<ShopDatabase>().references().catchError((Object e) {});
    });
  }

  void change(String key, String value) {
    final params = {...widget.uri.queryParameters, key: value};
    if (key != 'page') params['page'] = '1';
    context.go(
      Uri(path: '/${widget.type}', queryParameters: params).toString(),
    );
  }

  @override
  void didUpdateWidget(ManagementList old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) {
      selected.clear();
      timer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<ShopDatabase>().loadPage(
            widget.type,
            widget.uri.queryParameters,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> action(
    List<String> ids, {
    bool hard = false,
    bool restore = false,
  }) async {
    if (!restore) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(hard ? 'Удалить навсегда?' : 'Удалить выбранные записи?'),
          content: Text('Количество: ${ids.length}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Удалить'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    try {
      await context.read<ShopDatabase>().remove(
        widget.type,
        ids,
        hard: hard,
        restore: restore,
      );
      if (mounted) setState(selected.clear);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<ShopDatabase>();
    final role = context.watch<AuthController>().user?.role;
    final canManageRole = canManage(role);
    final isAdminRole = isAdmin(role);
    final type = widget.type;
    if (!entityNames.containsKey(type)) {
      return const Scaffold(body: Center(child: Text('Страница не найдена')));
    }
    final q = widget.uri.queryParameters;
    final search = q['search'] ?? '';
    final include = q['deleted'] == 'true';
    final filter = q['filter'] ?? '';
    final field = q['field'] ?? 'name';
    final sort = q['sort'] ?? 'name';
    final descending = q['desc'] == 'true';
    final rows = db.current;
    final size = db.size;
    final pages = (db.total / size).ceil().clamp(1, 100000);
    final page = db.page;
    final visible = rows;
    final fields = fieldsFor(type)
        .where((f) => !isRelation(f) && !f.startsWith('card'))
        .take(4)
        .toList();
    Widget name(ShopRecord r) => TextButton(
      onPressed: () => context.go('/$type/${r.id}'),
      child: Text('${r.name}${r.deleted ? ' (удалено)' : ''}'),
    );
    // Если строка отмечена вместе с другими, действие применяется ко всем
    // выделенным, а не только к строке, на чью кнопку нажали.
    List<String> idsOf(ShopRecord r) =>
        selected.contains(r.id) && selected.length > 1
        ? selected.toList()
        : [r.id];
    List<Widget> actions(ShopRecord r) => [
      if (canManageRole)
        IconButton(
          tooltip: 'Изменить',
          onPressed: () => context.go('/$type/${r.id}/edit'),
          icon: const Icon(Icons.edit),
        ),
      if (canManageRole && !r.deleted)
        IconButton(
          tooltip: 'Удалить',
          onPressed: () => action(idsOf(r)),
          icon: const Icon(Icons.delete_outline),
        ),
      if (isAdminRole && r.deleted)
        IconButton(
          tooltip: 'Восстановить',
          onPressed: () => action(idsOf(r), restore: true),
          icon: const Icon(Icons.restore),
        ),
      if (isAdminRole)
        IconButton(
          tooltip: 'Удалить навсегда',
          onPressed: () => action(idsOf(r), hard: true),
          icon: const Icon(Icons.delete_forever),
        ),
    ];
    return ResponsiveContent(
      child: Column(
          children: [
            if (db.notice != null) Text(db.notice!),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .4,
              ),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        if (type == 'products') ...[
                          for (final relation in ['supplierId', 'categoryId'])
                            DropdownButton<String>(
                              value: (q[relation] ?? '').isEmpty
                                  ? null
                                  : q[relation],
                              hint: Text(
                                relation == 'supplierId'
                                    ? 'Поставщик'
                                    : 'Категория',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Все'),
                                ),
                                for (final r
                                    in db.rows[relation == 'supplierId'
                                        ? 'suppliers'
                                        : 'categories']!)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text(r.name),
                                  ),
                              ],
                              onChanged: (v) => change(relation, v ?? ''),
                            ),
                          SizedBox(
                            width: 130,
                            child: TextFormField(
                              initialValue: q['priceFrom'] ?? '',
                              decoration: const InputDecoration(
                                labelText: 'Цена от (Enter)',
                              ),
                              keyboardType: TextInputType.number,
                              onFieldSubmitted: (v) => change('priceFrom', v),
                            ),
                          ),
                        ],
                        if (canManageRole)
                          FilledButton.icon(
                            onPressed: () => context.go('/$type/new'),
                            icon: const Icon(Icons.add),
                            label: const Text('Создать'),
                          ),
                        SizedBox(
                          width: 230,
                          child: TextFormField(
                            key: ValueKey('search:$search'),
                            initialValue: search,
                            decoration: const InputDecoration(
                              labelText: 'Поиск',
                            ),
                            onChanged: (v) {
                              timer?.cancel();
                              timer = Timer(
                                const Duration(milliseconds: 350),
                                () => change('search', v),
                              );
                            },
                          ),
                        ),
                        DropdownButton<String>(
                          value: fieldsFor(type).contains(field)
                              ? field
                              : 'name',
                          items: [
                            for (final f in fieldsFor(type))
                              DropdownMenuItem(
                                value: f,
                                child: Text(labels[f]!),
                              ),
                          ],
                          onChanged: (v) => change('field', v!),
                        ),
                        SizedBox(
                          width: 180,
                          child: TextFormField(
                            key: ValueKey('filter:$filter'),
                            initialValue: filter,
                            decoration: const InputDecoration(
                              labelText: 'Фильтр (Enter)',
                            ),
                            onFieldSubmitted: (v) => change('filter', v),
                          ),
                        ),
                        if (canManageRole)
                          FilterChip(
                            label: const Text('Показать удалённые'),
                            selected: include,
                            onSelected: (v) => change('deleted', '$v'),
                          ),
                        TextButton(
                          onPressed: () => context.go('/$type'),
                          child: const Text('Сбросить'),
                        ),
                      ],
                    ),
                    if (search.isNotEmpty || filter.isNotEmpty)
                      Text(
                        'Поиск: $search · ${labels[field] ?? field}: $filter',
                      ),
                    if (selected.isNotEmpty)
                      TextButton(
                        onPressed: () => action(selected.toList()),
                        child: Text('Удалить выбранные (${selected.length})'),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: db.loading
                  ? const Center(child: CircularProgressIndicator())
                  : db.error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(db.error!),
                          TextButton(
                            onPressed: db.load,
                            child: const Text('Повторить'),
                          ),
                        ],
                      ),
                    )
                  : visible.isEmpty
                  ? const Center(child: Text('Ничего не найдено'))
                  : !Breakpoints.of(context).usesTables
                  ? ListView(
                      children: [
                        for (final r in visible)
                          Card(
                            child: Column(
                              children: [
                                if (canManageRole)
                                  CheckboxListTile(
                                    value: selected.contains(r.id),
                                    onChanged: (v) => setState(
                                      () => v == true
                                          ? selected.add(r.id)
                                          : selected.remove(r.id),
                                    ),
                                    title: name(r),
                                  )
                                else
                                  ListTile(title: name(r)),
                                for (final f in fields.skip(1))
                                  Text('${labels[f]}: ${r.data[f] ?? ''}'),
                                Wrap(children: actions(r)),
                              ],
                            ),
                          ),
                      ],
                    )
                  : SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          sortColumnIndex: fields.contains(sort)
                              ? fields.indexOf(sort)
                              : 0,
                          sortAscending: !descending,
                          columns: [
                            for (final f in fields)
                              DataColumn(
                                label: Text(labels[f]!),
                                onSort: (_, ascending) {
                                  context.go(
                                    Uri(
                                      path: '/$type',
                                      queryParameters: {
                                        ...q,
                                        'sort': f,
                                        'desc': '${!ascending}',
                                      },
                                    ).toString(),
                                  );
                                },
                              ),
                            const DataColumn(label: Text('Действия')),
                          ],
                          rows: [
                            for (final r in visible)
                              DataRow(
                                selected: selected.contains(r.id),
                                onSelectChanged: canManageRole
                                    ? (v) => setState(
                                        () => v == true
                                            ? selected.add(r.id)
                                            : selected.remove(r.id),
                                      )
                                    : null,
                                cells: [
                                  for (final f in fields)
                                    DataCell(
                                      f == 'name'
                                          ? name(r)
                                          : Text('${r.data[f] ?? ''}'),
                                    ),
                                  DataCell(Row(children: actions(r))),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  onPressed: page > 1 ? () => change('page', '1') : null,
                  icon: const Icon(Icons.first_page),
                ),
                IconButton(
                  onPressed: page > 1
                      ? () => change('page', '${page - 1}')
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('$page / $pages · всего ${db.total}'),
                IconButton(
                  onPressed: page < pages
                      ? () => change('page', '${page + 1}')
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
                IconButton(
                  onPressed: page < pages
                      ? () => change('page', '$pages')
                      : null,
                  icon: const Icon(Icons.last_page),
                ),
                DropdownButton<int>(
                  value: size,
                  items: [
                    for (final n in [10, 25, 50])
                      DropdownMenuItem(value: n, child: Text('$n')),
                  ],
                  onChanged: (v) => change('size', '$v'),
                ),
              ],
            ),
          ],
        ),
    );
  }
}

class RecordDetail extends StatelessWidget {
  final String type, id;
  const RecordDetail({super.key, required this.type, required this.id});
  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthController>().user?.role;
    final canManageRole = canManage(role);
    return FutureBuilder<ShopRecord>(
      future: context.read<ShopDatabase>().getRecord(type, id),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${snapshot.error}'),
                TextButton(
                  onPressed: () => context.go('/$type'),
                  child: const Text('Вернуться к списку'),
                ),
              ],
            ),
          );
        }
        final record = snapshot.data!;
        return ListView(
          padding: Breakpoints.of(context).insets(context),
          children: [
            TextButton.icon(
              onPressed: () => context.go('/$type'),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Назад'),
            ),
            Text(
              record.name,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            for (final e in record.data.entries)
              Text('${labels[e.key] ?? e.key}: ${e.value}'),
            if (canManageRole)
              FilledButton(
                onPressed: () => context.go('/$type/$id/edit'),
                child: const Text('Изменить'),
              ),
            if (type == 'products' && canManageRole)
              FilledButton(
                onPressed: () async {
                  try {
                    await context.read<ShopDatabase>().sell(id);
                    if (context.mounted) context.go('/products');
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text('$e')));
                    }
                  }
                },
                child: const Text('Продать 1 шт.'),
              ),
          ],
        );
      },
    );
  }
}

class RecordForm extends StatefulWidget {
  final String type;
  final String? id;
  const RecordForm({super.key, required this.type, this.id});
  @override
  State<RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends State<RecordForm> {
  final form = GlobalKey<FormState>();
  final values = <String, dynamic>{};
  Map<String, String> serverErrors = {};
  bool preparing = true;
  String? prepareError;
  bool initialized = false, dirty = false, saving = false, allowPop = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    prepare();
  }

  Future<void> prepare() async {
    try {
      final db = context.read<ShopDatabase>();
      await db.references();
      final r = widget.id == null
          ? null
          : await db.getRecord(widget.type, widget.id!);
      values.addAll(r?.data ?? {});
      final card = values['card'];
      values['cardNumber'] = card is Map ? card['number'] ?? '' : '';
      values['cardPoints'] = card is Map ? card['points'] ?? '' : '';
    } catch (e) {
      prepareError = e.toString();
    }
    if (mounted) setState(() => preparing = false);
  }

  Future<void> leave() async {
    if (saving) return;
    final confirmed =
        !dirty ||
        await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Есть несохранённые изменения'),
                content: const Text('Покинуть форму и потерять изменения?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Остаться'),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Уйти'),
                  ),
                ],
              ),
            ) ==
            true;
    if (confirmed && mounted) {
      setState(() => allowPop = true);
      context.go('/${widget.type}');
    }
  }

  Future<void> save() async {
    if (saving) return;
    serverErrors.clear();
    if (!form.currentState!.validate()) return;
    setState(() => saving = true);
    final data = {...values};
    if (widget.type == 'customers') {
      data['card'] = {
        'number': data.remove('cardNumber'),
        'points': data.remove('cardPoints'),
      };
    }
    try {
      final db = context.read<ShopDatabase>();
      final old = db.rows[widget.type]
          ?.where((r) => r.id == widget.id)
          .firstOrNull;
      await db.save(
        widget.type,
        ShopRecord(
          widget.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
          data,
          deleted: old?.deleted ?? false,
        ),
        create: widget.id == null,
      );
      if (mounted) {
        setState(() {
          dirty = false;
          allowPop = true;
        });
        context.go('/${widget.type}');
      }
    } on ApiFailure catch (e) {
      if (mounted) {
        setState(() => serverErrors = e.fields);
        form.currentState!.validate();
        if (e.fields.isEmpty) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(e.message)));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Не удалось сохранить: $e')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<ShopDatabase>();
    if (preparing) {
      return const Center(child: CircularProgressIndicator());
    }
    if (prepareError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(prepareError!),
            TextButton(
              onPressed: () {
                setState(() {
                  prepareError = null;
                  preparing = true;
                });
                prepare();
              },
              child: const Text('Повторить'),
            ),
          ],
        ),
      );
    }
    return PopScope(
      canPop: allowPop || !dirty,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) leave();
      },
      child: Form(
        key: form,
        child: ListView(
          padding: Breakpoints.of(context).insets(context),
          children: [
            TextButton.icon(
              onPressed: leave,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Назад'),
            ),
            Text(
              widget.id == null ? 'Создание записи' : 'Редактирование записи',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            for (final f in fieldsFor(widget.type)) ...[
                if (f == 'cardNumber')
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text('Карта клиента'),
                  ),
                if (isRelation(f))
                  FormField<dynamic>(
                    key: ValueKey('$f:${values['supplier']}'),
                    validator: (_) =>
                        serverErrors[f] ??
                        ((values[f] == null ||
                                (values[f] is List &&
                                    (values[f] as List).isEmpty))
                            ? 'Выберите значение'
                            : null),
                    builder: (state) {
                      final options =
                          (db.refs[f == 'supplier' ? 'suppliers' : f] ?? [])
                              .where(
                                (r) =>
                                    !r.deleted &&
                                    (f != 'brands' ||
                                        values['supplier'] == null ||
                                        r.data['supplier'] ==
                                            values['supplier']),
                              )
                              .toList();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(labels[f]!),
                          if (f == 'supplier')
                            DropdownButton<String>(
                              value: options.any((r) => r.id == values[f])
                                  ? values[f]
                                  : null,
                              hint: const Text('Выберите поставщика'),
                              items: [
                                for (final r in options)
                                  DropdownMenuItem(
                                    value: r.id,
                                    child: Text(r.name),
                                  ),
                              ],
                              onChanged: saving
                                  ? null
                                  : (v) => setState(() {
                                      values[f] = v;
                                      values['brands'] = <String>[];
                                      dirty = true;
                                      state.didChange(v);
                                    }),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final r in options)
                                  FilterChip(
                                    label: Text(r.name),
                                    selected:
                                        (values[f] is List
                                                ? values[f] as List
                                                : [])
                                            .contains(r.id),
                                    onSelected: saving
                                        ? null
                                        : (v) => setState(() {
                                            final list = List<String>.from(
                                              values[f] is List
                                                  ? values[f]
                                                  : [],
                                            );
                                            v
                                                ? list.add(r.id)
                                                : list.remove(r.id);
                                            values[f] = list;
                                            dirty = true;
                                            state.didChange(list);
                                          }),
                                  ),
                              ],
                            ),
                          if (state.hasError)
                            Text(
                              state.errorText!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                        ],
                      );
                    },
                  )
                else
                  TextFormField(
                    initialValue: (values[f] ?? '').toString(),
                    enabled: !saving,
                    decoration: InputDecoration(labelText: labels[f]),
                    keyboardType: isNumeric(f)
                        ? TextInputType.number
                        : TextInputType.text,
                    onChanged: (v) {
                      values[f] = v.trim();
                      if (!dirty) setState(() => dirty = true);
                    },
                    validator: (v) {
                      if (serverErrors.containsKey(f)) return serverErrors[f];
                      final basic = validateValue(
                        v ?? '',
                        number: isNumeric(f),
                        email: f == 'email',
                      );
                      if (basic != null) return basic;
                      if (f == 'year' &&
                          (int.parse(v!) < 1900 ||
                              int.parse(v) > DateTime.now().year)) {
                        return 'Год от 1900 до текущего';
                      }
                      return null;
                    },
                  ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                onPressed: saving ? null : save,
                child: Text(saving ? 'Сохранение…' : 'Сохранить'),
              ),
            ],
          ),
        ),
    );
  }
}
