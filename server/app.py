"""ROLL API. Run: python server/app.py --port 8080 [--ttl 60]

Аутентификация: JWT access + refresh токены, три роли:
  customer (покупатель), manager (менеджер), admin (администратор).
"""
import argparse
import base64
import hashlib
import hmac
import json
import re
import secrets
import sqlite3
import time
import uuid
from contextlib import contextmanager
from datetime import datetime, timedelta
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, parse_qs

TYPES = ('products', 'brands', 'categories', 'suppliers', 'customers')
ROLES = ('customer', 'manager', 'admin')
DB = Path(__file__).with_name('roll.sqlite3')
SECRET_FILE = Path(__file__).with_name('.secret')

# Значения по умолчанию; переопределяются аргументами командной строки.
ACCESS_TTL = 900          # время жизни access-токена, секунд (--ttl)
REFRESH_TTL = 604800      # время жизни refresh-токена, секунд (7 дней)


def load_secret() -> bytes:
    """Секрет подписи токенов хранится в файле, чтобы токены переживали
    перезапуск сервера (пункт «после перезагрузки страницы пользователь
    остаётся в системе»)."""
    if SECRET_FILE.exists():
        value = SECRET_FILE.read_text(encoding='utf-8').strip()
        if value:
            return value.encode()
    secret = secrets.token_hex(32)
    SECRET_FILE.write_text(secret, encoding='utf-8')
    return secret.encode()


SECRET = load_secret()


@contextmanager
def connect():
    db = sqlite3.connect(DB, timeout=15)
    db.execute(
        'CREATE TABLE IF NOT EXISTS records '
        '(kind TEXT, id TEXT, data TEXT, deleted INTEGER DEFAULT 0, '
        'PRIMARY KEY(kind,id))'
    )
    db.execute(
        'CREATE TABLE IF NOT EXISTS users '
        '(id TEXT PRIMARY KEY, username TEXT UNIQUE, salt TEXT, password TEXT, '
        'role TEXT, name TEXT, deleted INTEGER DEFAULT 0)'
    )
    db.execute(
        'CREATE TABLE IF NOT EXISTS orders '
        '(id TEXT PRIMARY KEY, customer TEXT, customer_name TEXT, '
        'product TEXT, product_name TEXT, status TEXT, due TEXT, '
        'created TEXT, deleted INTEGER DEFAULT 0)'
    )
    try:
        with db:
            yield db
    finally:
        db.close()


def seed():
    with connect() as db:
        if db.execute('SELECT COUNT(*) FROM records').fetchone()[0]:
            return
        for kind in TYPES:
            for i in range(1, 25 if kind == 'products' else 9):
                data = {'name': f'{kind} {i}'}
                if kind == 'products':
                    data = {
                        'name': f'Дека Street {i}',
                        'sku': f'SK-{i:04}',
                        'price': str(2500 + i * 100),
                        'stock': '0' if i == 1 else '10',
                        'supplier': '1',
                        'brands': ['1'],
                        'categories': ['1'],
                    }
                elif kind == 'brands':
                    data.update(country='Россия', year='2010', supplier='1')
                elif kind == 'categories':
                    data.update(description='Снаряжение для скейтбординга')
                else:
                    data.update(email=f'{kind}{i}@example.com', phone='+70000000000')
                    if kind == 'customers':
                        data['card'] = {'number': f'CARD-{i}', 'points': '1'}
                db.execute(
                    'INSERT INTO records VALUES (?,?,?,0)',
                    (kind, str(i), json.dumps(data, ensure_ascii=False)),
                )


def seed_users():
    with connect() as db:
        if db.execute('SELECT COUNT(*) FROM users').fetchone()[0]:
            return
        for username, password, role, name in (
            ('admin', 'Admin!123', 'admin', 'Администратор'),
            ('manager', 'Manager!123', 'manager', 'Менеджер'),
            ('customer', 'Customer!123', 'customer', 'Покупатель'),
        ):
            salt, digest = hash_password(password)
            db.execute(
                'INSERT INTO users VALUES (?,?,?,?,?,?,0)',
                (uuid.uuid4().hex, username, salt, digest, role, name),
            )


def records(db, kind):
    return [
        {'id': id, 'data': json.loads(data), 'deleted': bool(deleted)}
        for id, data, deleted in db.execute(
            'SELECT id,data,deleted FROM records WHERE kind=?', (kind,)
        )
    ]


