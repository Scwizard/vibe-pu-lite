#!/usr/bin/env python3
"""Probe an image URL the way an app does — and the way a CDN might gate.

Usage:  python img_probe.py <url> [url2 ...]

For each URL prints:
  * HTTP status, Content-Type, Content-Length (via Range probe), ETag/cache headers
  * per-User-Agent comparison: no-UA / browser / app-style / browser+Referer
    (catches CDNs that 403 specific clients — a classic "images gray in app" cause)
  * pixel dimensions parsed from the bytes (JPEG SOF / PNG IHDR / WebP VP8)
  * download size of the RAW vs the URL with common CDN resize params appended
    (Qiniu ?imageView2/0/w/W/h/H, aliyx ?x-oss-process=image/resize,w_W — the
    resize-param lesson: bare URLs serve full-size originals)
"""
import struct, sys, io, urllib.request

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

UAS = [
    ("no-UA",       {}),
    ("browser",     {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36"}),
    ("app",         {"User-Agent": "Dalvik/2.1.0 (Linux; U; Android 14)"}),
    ("browser+ref", {"User-Agent": "Mozilla/5.0 (Linux; Android 14)", "Referer": "https://www.example.com/"}),
]

def get(url, headers, rng=None):
    h = dict(headers)
    if rng is not None:
        h["Range"] = f"bytes=0-{rng}"
    r = urllib.request.Request(url, headers=h)
    resp = urllib.request.urlopen(r, timeout=30)
    data = resp.read()
    return resp.status, dict(resp.headers), data

def dims(data):
    if data[:3] == b"\xff\xd8\xff":          # JPEG
        i = 2
        while i < len(data) - 9:
            if data[i] != 0xFF:
                i += 1
                continue
            m = data[i + 1]
            if m in (0xC0, 0xC1, 0xC2):
                h = struct.unpack(">H", data[i+5:i+7])[0]
                w = struct.unpack(">H", data[i+7:i+9])[0]
                return f"JPEG {w}x{h}"
            i += 2 + struct.unpack(">H", data[i+2:i+4])[0]
        return "JPEG (no SOF found)"
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        w = struct.unpack(">I", data[16:20])[0]
        h = struct.unpack(">I", data[20:24])[0]
        return f"PNG {w}x{h}"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "WebP (size in RIFF header)"
    return f"unknown magic {data[:4].hex()}"

def probe(url):
    print(f"\n=== {url}")
    for label, hdrs in UAS:
        try:
            st, hd, data = get(url, hdrs, rng=0)
            cl = hd.get("Content-Range") or hd.get("Content-Length")
            total = cl.split("/")[-1] if cl and "/" in cl else cl
            print(f"  {label:<11} {st}  {hd.get('Content-Type'):<15} total={total}  server={hd.get('Server')}")
        except Exception as e:
            print(f"  {label:<11} ERR {str(e)[:90]}")
    # full fetch for dims + size
    try:
        st, hd, data = get(url, {"User-Agent": "app"})
        print(f"  bytes={len(data)}  dims={dims(data)}")
    except Exception as e:
        print(f"  full-fetch ERR {str(e)[:90]}")
    # resize-param comparison (Qiniu style; harmless if unsupported -> same size)
    sep = "&" if "?" in url else "?"
    resized = url + sep + "imageView2/0/w/400/h/400"
    try:
        st, hd, data = get(resized, {"User-Agent": "app"})
        print(f"  qiniu-resize: {st} bytes={len(data)} ({100*len(data)//max(1,len_probe_raw(url))}%) dims={dims(data)}")
    except Exception as e:
        print(f"  qiniu-resize ERR {str(e)[:90]}")

_raw_cache = {}
def len_probe_raw(url):
    if url not in _raw_cache:
        try:
            _raw_cache[url] = len(get(url, {"User-Agent": "app"})[2])
        except Exception:
            _raw_cache[url] = 1
    return _raw_cache[url]

def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    for u in sys.argv[1:]:
        probe(u)
    return 0

if __name__ == "__main__":
    sys.exit(main())
