"""Pinned upstream CorridorKey weights, resumable range download and full checksum."""
import concurrent.futures
import hashlib
import os
from pathlib import Path
import sys
import time
import requests

URL = 'https://github.com/nikopueringer/corridorkey-mlx/releases/download/v1.0.0/corridorkey_mlx.safetensors'
SIZE = 398849072
SHA = '0b6b202768725fda9f7953090a705262d9c9276e241360d15218357a27d95580'
CHUNK = 8 * 1024 * 1024

def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for data in iter(lambda: f.read(1024 * 1024), b''):
            h.update(data)
    return h.hexdigest()

def download(target):
    target = Path(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    if target.exists() and digest(target) == SHA:
        print('模型已校验，无需重复下载', flush=True)
        return
    parts = target.with_suffix('.download-parts')
    parts.mkdir(exist_ok=True)
    # Resolve redirects once; never attach credentials or bypass TLS validation.
    with requests.get(URL, stream=True, timeout=(30, 90)) as response:
        response.raise_for_status()
        resolved = response.url
        if not resolved.startswith('https://'):
            raise RuntimeError('下载地址必须使用 HTTPS')
    def fetch(index):
        start = index * CHUNK
        end = min(SIZE, start + CHUNK) - 1
        path = parts / str(index)
        for attempt in range(4):
            offset = path.stat().st_size if path.exists() else 0
            if offset == end - start + 1:
                return
            if offset > end - start + 1:
                path.unlink(); offset = 0
            try:
                with requests.get(resolved, headers={'Range': f'bytes={start+offset}-{end}'}, stream=True, timeout=(30, 90)) as response:
                    response.raise_for_status()
                    expected = f'bytes {start+offset}-{end}/{SIZE}'
                    if response.status_code != 206 or response.headers.get('Content-Range') != expected:
                        raise RuntimeError('服务器未提供正确的分段内容，请重试或检查网络代理')
                    with path.open('ab') as f:
                        for data in response.iter_content(262144):
                            if f.tell() + len(data) > end - start + 1:
                                raise RuntimeError('下载分段长度异常')
                            f.write(data)
                if path.stat().st_size != end - start + 1:
                    raise RuntimeError('下载分段不完整')
                print(f'模型下载 {index+1}/{(SIZE+CHUNK-1)//CHUNK} 段', flush=True)
                return
            except Exception:
                if attempt == 3:
                    raise
                time.sleep(attempt + 1)
    count = (SIZE + CHUNK - 1) // CHUNK
    with concurrent.futures.ThreadPoolExecutor(max_workers=32) as pool:
        list(pool.map(fetch, range(count)))
    staging = target.with_suffix('.partial')
    with staging.open('wb') as out:
        for index in range(count):
            with (parts / str(index)).open('rb') as f:
                for data in iter(lambda: f.read(1024 * 1024), b''):
                    out.write(data)
    if staging.stat().st_size != SIZE or digest(staging) != SHA:
        staging.unlink(missing_ok=True)
        for index in range(count):
            (parts / str(index)).unlink(missing_ok=True)
        raise RuntimeError('模型 SHA-256 校验失败，请重新下载')
    os.replace(staging, target)
    for index in range(count):
        (parts / str(index)).unlink(missing_ok=True)
    parts.rmdir()
    print('模型 SHA-256 校验通过', flush=True)

if __name__ == '__main__':
    download(sys.argv[1])
