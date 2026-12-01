import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec=importlib.util.spec_from_file_location('download',Path(__file__).parents[1]/'ModelDownload.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class Response:
    def __init__(self,data=b'',start=None,end=None,size=None,status=206):
        self.data=data;self.status_code=status;self.url='https://example.test/model'
        self.headers={'Content-Range':f'bytes {start}-{end}/{size}'}
    def raise_for_status(self): pass
    def __enter__(self):return self
    def __exit__(self,*args):pass
    def iter_content(self,n):yield self.data

class Tests(unittest.TestCase):
    def test_resume_and_checksum(self):
        data=b'abcdefghijklmnop';calls=[]
        def get(url,**kwargs):
            if 'headers' not in kwargs:return Response()
            start,end=map(int,kwargs['headers']['Range'][6:].split('-'))
            calls.append((start,end));return Response(data[start:end+1],start,end,len(data))
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'model.safetensors';parts=path.with_suffix('.download-parts');parts.mkdir()
            (parts/'0').write_bytes(data[:2])
            with patch.multiple(m,SIZE=len(data),CHUNK=4,SHA=hashlib.sha256(data).hexdigest()),patch.object(m.requests,'get',side_effect=get):
                m.download(path);self.assertEqual(path.read_bytes(),data)
                self.assertIn((2,3),calls)
                calls.clear();m.download(path);self.assertEqual(calls,[])
    def test_corrupt_download_never_published(self):
        def get(url,**kwargs):
            return Response(b'bad!',0,3,4) if 'headers' in kwargs else Response()
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'model.safetensors'
            with patch.multiple(m,SIZE=4,CHUNK=4,SHA=hashlib.sha256(b'good').hexdigest()),patch.object(m.requests,'get',side_effect=get):
                with self.assertRaisesRegex(RuntimeError,'SHA-256'):m.download(path)
                self.assertFalse(path.exists())
    def test_wrong_range_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'model.safetensors'
            with patch.multiple(m,SIZE=4,CHUNK=4),patch.object(m.requests,'get',return_value=Response(status=200)),patch.object(m.time,'sleep'):
                with self.assertRaisesRegex(RuntimeError,'分段内容'):m.download(path)
                self.assertFalse(path.exists())

if __name__=='__main__':unittest.main()