def users(db):
    return [
        {'id': id, 'username': username, 'role': role, 'name': name,
         'deleted': bool(deleted)}
        for id, username, _salt, _password, role, name, deleted in db.execute(
            'SELECT id,username,salt,password,role,name,deleted FROM users'
        )
    ]


def orders(db):
    return [
        {
            'id': id, 'customer': customer, 'customer_name': customer_name,
            'product': product, 'product_name': product_name,
            'status': status, 'due': due, 'created': created,
            'deleted': bool(deleted),
        }
        for id, customer, customer_name, product, product_name, status, due, created, deleted in db.execute(
            'SELECT id,customer,customer_name,product,product_name,status,due,created,deleted FROM orders'
        )
    ]


class Problem(Exception):
    def __init__(self, code, message, errors=None):
        self.code, self.message, self.errors = code, message, errors


def validate(db, kind, id, data):
    fields = {
        'products': ['name', 'sku', 'price', 'stock', 'supplier', 'brands', 'categories'],
        'brands': ['name', 'country', 'year', 'supplier'],
        'categories': ['name', 'description'],
        'suppliers': ['name', 'email', 'phone'],
        'customers': ['name', 'email', 'phone'],
    }[kind]
    errors = {}
    for f in fields:
        value = data.get(f)
        if value is None or value == '' or value == []:
            errors[f] = 'Обязательное поле'
        elif isinstance(value, str) and len(value) > 160:
            errors[f] = 'Не более 160 символов'
        if f in ('price', 'stock', 'year'):
            try:
                n = int(value)
                if n < (0 if f == 'stock' else 1) or n > 10000000:
                    raise ValueError()
            except (ValueError, TypeError):
                errors[f] = 'Некорректное числовое значение'
        if f == 'email' and not re.match(r'^[^\s@]+@[^\s@]+\.[^\s@]+$', str(value)):
            errors[f] = 'Некорректная почта'
        if f in ('sku', 'email') and any(
            r['id'] != id and str(r['data'].get(f, '')).lower() == str(value).lower()
            for r in records(db, kind)
        ):
            errors[f] = 'Значение уже используется'
    for field, target in [('supplier', 'suppliers'), ('brands', 'brands'), ('categories', 'categories')]:
        if field not in fields:
            continue
        values = data.get(field, [])
        values = values if isinstance(values, list) else [values]
        allowed = {r['id'] for r in records(db, target) if not r['deleted']}
        if any(str(v) not in allowed for v in values):
            errors[field] = 'Связанная запись недоступна'
    if kind == 'customers':
        card = data.get('card') or {}
        if not card.get('number'):
            errors['cardNumber'] = 'Введите номер карты'
        try:
            if int(card.get('points', -1)) < 0:
                raise ValueError()
        except (ValueError, TypeError):
            errors['cardPoints'] = 'Некорректное количество баллов'
    if errors:
        raise Problem(422, 'Проверьте поля формы', errors)


# ---------------------------------------------------------------- auth / JWT

def _b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()


def _b64d(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + '=' * (-len(text) % 4))


def make_token(payload: dict) -> str:
    body = _b64(json.dumps(payload, separators=(',', ':')).encode())
    sig = _b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
    return f'{body}.{sig}'


def verify_token(token: str) -> dict | None:
    try:
        body, sig = token.split('.')
        expected = _b64(hmac.new(SECRET, body.encode(), hashlib.sha256).digest())
        if not hmac.compare_digest(sig, expected):
            return None
        payload = json.loads(_b64d(body))
        if payload.get('exp', 0) < time.time():
            return None
        return payload
    except Exception:
        return None


def access_token(user: dict) -> str:
    return make_token({
        'sub': user['id'], 'role': user['role'], 'type': 'access',
        'exp': time.time() + ACCESS_TTL,
    })


def refresh_token(user: dict) -> str:
    return make_token({
        'sub': user['id'], 'type': 'refresh', 'jti': uuid.uuid4().hex,
        'exp': time.time() + REFRESH_TTL,
    })


def hash_password(password: str, salt: str | None = None) -> tuple[str, str]:
    salt = salt or secrets.token_hex(16)
    digest = hashlib.pbkdf2_hmac(
        'sha256', password.encode(), salt.encode(), 100_000
    ).hex()
    return salt, digest


