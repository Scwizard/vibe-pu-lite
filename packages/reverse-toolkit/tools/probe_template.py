#!/usr/bin/env python3
"""Copy-me probe template for a NEW APK target (stdlib only).

How to use (REVERSE_PLAYBOOK.md §8):
  1. Save as scripts/probe_<target>.py next to a state file.
  2. Fill the CONFIG block: base URL, UA, signer, login.
  3. Add your endpoints under PROBES and run:  python probe_<target>.py

The template handles: state file, auto-relogin on 401, retries, JSON dumps,
and a 'list shape' report that prints the exact field names of the first item
(the #1 cause of clone bugs is trusting decompiled field names over live ones).
"""
import json, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import netlib  # noqa: E402

# ============================ CONFIG ============================
TARGET_NAME = "target"                      # used in state filename
BASE_URL = "https://api.example.com/"       # no trailing slash needed, netlib trims
UA = "client:Android version:1.0 Product:Test OsVersion:14"   # copy EXACTLY from source
SIGN_KEY = bytes([0x00]) * 16               # from the signer class (byte[] literal)
STATE_FILE = os.path.join(HERE, f"state_{TARGET_NAME}.json")

LOGIN_PATH = "user/login"                   # endpoint that returns the token
LOGIN_PAYLOAD = {"username": "REPLACE", "password": "REPLACE"}

# Where the token lives in the login response and how headers are built.
# Adjust to the target (see the signer + header-building classes in the decompile).
def headers_fn(ctx):
    h = {"User-Agent": UA, "Content-Type": "application/json"}
    if ctx.get("token"):
        h["Authorization"] = "Bearer " + ctx["token"]       # e.g. "Bearer %s:%s" % (token, id)
    if ctx.get("sign_key"):
        # custom sign header template (PocketUni style):
        # h["X-Sign"] = netlib.sign_example(
        #     {"echo": netlib.nonce_uuid(), "client": "android", "timestamp": str(int(time.time()))},
        #     SIGN_KEY)
        pass
    return h

def do_login():
    """Call the login endpoint; return a fresh token_ctx dict, or None on failure."""
    st, raw = netlib.req("POST", BASE_URL + LOGIN_PATH,
                         {"User-Agent": UA, "Content-Type": "application/json"},
                         json.dumps(LOGIN_PAYLOAD).encode())
    m = netlib.jload(raw.decode("utf-8", "replace"))
    if not netlib.is_ok(m):
        print("LOGIN FAILED:", json.dumps(m, ensure_ascii=False)[:300])
        return None
    d = (m.get("data") or {}) if isinstance(m.get("data"), dict) else {}
    ctx = {"token": str(d.get("token") or ""), "uid": str(d.get("uid") or d.get("id") or "")}
    if not ctx["token"]:
        print("LOGIN OK BUT NO TOKEN FIELD — inspect response:", json.dumps(m, ensure_ascii=False)[:600])
        return None
    return ctx

# ============================ PROBES ============================
# Add one tuple per endpoint: (tag, path, payload)
PROBES = [
    ("home", "home/info", {}),
    # ("list", "items/list", {"page": 1, "limit": 10}),
]

# ============================ RUN ============================
def main():
    ctx = netlib.load_state(STATE_FILE)
    # verify the cached token with the first probe; relogin once if it died
    m = netlib.probe(BASE_URL, PROBES[0][1], PROBES[0][2], headers_fn,
                     PROBES[0][0], token_ctx=ctx, relogin=do_login)
    if netlib.is_ok(m):
        if not ctx.get("token"):
            ctx = do_login() or {}
        netlib.save_state(STATE_FILE, ctx)
    for tag, path, payload in PROBES[1:]:
        netlib.probe(BASE_URL, path, payload, headers_fn, tag, token_ctx=ctx, relogin=do_login)
    # ---- list shape report: the single most valuable output ----
    for tag, path, payload in PROBES:
        if not isinstance(payload, dict):
            continue
        m = netlib.probe(BASE_URL, path, payload, headers_fn, tag + ".shape", cut=200, token_ctx=ctx)
        items = netlib.list_of(m) if isinstance(m, dict) else []
        if items and isinstance(items[0], dict):
            print(f"\n=== {tag}: {len(items)} items, fields of item[0]:")
            print(sorted(items[0].keys()))
            print(json.dumps(items[0], ensure_ascii=False)[:500])

if __name__ == "__main__":
    main()
