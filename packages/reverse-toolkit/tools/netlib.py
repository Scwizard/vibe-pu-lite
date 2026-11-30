"""Generic APK-reverse probe helpers (Python 3 stdlib only).

Adapt the CONFIG-style functions for each target. The reference signer here is the
PocketUni X-Sign scheme (AES-128-CBC over compact JSON, random IV prepended, base64) —
the most common shape of "custom sign header"; other targets will differ, but the
structure (token header + signed nonce header + exact UA) is usually the same.

State discipline (see REVERSE_PLAYBOOK.md §3.1):
  * one state JSON file per target
  * every probe: load state -> cheap call -> on 401 re-login -> retry once
"""
import base64, json, os, ssl, time, urllib.parse, urllib.request, uuid

DEFAULT_UA = "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36"

# ---------------- HTTP ----------------
def req(method, url, headers=None, body=None, timeout=25, retries=2):
    """GET/POST with retry on transient network errors. Returns (status, body_bytes)."""
    last = None
    for attempt in range(retries + 1):
        try:
            r = urllib.request.Request(url, data=body, method=method)
            for k, v in (headers or {}).items():
                r.add_header(k, v)
            with urllib.request.urlopen(r, timeout=timeout) as resp:
                return resp.status, resp.read()
        except urllib.error.HTTPError as e:          # server answered: no retry on 4xx/5xx
            return e.code, e.read()
        except Exception as e:
            last = e
            if attempt < retries:
                time.sleep(1 + attempt)
    raise last

# ---------------- state ----------------
def load_state(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)

def save_state(path, state):
    state["_saved_at"] = int(time.time())
    with open(path, "w", encoding="utf-8") as f:
        json.dump(state, f, ensure_ascii=False, indent=1)

# ---------------- response helpers ----------------
def jload(s):
    """json.loads with a safe raw-text fallback for dumping."""
    try:
        return json.loads(s)
    except Exception:
        return {"__raw__": s[:2000]}

def code_of(m):
    """Normalize success codes: 0 / '0' / 200 / '200' depending on the backend."""
    if not isinstance(m, dict):
        return None
    return m.get("code", m.get("status"))

def is_ok(m):
    c = code_of(m)
    return c in (0, "0", 200, "200")

def list_of(m):
    """Extract data.list (or data itself when it is a list)."""
    d = m.get("data") if isinstance(m, dict) else None
    if isinstance(d, list):
        return d
    if isinstance(d, dict):
        return d.get("list") or []
    return []

def dump(tag, obj, outdir=None):
    outdir = outdir or os.path.join(os.path.dirname(os.path.abspath(__file__)), "probe_out")
    os.makedirs(outdir, exist_ok=True)
    p = os.path.join(outdir, tag + ".json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=1)
    return p

# ---------------- reference signer: AES-128-CBC X-Sign style ----------------
def _aes_cbc_encrypt(data: bytes, key: bytes, iv: bytes) -> bytes:
    try:
        import pyaes
        out, prev = b"", iv
        for i in range(0, len(data), 16):
            ct = pyaes.AESModeOfOperationCBC(key, iv=prev).encrypt(data[i:i+16])
            out += ct
            prev = ct
        return out
    except ImportError:
        pass
    from Crypto.Cipher import AES
    return AES.new(key, AES.MODE_CBC, iv).encrypt(data)

def sign_example(payload_obj: dict, key: bytes) -> str:
    """The PocketUni X-Sign scheme — TEMPLATE for custom sign headers.
    plaintext = compact JSON of the obj, PKCS#7, AES-128-CBC with random IV,
    base64(iv + ciphertext). Adjust fields/field order to the target's signer class.
    NOTE: json.dumps compact separators=(',',':') — spaces change the ciphertext.
    """
    plain = json.dumps(payload_obj, separators=(",", ":")).encode()
    pad = 16 - len(plain) % 16
    plain += bytes([pad] * pad)
    iv = os.urandom(16)
    return base64.b64encode(iv + _aes_cbc_encrypt(plain, key, iv)).decode()

def nonce_uuid() -> str:
    """java.util.UUID-compatible string (8-4-4-4-12). uuid4 already matches."""
    return str(uuid.uuid4())

def java_uuid_hex() -> str:
    """Some signers build UUIDs from 16 hex bytes (32 chars, no dashes)."""
    return uuid.uuid4().hex

# ---------------- probe boilerplate ----------------
def probe(base_url, path, payload, headers_fn, tag, cut=800, token_ctx=None,
          relogin=None, method="POST"):
    """One-shot probe with auto-relogin. Returns the parsed response.
    headers_fn(token_ctx) -> dict ; relogin() -> new token_ctx (dict) or None.
    method: "POST" (default) or "GET" — Retrofit @GET routes 404 on POST.
    """
    token_ctx = dict(token_ctx or {})
    for attempt in (1, 2):
        headers = headers_fn(token_ctx)
        body = json.dumps(payload).encode() if method.upper() != "GET" else None
        st, raw = req(method.upper(), base_url.rstrip("/") + "/" + path.lstrip("/"),
                      headers, body)
        m = jload(raw.decode("utf-8", "replace"))
        if is_ok(m) or not relogin:
            break
        fresh = relogin()
        if not fresh:
            break
        token_ctx = fresh
    print(f"[{tag}] HTTP {st} code={code_of(m) if isinstance(m, dict) else '?'}")
    txt = json.dumps(m, ensure_ascii=False)
    print(txt[:cut])
    return m
