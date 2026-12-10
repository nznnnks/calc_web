import '../models/product.dart';
import '../models/brand.dart';

const categories = <int, String>{
  1: 'Деки',
  2: 'Комплиты',
  3: 'Подвески',
  4: 'Колёса',
  5: 'Подшипники',
  6: 'Защита',
  7: 'Аксессуары',
};

const seedBrands = <Brand>[
  Brand(id: 1, name: 'Northline', country: 'Канада', foundedYear: 2008),
  Brand(id: 2, name: 'Orbit', country: 'США', foundedYear: 2012),
  Brand(id: 3, name: 'Axis', country: 'США', foundedYear: 1998),
  Brand(id: 4, name: 'Motion', country: 'Германия', foundedYear: 2010),
  Brand(id: 5, name: 'Spin', country: 'Япония', foundedYear: 2005),
  Brand(id: 6, name: 'SafeRide', country: 'Германия', foundedYear: 2015),
  Brand(id: 7, name: 'Streetlab', country: 'Франция', foundedYear: 2017),
  Brand(id: 8, name: 'Concrete', country: 'Канада', foundedYear: 2001),
];

const _items = <(String, int, int, int)>[
  ('Дека Street 8.0', 1, 1, 5900),
  ('Дека Concrete 8.25', 1, 8, 6400),
  ('Дека Park 8.5', 1, 7, 6800),
  ('Дека Line 7.75', 1, 1, 5500),
  ('Комплит Start 8.0', 2, 2, 11900),
  ('Комплит Park 8.25', 2, 2, 13900),
  ('Комплит Cruiser', 2, 7, 14900),
  ('Подвески Axis 139', 3, 3, 6900),
  ('Подвески Axis 149', 3, 3, 7200),
  ('Подвески Street 144', 3, 8, 7500),
  ('Колёса Concrete 52 мм', 4, 4, 3900),
  ('Колёса Cruiser 56 мм', 4, 4, 4200),
  ('Колёса Park 54 мм', 4, 7, 4100),
  ('Подшипники ABEC 7', 5, 5, 2400),
  ('Подшипники Ceramic', 5, 5, 5200),
  ('Подшипники Street', 5, 8, 2800),
  ('Шлем Impact', 6, 6, 4900),
  ('Набор защиты Triple', 6, 6, 3600),
  ('Защита запястий', 6, 6, 1900),
  ('Наждак Grip Black', 7, 1, 900),
  ('Болты для подвесок', 7, 3, 650),
  ('Т-образный ключ', 7, 7, 1200),
  ('Подкладки для подвесок', 7, 8, 800),
  ('Воск для грайнда', 7, 7, 750),
];

final seedProducts = List<Product>.generate(_items.length, (i) {
  final item = _items[i];
  return Product(
    id: i + 1,
    title: item.$1,
    sku: 'SK-${(i + 1).toString().padLeft(4, '0')}',
    categoryId: item.$2,
    brandId: item.$3,
    price: item.$4,
    stock: 3 + (i * 7) % 24,
    year: 2021 + i % 6,
    description: 'Снаряжение для скейтбординга. Подходит для катания в городе и скейтпарке.',
  );
});