def check_password(password: str, salt: str, expected: str) -> bool:
    digest = hashlib.pbkdf2_hmac(
        'sha256', password.encode(), salt.encode(), 100_000
    ).hex()
    return hmac.compare_digest(digest, expected)


def password_error(password: str) -> str | None:
    if len(password) < 8:
        return 'Пароль должен быть не короче 8 символов'
    if not re.search(r'\d', password):
        return 'Пароль должен содержать цифру'
    if not re.search(r'[^A-Za-z0-9\s]', password):
        return 'Пароль должен содержать специальный символ'
    return None


def current_user(handler, db) -> dict:
    auth = handler.headers.get('Authorization', '')
    if not auth.startswith('Bearer '):
        raise Problem(401, 'Требуется вход')
    payload = verify_token(auth[7:])
    if not payload or payload.get('type') != 'access':
        raise Problem(401, 'Сессия истекла, войдите снова')
    user = next(
        (u for u in users(db) if u['id'] == payload['sub'] and not u['deleted']),
        None,
    )
    if not user:
        raise Problem(401, 'Пользователь не найден')
    return user


def require_role(user: dict, allowed: set[str]) -> None:
    if user['role'] not in allowed:
        raise Problem(403, 'Недостаточно прав для этого действия')


# ---------------------------------------------------------------- handler

