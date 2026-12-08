"""ROLL API. Run: python server/app.py --port 8080"""
import argparse
import json
import sqlite3
import time
import uuid
import re
from contextlib import contextmanager
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

TYPES = ('products', 'brands', 'categories', 'suppliers', 'customers')
DB = Path(__file__).with_name('roll.sqlite3')

@contextmanager
def connect():
    db = sqlite3.connect(DB, timeout=15)
    db.execute('CREATE TABLE IF NOT EXISTS records (kind TEXT, id TEXT, data TEXT, deleted INTEGER DEFAULT 0, PRIMARY KEY(kind,id))')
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
                    data = {'name': f'Дека Street {i}', 'sku': f'SK-{i:04}', 'price': str(2500+i*100), 'stock': '0' if i == 1 else '10', 'supplier': '1', 'brands': ['1'], 'categories': ['1']}
                elif kind == 'brands':
                    data.update(country='Россия', year='2010', supplier='1')
                elif kind == 'categories':
                    data.update(description='Снаряжение для скейтбординга')
                else:
                    data.update(email=f'{kind}{i}@example.com', phone='+70000000000')
                    if kind == 'customers':
                        data['card'] = {'number': f'CARD-{i}', 'points': '1'}
                db.execute('INSERT INTO records VALUES (?,?,?,0)', (kind,str(i),json.dumps(data,ensure_ascii=False)))

def records(db, kind):
    return [{'id':id, 'data':json.loads(data), 'deleted':bool(deleted)} for id,data,deleted in db.execute('SELECT id,data,deleted FROM records WHERE kind=?',(kind,))]

class Problem(Exception):
    def __init__(self, code, message, errors=None):
        self.code, self.message, self.errors = code, message, errors

def validate(db, kind, id, data):
    fields = {
        'products':['name','sku','price','stock','supplier','brands','categories'],
        'brands':['name','country','year','supplier'],
        'categories':['name','description'],
        'suppliers':['name','email','phone'],
        'customers':['name','email','phone'],
    }[kind]
    errors={}
    for f in fields:
        value=data.get(f)
        if value is None or value=='' or value==[]:
            errors[f]='Обязательное поле'
        elif isinstance(value,str) and len(value)>160:
            errors[f]='Не более 160 символов'
        if f in ('price','stock','year'):
            try:
                n=int(value)
                if n < (0 if f=='stock' else 1) or n>10000000: raise ValueError()
            except (ValueError,TypeError):
                errors[f]='Некорректное числовое значение'
        if f=='email' and not re.match(r'^[^\s@]+@[^\s@]+\.[^\s@]+$',str(value)):
            errors[f]='Некорректная почта'
        if f in ('sku','email') and any(r['id']!=id and str(r['data'].get(f,'')).lower()==str(value).lower() for r in records(db,kind)):
            errors[f]='Значение уже используется'
    for field,target in [('supplier','suppliers'),('brands','brands'),('categories','categories')]:
        if field not in fields: continue
        values=data.get(field,[])
        values=values if isinstance(values,list) else [values]
        allowed={r['id'] for r in records(db,target) if not r['deleted']}
        if any(str(v) not in allowed for v in values): errors[field]='Связанная запись недоступна'
    if kind=='customers':
        card=data.get('card') or {}
        if not card.get('number'): errors['cardNumber']='Введите номер карты'
        try:
            if int(card.get('points',-1))<0: raise ValueError()
        except (ValueError,TypeError): errors['cardPoints']='Некорректное количество баллов'
    if errors: raise Problem(422,'Проверьте поля формы',errors)

