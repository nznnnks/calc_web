/// Роли и правила доступа к маршрутам.
///
/// Роли адаптированы под магазин ROLL:
///   customer (покупатель)   — читатель: просмотр каталога и своих заказов;
///   manager  (менеджер)     — библиотекарь: управление товарами и
///                             справочниками, оформление/закрытие заказов,
///                             работа с покупателями;
///   admin    (администратор)— управление пользователями и ролями,
///                             жёсткое удаление, восстановление, статистика.
const roleLabels = {
  'customer': 'Покупатель',
  'manager': 'Менеджер',
  'admin': 'Администратор',
};

/// Разделы каталога, которыми управляет менеджер/администратор.
const managementTypes = [
  'products',
  'brands',
  'categories',
  'suppliers',
  'customers',
];

bool canManage(String? role) => role == 'manager' || role == 'admin';
bool isAdmin(String? role) => role == 'admin';

/// Каталог доступен всем ролям; остальные разделы — только по ролям.
Set<String> allowedSections(String? role) => switch (role) {
  'customer' => {'/products', '/my-orders'},
  'manager' => {
    '/products',
    '/brands',
    '/categories',
    '/suppliers',
    '/customers',
    '/orders',
  },
  'admin' => {
    '/products',
    '/brands',
    '/categories',
    '/suppliers',
    '/customers',
    '/users',
    '/stats',
  },
  _ => <String>{},
};

String homeForRole(String? role) => switch (role) {
  'customer' => '/products',
  'manager' => '/products',
  'admin' => '/products',
  _ => '/login',
};

/// Разделы для меню в зависимости от роли (порядок задаёт пункты меню).
List<String> menuSections(String? role) => switch (role) {
  'customer' => ['products', 'my-orders'],
  'manager' => [
    'products',
    'brands',
    'categories',
    'suppliers',
    'customers',
    'orders',
  ],
  'admin' => [
    'products',
    'brands',
    'categories',
    'suppliers',
    'customers',
    'users',
    'stats',
  ],
  _ => <String>[],
};
