#!/usr/bin/env python3
"""Grep decompiled sources for the constants that unlock the protocol.

Usage:  python find_secrets.py <jadx_sources_dir> [extra_regex ...]

Prints, grouped by file:
  * byte[] literals          (crypto keys:  new byte[]{0x79,0x79,...})
  * base64/hex long strings  (embedded keys, certs)
  * http(s) URL constants    (API bases, CDN hosts, upload hosts)
  * signing-related tokens   (X-Sign, sign, signKey, secret, AES, iv, timestamp, echo)
  * SDK/push/map keys        (api key, appkey, AppId, secret — case-insensitive)

Extra regexes (python re, case-insensitive) are appended after the built-ins.
"""
import os, re, sys, io

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

PATTERNS = {
    "byte-array-key":  re.compile(r'byte\s*\[\s*\]\s*=\s*new\s+byte\s*\[\]\s*\{[^}]{8,}\}', re.I),
    "long-b64-hex":    re.compile(r'["\'][0-9a-fA-F+/=]{32,}["\']'),
    "url-constant":    re.compile(r'["\']https?://[A-Za-z0-9._/-]+["\']'),
    "sign-token":      re.compile(r'(?i)\b(x-sign|x_signature|signkey|sign_key|secret|aeskey|aes_key|ivkey)\b'),
    "sdk-key":         re.compile(r'(?i)\b(api_?key|app_?key|app_?id|access_?key|push_?key|map_?key|umeng|jpush)\s*[=:]\s*["\'][^"\']{4,}["\']'),
    "header-name":     re.compile(r'addHeader\s*\(\s*["\'][A-Za-z-]{2,25}["\']'),
}

def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    root = sys.argv[1]
    args = sys.argv[2:]
    if "--" in args:                      # extra regexes after the '--' separator
        args = args[args.index("--") + 1:]
    extra = [re.compile(a, re.I) for a in args]
    hits = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".git", "build")]
        for fn in filenames:
            if not fn.endswith(".java"):
                continue
            p = os.path.join(dirpath, fn)
            try:
                src = open(p, encoding="utf-8", errors="replace").read()
            except Exception:
                continue
            filehits = []
            for label, rx in PATTERNS.items():
                for m in rx.finditer(src):
                    line_no = src.count("\n", 0, m.start()) + 1
                    filehits.append((line_no, label, m.group(0)[:140]))
            for rx in extra:
                for m in rx.finditer(src):
                    line_no = src.count("\n", 0, m.start()) + 1
                    filehits.append((line_no, "extra", m.group(0)[:140]))
            if filehits:
                hits[os.path.relpath(p, root)] = filehits
    for rel in sorted(hits):
        print(f"\n### {rel}  ({len(hits[rel])} hits)")
        # de-dupe, keep first 12 per file for noise control
        seen, shown = set(), 0
        for line_no, label, txt in hits[rel]:
            key = (label, txt[:60])
            if key in seen:
                continue
            seen.add(key)
            print(f"  L{line_no:<5} [{label}] {txt}")
            shown += 1
            if shown >= 12:
                print("  ... (truncated)")
                break
    return 0

if __name__ == "__main__":
    sys.exit(main())