class Handler(BaseHTTPRequestHandler):
    def headers_cors(self):
        self.send_header('Access-Control-Allow-Origin','*')
        self.send_header('Access-Control-Allow-Methods','GET, POST, PUT, DELETE, OPTIONS')
        self.send_header('Access-Control-Allow-Headers','Content-Type, Authorization')
    def reply(self,status,body):
        self.send_response(status)
        self.headers_cors()
        self.send_header('Content-Type','application/json; charset=utf-8')
        self.end_headers()
        try: self.wfile.write(json.dumps(body,ensure_ascii=False).encode())
        except (BrokenPipeError,ConnectionResetError): pass
    def do_OPTIONS(self):
        self.reply(204,{})
    def do_GET(self): self.handle_api()
    def do_POST(self): self.handle_api()
    def do_PUT(self): self.handle_api()
    def do_DELETE(self): self.handle_api()
    def handle_api(self):
        try:
            parsed=urlparse(self.path)
            parts=parsed.path.strip('/').split('/')
            if parts[0]=='api': parts=parts[1:]
            if not parts or parts==['']:
                return self.reply(200,{'service':'ROLL API','types':list(TYPES)})
            kind=parts[0]
            if kind not in TYPES: raise Problem(404,'Ресурс не найден')
            q={k:v[-1] for k,v in parse_qs(parsed.query).items()}
            time.sleep(min(max(int(q.get('__delay','0')),0),5000)/1000)
            if q.get('__fail')=='500': raise Problem(500,'Тестовая ошибка сервера')
            body={}
            if self.command in ('POST','PUT'):
                body=json.loads(self.rfile.read(int(self.headers.get('Content-Length','0'))) or b'{}')
            with connect() as db:
                if self.command != 'GET':
                    db.execute('BEGIN IMMEDIATE')
                all_rows=records(db,kind)
                id=parts[1] if len(parts)>1 else None
                if self.command=='GET':
                    if id and id!='references':
                        row=next((r for r in all_rows if r['id']==id),None)
                        if not row: raise Problem(404,'Запись не найдена')
                        return self.reply(200,row)
                    rows=[r for r in all_rows if q.get('deleted')=='true' or not r['deleted']]
                    if id=='references': return self.reply(200,{'items':rows})
                    search=q.get('search','').lower()
                    rows=[r for r in rows if search in ' '.join(map(str,r['data'].values())).lower()]
                    if q.get('filter'):
                        rows=[r for r in rows if q['filter'].lower() in str(r['data'].get(q.get('field','name'),'')).lower()]
                    if q.get('supplierId'): rows=[r for r in rows if r['data'].get('supplier')==q['supplierId']]
                    if q.get('categoryId'): rows=[r for r in rows if q['categoryId'] in r['data'].get('categories',[])]
                    if q.get('priceFrom'): rows=[r for r in rows if int(r['data'].get('price',0))>=int(q['priceFrom'])]
                    field=q.get('sort','name')
                    rows.sort(key=lambda r: int(r['data'].get(field,0)) if field in ('price','stock','year') else str(r['data'].get(field,'')),reverse=q.get('desc')=='true')
                    size=int(q.get('size',10)); size=size if size in (10,25,50) else 10
                    total=len(rows); page=min(max(int(q.get('page',1)),1),max(1,(total+size-1)//size))
                    return self.reply(200,{'items':rows[(page-1)*size:page*size],'total':total,'page':page,'size':size})
                if self.command=='POST' and not id or self.command=='PUT':
                    if self.command=='PUT' and not any(r['id']==id for r in all_rows): raise Problem(404,'Запись не найдена')
                    id=id or uuid.uuid4().hex
                    data=body.get('data',body)
                    validate(db,kind,id,data)
                    db.execute('INSERT INTO records VALUES (?,?,?,0) ON CONFLICT(kind,id) DO UPDATE SET data=excluded.data',(kind,id,json.dumps(data,ensure_ascii=False)))
                    return self.reply(200,{'id':id,'data':data,'deleted':False})
                if id and len(parts)>2 and parts[2]=='sell':
                    row=next((r for r in all_rows if r['id']==id and not r['deleted']),None)
                    if not row: raise Problem(404,'Товар не найден')
                    if int(row['data'].get('stock',0))<=0: raise Problem(409,'Продажа невозможна: товара нет в наличии')
                    row['data']['stock']=str(int(row['data']['stock'])-1)
                    db.execute('UPDATE records SET data=? WHERE kind=? AND id=?',(json.dumps(row['data']),kind,id))
                    return self.reply(200,row)
                restore=len(parts)>2 and parts[2]=='restore'
                ids=body.get('ids',[]) if id=='bulk-delete' else [id]
                hard=q.get('hard')=='true'
                if not restore and kind in ('suppliers','brands','categories'):
                    field='supplier' if kind=='suppliers' else kind
                    linked=[r for r in records(db,'products') if (r['data'].get(field) in ids if field=='supplier' else any(v in ids for v in r['data'].get(field,[])))]
                    if linked: raise Problem(409,f'Удаление невозможно: связанных товаров — {len(linked)}')
                for rid in set(ids):
                    if hard: db.execute('DELETE FROM records WHERE kind=? AND id=?',(kind,rid))
                    else: db.execute('UPDATE records SET deleted=? WHERE kind=? AND id=?',(0 if restore else 1,kind,rid))
                self.reply(200,{'ok':True})
        except Problem as e: self.reply(e.code,{'message':e.message,'errors':e.errors or {}})
        except (ValueError,TypeError): self.reply(400,{'message':'Некорректный запрос'})
        except Exception: self.reply(500,{'message':'Внутренняя ошибка сервера'})

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--port',type=int,default=8080)
    args=parser.parse_args()
    seed()
    print(f'ROLL API: http://localhost:{args.port}/api',flush=True)
    ThreadingHTTPServer(('127.0.0.1',args.port),Handler).serve_forever()
