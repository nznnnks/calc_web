import unittest
import tempfile
import threading
import json
import time
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
import app

class ApiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory()
        app.DB=Path(cls.tmp.name)/'test.sqlite3'
        app.seed()
        cls.server=app.ThreadingHTTPServer(('127.0.0.1',0),app.Handler)
        cls.base=f'http://127.0.0.1:{cls.server.server_port}/api'
        threading.Thread(target=cls.server.serve_forever,daemon=True).start()
    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.tmp.cleanup()
    def call(self,path,method='GET',data=None):
        req=Request(self.base+path,data=None if data is None else json.dumps(data).encode(),method=method,headers={'Content-Type':'application/json'})
        try:
            with urlopen(req,timeout=5) as r:return r.status,json.load(r),r.headers
        except HTTPError as e:return e.code,json.load(e),e.headers
    def test_pages(self):
        _,one,_=self.call('/products?page=1')
        _,two,_=self.call('/products?page=2')
        self.assertEqual(len(one['items']),10)
        self.assertNotEqual(one['items'][0]['id'],two['items'][0]['id'])
    def test_duplicate(self):
        _,record,_=self.call('/products/1')
        status,body,_=self.call('/products','POST',{'data':record['data']})
        self.assertEqual(status,422)
        self.assertIn('sku',body['errors'])
    def test_conflict(self):
        status,_,_=self.call('/products/1/sell','POST',{})
        self.assertEqual(status,409)
        status,_,_=self.call('/suppliers/1?hard=true','DELETE')
        self.assertEqual(status,409)
    def test_fail_and_delay(self):
        status,_,headers=self.call('/products?__fail=500')
        self.assertEqual(status,500)
        self.assertEqual(headers['Access-Control-Allow-Origin'],'*')
        start=time.monotonic()
        self.call('/products?__delay=1500')
        self.assertGreaterEqual(time.monotonic()-start,1.5)
    def test_crud(self):
        status,record,_=self.call('/categories','POST',{'data':{'name':'New','description':'Test'}})
        self.assertEqual(status,200)
        id=record['id']
        self.call(f'/categories/{id}','PUT',{'data':{'name':'Edited','description':'Test'}})
        self.call('/categories/bulk-delete','POST',{'ids':[id]})
        self.assertTrue(self.call(f'/categories/{id}')[1]['deleted'])
        self.call(f'/categories/{id}/restore','POST',{})
        self.assertFalse(self.call(f'/categories/{id}')[1]['deleted'])
        self.call(f'/categories/{id}?hard=true','DELETE')
        self.assertEqual(self.call(f'/categories/{id}')[0],404)
    def test_unavailable(self):
        server=app.ThreadingHTTPServer(('127.0.0.1',0),app.Handler)
        address=f'http://127.0.0.1:{server.server_port}'
        server.server_close()
        with self.assertRaises(URLError):urlopen(address,timeout=1)

if __name__=='__main__':unittest.main()
