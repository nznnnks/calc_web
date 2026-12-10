import io
import json
import tempfile
import unittest
import time
from pathlib import Path
import app

class LocalHandler(app.Handler):
    def __init__(self,path,method='GET',data=None):
        self.path=path
        self.command=method
        payload=json.dumps(data or {}).encode()
        self.headers={'Content-Length':str(len(payload))}
        self.rfile=io.BytesIO(payload)
        self.result=None
    def reply(self,status,body):
        self.result=(status,body)

class HandlerTests(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        app.DB=Path(self.temp.name)/'db.sqlite'
        app.seed()
    def tearDown(self):self.temp.cleanup()
    def call(self,path,method='GET',data=None):
        handler=LocalHandler(path,method,data);handler.handle_api();return handler.result
    def test_paging(self):
        first=self.call('/products?page=1')[1]
        second=self.call('/products?page=2')[1]
        self.assertEqual(first['total'],24)
        self.assertEqual(len(first['items']),10)
        self.assertNotEqual(first['items'][0]['id'],second['items'][0]['id'])
    def test_validation(self):
        record=self.call('/products/1')[1]
        code,body=self.call('/products','POST',record)
        self.assertEqual(code,422)
        self.assertIn('sku',body['errors'])
    def test_conflict(self):
        self.assertEqual(self.call('/products/1/sell','POST')[0],409)
        self.assertEqual(self.call('/suppliers/1?hard=true','DELETE')[0],409)
    def test_faults(self):
        self.assertEqual(self.call('/products?__fail=500')[0],500)
        start=time.monotonic()
        self.assertEqual(self.call('/products?__delay=1500')[0],200)
        self.assertGreaterEqual(time.monotonic()-start,1.5)
    def test_crud(self):
        _,row=self.call('/categories','POST',{'data':{'name':'Test','description':'Test'}})
        id=row['id']
        self.assertEqual(self.call('/categories/'+id,'PUT',{'data':{'name':'Changed','description':'Test'}})[0],200)
        self.call('/categories/bulk-delete','POST',{'ids':[id]})
        self.assertTrue(self.call('/categories/'+id)[1]['deleted'])
        self.call('/categories/'+id+'/restore','POST')
        self.assertFalse(self.call('/categories/'+id)[1]['deleted'])
        self.call('/categories/'+id+'?hard=true','DELETE')
        self.assertEqual(self.call('/categories/'+id)[0],404)

if __name__=='__main__':unittest.main()