class Handler(BaseHTTPRequestHandler):
    def headers_cors(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Content-Type, Authorization')

    def reply(self, status, body):
        self.send_response(status)
        self.headers_cors()
        self.send_header('Content-Type', 'application/json; charset=utf-8')
        self.end_headers()
        try:
            self.wfile.write(json.dumps(body, ensure_ascii=False).encode())
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_OPTIONS(self):
        self.reply(204, {})

    def do_GET(self):
        self.handle_api()

    def do_POST(self):
        self.handle_api()

    def do_PUT(self):
        self.handle_api()

    def do_PATCH(self):
        self.handle_api()

    def do_DELETE(self):
        self.handle_api()

    def read_body(self):
        if self.command in ('POST', 'PUT', 'PATCH'):
            raw = self.rfile.read(int(self.headers.get('Content-Length', '0')))
            return json.loads(raw or b'{}')
        return {}

    def handle_api(self):
        try:
            parsed = urlparse(self.path)
            parts = parsed.path.strip('/').split('/')
            if parts and parts[0] == 'api':
                parts = parts[1:]
            if not parts or parts == ['']:
                return self.reply(200, {'service': 'ROLL API', 'types': list(TYPES)})
            q = {k: v[-1] for k, v in parse_qs(parsed.query).items()}
            time.sleep(min(max(int(q.get('__delay', '0')), 0), 5000) / 1000)
            if q.get('__fail') == '500':
                raise Problem(500, 'Тестовая ошибка сервера')
            body = self.read_body()
            if parts[0] == 'auth':
                return self.handle_auth(parts, body)
            if parts[0] == 'orders':
                return self.handle_orders(parts, body, q)
            if parts[0] == 'users':
                return self.handle_users(parts, body)
            if parts[0] == 'stats':
                return self.handle_stats()
            return self.handle_catalog(parts, body, q)
        except Problem as e:
            self.reply(e.code, {'message': e.message, 'errors': e.errors or {}})
        except (ValueError, TypeError):
            self.reply(400, {'message': 'Некорректный запрос'})
        except Exception:
            self.reply(500, {'message': 'Внутренняя ошибка сервера'})

    # ------------------------------------------------------------ auth routes

    def handle_auth(self, parts, body):
        action = parts[1] if len(parts) > 1 else ''
        if action == 'register' and self.command == 'POST':
            username = str(body.get('username', '')).strip()
            name = str(body.get('name', '')).strip()
            password = str(body.get('password', ''))
            errors = {}
            if not username:
                errors['username'] = 'Обязательное поле'
            elif len(username) > 160:
                errors['username'] = 'Не более 160 символов'
            if not name:
                errors['name'] = 'Обязательное поле'
            if password_error(password):
                errors['password'] = password_error(password)
            with connect() as db:
                if 'username' not in errors and any(
                    u['username'].lower() == username.lower() for u in users(db)
                ):
                    errors['username'] = 'Имя уже используется'
                if errors:
                    raise Problem(422, 'Проверьте поля формы', errors)
                salt, digest = hash_password(password)
                user_id = uuid.uuid4().hex
                db.execute(
                    'INSERT INTO users VALUES (?,?,?,?,?,?,0)',
                    (user_id, username, salt, digest, 'customer', name),
                )
                return self.reply(
                    201,
                    {'user': {'id': user_id, 'username': username, 'role': 'customer', 'name': name}},
                )

        if action == 'login' and self.command == 'POST':
            username = str(body.get('username', '')).strip()
            password = str(body.get('password', ''))
            with connect() as db:
                user = next(
                    (u for u in users(db) if u['username'].lower() == username.lower() and not u['deleted']),
                    None,
                )
                if user is None:
                    raise Problem(401, 'Неверное имя пользователя или пароль')
                row = db.execute(
                    'SELECT salt, password FROM users WHERE id=?', (user['id'],)
                ).fetchone()
                if row is None or not check_password(password, row[0], row[1]):
                    raise Problem(401, 'Неверное имя пользователя или пароль')
                return self.reply(200, {
                    'access_token': access_token(user),
                    'refresh_token': refresh_token(user),
                    'user': user,
                })

        if action == 'refresh' and self.command == 'POST':
            token = str(body.get('refresh_token', ''))
            payload = verify_token(token)
            if not payload or payload.get('type') != 'refresh':
                raise Problem(401, 'Не удалось обновить сессию, войдите снова')
            with connect() as db:
                user = next(
                    (u for u in users(db) if u['id'] == payload['sub'] and not u['deleted']),
                    None,
                )
                if not user:
                    raise Problem(401, 'Пользователь не найден')
                return self.reply(200, {'access_token': access_token(user)})

        if action == 'me' and self.command == 'GET':
            with connect() as db:
                user = current_user(self, db)
                return self.reply(200, {'user': user})

        raise Problem(404, 'Ресурс не найден')

    # ---------------------------------------------------------- orders routes

    def handle_orders(self, parts, body, q):
        with connect() as db:
            user = current_user(self, db)
            id = parts[1] if len(parts) > 1 else None
            action = parts[2] if len(parts) > 2 else None
            if self.command == 'GET':
                all_orders = sorted(
                    orders(db), key=lambda o: o['created'], reverse=True
                )
                if user['role'] == 'customer':
                    all_orders = [o for o in all_orders if o['customer'] == user['id']]
                return self.reply(200, {'items': all_orders})

            if self.command == 'POST' and not id:
                customer_id = str(body.get('customer', ''))
                if user['role'] == 'customer':
                    # Покупатель оформляет заказ только на себя
                    customer_id = user['id']
                else:
                    require_role(user, {'manager', 'admin'})
                product_id = str(body.get('product', ''))
                try:
                    days = max(1, min(int(body.get('days', 7)), 365))
                except (ValueError, TypeError):
                    days = 7
                customer = next(
                    (u for u in users(db) if u['id'] == customer_id and u['role'] == 'customer'),
                    None,
                )
                if not customer:
                    raise Problem(422, 'Выберите покупателя', {'customer': 'Выберите покупателя'})
                product = next(
                    (r for r in records(db, 'products') if r['id'] == product_id and not r['deleted']),
                    None,
                )
                if not product:
                    raise Problem(422, 'Выберите товар', {'product': 'Выберите товар'})
                now = datetime.now()
                order = {
                    'id': uuid.uuid4().hex,
                    'customer': customer_id,
                    'customer_name': customer['name'] or customer['username'],
                    'product': product_id,
                    'product_name': product['data'].get('name', ''),
                    'status': 'active',
                    'due': (now + timedelta(days=days)).isoformat(timespec='seconds'),
                    'created': now.isoformat(timespec='seconds'),
                    'deleted': False,
                }
                db.execute(
                    'INSERT INTO orders VALUES (?,?,?,?,?,?,?,?,0)',
                    (order['id'], order['customer'], order['customer_name'],
                     order['product'], order['product_name'], order['status'],
                     order['due'], order['created']),
                )
                return self.reply(200, order)

            if id and self.command == 'POST' and action in ('close', 'extend'):
                order = next((o for o in orders(db) if o['id'] == id), None)
                if not order:
                    raise Problem(404, 'Заказ не найден')
                if action == 'close':
                    require_role(user, {'manager', 'admin'})
                    db.execute('UPDATE orders SET status=? WHERE id=?', ('closed', id))
                    order['status'] = 'closed'
                    return self.reply(200, order)
                # extend: покупатель продлевает только свой заказ
                if user['role'] == 'customer' and order['customer'] != user['id']:
                    raise Problem(403, 'Недостаточно прав для этого действия')
                try:
                    days = max(1, min(int(body.get('days', 7)), 365))
                except (ValueError, TypeError):
                    days = 7
                due = datetime.fromisoformat(order['due']) + timedelta(days=days)
                order['due'] = due.isoformat(timespec='seconds')
                db.execute('UPDATE orders SET due=? WHERE id=?', (order['due'], id))
                return self.reply(200, order)

        raise Problem(404, 'Ресурс не найден')

    # ----------------------------------------------------------- users routes

    def handle_users(self, parts, body):
        with connect() as db:
            user = current_user(self, db)
            sub = parts[1] if len(parts) > 1 else None
            # Список покупателей (аккаунтов с ролью customer) нужен менеджеру
            # для оформления заказов; полный список пользователей — только
            # администратору.
            if sub == 'customers' and self.command == 'GET':
                require_role(user, {'manager', 'admin'})
                return self.reply(
                    200,
                    {'items': [u for u in users(db) if u['role'] == 'customer']},
                )
            require_role(user, {'admin'})
            id = sub
            if self.command == 'GET':
                return self.reply(200, {'items': users(db)})
            if self.command == 'PUT' and id:
                data = body.get('data', body)
                role = str(data.get('role', ''))
                name = str(data.get('name', ''))
                if role not in ROLES:
                    raise Problem(422, 'Некорректная роль')
                db.execute(
                    'UPDATE users SET role=?, name=? WHERE id=?',
                    (role, name, id),
                )
                return self.reply(200, next(u for u in users(db) if u['id'] == id))
            if self.command == 'DELETE' and id:
                if id == user['id']:
                    raise Problem(409, 'Нельзя удалить самого себя')
                db.execute('DELETE FROM users WHERE id=?', (id,))
                return self.reply(200, {'ok': True})
        raise Problem(404, 'Ресурс не найден')

    # ----------------------------------------------------------- stats route

    def handle_stats(self):
        with connect() as db:
            user = current_user(self, db)
            require_role(user, {'admin'})

            def count(kind, deleted):
                return db.execute(
                    'SELECT COUNT(*) FROM records WHERE kind=? AND deleted=?',
                    (kind, 1 if deleted else 0),
                ).fetchone()[0]

            return self.reply(200, {
                'products': count('products', False),
                'products_deleted': count('products', True),
                'brands': count('brands', False),
                'categories': count('categories', False),
                'suppliers': count('suppliers', False),
                'customers': db.execute(
                    "SELECT COUNT(*) FROM users WHERE role='customer' AND deleted=0"
                ).fetchone()[0],
                'orders_active': db.execute(
                    "SELECT COUNT(*) FROM orders WHERE status='active'"
                ).fetchone()[0],
                'orders_closed': db.execute(
                    "SELECT COUNT(*) FROM orders WHERE status='closed'"
                ).fetchone()[0],
            })

    # --------------------------------------------------------- catalog routes

    def handle_catalog(self, parts, body, q):
        kind = parts[0]
        if kind not in TYPES:
            raise Problem(404, 'Ресурс не найден')
        with connect() as db:
            user = current_user(self, db)
            id = parts[1] if len(parts) > 1 else None
            is_restore = len(parts) > 2 and parts[2] == 'restore'
            is_hard = q.get('hard') == 'true'
            if self.command != 'GET':
                db.execute('BEGIN IMMEDIATE')
                if is_hard or is_restore:
                    require_role(user, {'admin'})
                else:
                    require_role(user, {'manager', 'admin'})
            all_rows = records(db, kind)

            if self.command == 'GET':
                if id and id != 'references':
                    row = next((r for r in all_rows if r['id'] == id), None)
                    if not row:
                        raise Problem(404, 'Запись не найдена')
                    return self.reply(200, row)
                rows = [r for r in all_rows if q.get('deleted') == 'true' or not r['deleted']]
                if id == 'references':
                    return self.reply(200, {'items': rows})
                search = q.get('search', '').lower()
                rows = [r for r in rows if search in ' '.join(map(str, r['data'].values())).lower()]
                if q.get('filter'):
                    rows = [r for r in rows if q['filter'].lower() in str(r['data'].get(q.get('field', 'name'), '')).lower()]
                if q.get('supplierId'):
                    rows = [r for r in rows if r['data'].get('supplier') == q['supplierId']]
                if q.get('categoryId'):
                    rows = [r for r in rows if q['categoryId'] in r['data'].get('categories', [])]
                if q.get('priceFrom'):
                    rows = [r for r in rows if int(r['data'].get('price', 0)) >= int(q['priceFrom'])]
                field = q.get('sort', 'name')
                rows.sort(
                    key=lambda r: int(r['data'].get(field, 0)) if field in ('price', 'stock', 'year') else str(r['data'].get(field, '')),
                    reverse=q.get('desc') == 'true',
                )
                size = int(q.get('size', 10))
                size = size if size in (10, 25, 50) else 10
                total = len(rows)
                page = min(max(int(q.get('page', 1)), 1), max(1, (total + size - 1) // size))
                return self.reply(200, {'items': rows[(page - 1) * size:page * size], 'total': total, 'page': page, 'size': size})

            if self.command == 'POST' and not id or self.command == 'PUT':
                if self.command == 'PUT' and not any(r['id'] == id for r in all_rows):
                    raise Problem(404, 'Запись не найдена')
                id = id or uuid.uuid4().hex
                data = body.get('data', body)
                validate(db, kind, id, data)
                db.execute(
                    'INSERT INTO records VALUES (?,?,?,0) ON CONFLICT(kind,id) DO UPDATE SET data=excluded.data',
                    (kind, id, json.dumps(data, ensure_ascii=False)),
                )
                return self.reply(200, {'id': id, 'data': data, 'deleted': False})

            if id and len(parts) > 2 and parts[2] == 'sell':
                row = next((r for r in all_rows if r['id'] == id and not r['deleted']), None)
                if not row:
                    raise Problem(404, 'Товар не найден')
                if int(row['data'].get('stock', 0)) <= 0:
                    raise Problem(409, 'Продажа невозможна: товара нет в наличии')
                row['data']['stock'] = str(int(row['data']['stock']) - 1)
                db.execute('UPDATE records SET data=? WHERE kind=? AND id=?', (json.dumps(row['data']), kind, id))
                return self.reply(200, row)

            restore = is_restore
            ids = body.get('ids', []) if id == 'bulk-delete' else [id]
            hard = is_hard
            if not restore and kind in ('suppliers', 'brands', 'categories'):
                field = 'supplier' if kind == 'suppliers' else kind
                linked = [
                    r for r in records(db, 'products')
                    if (r['data'].get(field) in ids if field == 'supplier' else any(v in ids for v in r['data'].get(field, [])))
                ]
                if linked:
                    raise Problem(409, f'Удаление невозможно: связанных товаров — {len(linked)}')
            for rid in set(ids):
                if hard:
                    db.execute('DELETE FROM records WHERE kind=? AND id=?', (kind, rid))
                else:
                    db.execute('UPDATE records SET deleted=? WHERE kind=? AND id=?', (0 if restore else 1, kind, rid))
            self.reply(200, {'ok': True})


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--port', type=int, default=8080)
    parser.add_argument('--host', default='127.0.0.1', help='Адрес, на котором слушать (0.0.0.0 — для хостинга)')
    parser.add_argument('--ttl', type=int, default=ACCESS_TTL, help='Время жизни access-токена в секундах')
    parser.add_argument('--refresh-ttl', type=int, default=REFRESH_TTL, help='Время жизни refresh-токена в секундах')
    args = parser.parse_args()
    ACCESS_TTL = args.ttl
    REFRESH_TTL = args.refresh_ttl
    seed()
    seed_users()
    print(f'ROLL API: http://{args.host}:{args.port}/api (access TTL={ACCESS_TTL}s)', flush=True)
    ThreadingHTTPServer((args.host, args.port), Handler).serve_forever()
