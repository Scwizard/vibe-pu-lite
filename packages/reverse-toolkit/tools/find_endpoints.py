#!/usr/bin/env python3
"""Extract the complete HTTP API surface from jadx (or any Java) sources.

Usage:  python find_endpoints.py <jadx_sources_dir> [--filter <substr>]

Finds every Retrofit-style annotation (@GET/@POST/@PUT/@DELETE/@PATCH/@Multipart/@Streaming)
and prints: file -> endpoint path -> method signature (name + params).
This is THE map for a Retrofit app: one grep pass replaces hours of class-reading.

Non-Retrofit targets (okhttp used manually): also grep for ".url(" / "new Request.Builder"
and String constants containing "/api/" — the --filter mode helps.
"""
import os, re, sys, io

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

ANN_RE = re.compile(r'@\s*(GET|POST|PUT|DELETE|PATCH|HTTP|Streaming|Multipart)\b\s*(\(([^)]*)\))?', re.S)
SIG_RE = re.compile(r'^\s*(?:public\s+)?(?:default\s+)?(\w[\w<>,\s\[\]]*?)\s+(\w+)\s*\(([^;{]*)\)\s*;', re.M)

def parse_file(path):
    try:
        src = open(path, encoding="utf-8", errors="replace").read()
    except Exception:
        return []
    out = []
    pos = 0
    for m in ANN_RE.finditer(src):
        verb = m.group(1)
        arg = m.group(3) or ""
        # find the path literal in the annotation arg (first string)
        s = re.search(r'["\']([^"\']+)["\']', arg)
        p = s.group(1) if s else ""
        # the method signature follows the annotation: take the next 400 chars
        tail = src[m.end():m.end() + 600]
        sig = SIG_RE.search(tail)
        if sig:
            rtype, name, params = sig.group(1).strip(), sig.group(2), sig.group(3).strip()
            # @Url-parameter interfaces are HTTP-client plumbing (ttnet/okhttp
            # internal APIs), not the app's endpoint map — skip them.
            if "@Url" in params:
                continue
            out.append((verb, p, name, params, rtype))
        else:
            out.append((verb, p, "?", "?", "?"))
    return out

def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    root = sys.argv[1]
    filt = sys.argv[3].lower() if len(sys.argv) > 3 and sys.argv[2] == "--filter" else None
    total = 0
    by_file = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".git", "build")]
        for fn in filenames:
            if not fn.endswith(".java"):
                continue
            p = os.path.join(dirpath, fn)
            eps = parse_file(p)
            if not eps:
                continue
            rel = os.path.relpath(p, root)
            by_file.setdefault(rel, []).extend(eps)
    for rel in sorted(by_file):
        for verb, path, name, params, rtype in by_file[rel]:
            line = f"{rel}  [{verb}] {path}  -> {name}({params[:90]})"
            if filt and filt not in line.lower():
                continue
            print(line)
            total += 1
    print(f"\nTOTAL endpoints: {total} in {len(by_file)} interface files")
    return 0

if __name__ == "__main__":
    sys.exit(main())
