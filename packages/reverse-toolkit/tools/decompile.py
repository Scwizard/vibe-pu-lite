#!/usr/bin/env python3
"""Decompile an APK with jadx (auto-finds a local install).

Usage:  python decompile.py <app.apk> [--out <dir>] [--no-res]

Searches for jadx in: PATH, ANDROID_HOME/tools, common locations, and
<jadx-dir> next to this script's parent (drop jadx bin there and it just works).
Falls back to instructing install if not found.

jadx flags: -d out dir, --no-res to skip resources (faster; use apktool for resources),
--deobf is OFF by default (obfuscated names are still greppable and stable).
"""
import os, shutil, subprocess, sys

def _is_jadx_dir(g):
    if not os.path.isdir(g):
        return False
    binx = os.path.join(g, "bin")
    if os.path.exists(os.path.join(binx, "jadx" + (".bat" if os.name == "nt" else ""))):
        return True
    # jadx-zip layout: bin/ directly under the extracted folder name
    for root, dirs, _ in os.walk(g):
        if "bin" in dirs and os.path.exists(os.path.join(root, "bin", "jadx" + (".bat" if os.name == "nt" else ""))):
            return True
    return False

def find_jadx():
    env = os.environ.get("JADX_HOME")
    p = shutil.which("jadx")
    if p:
        return [p]
    here = os.path.dirname(os.path.abspath(__file__))
    guesses = []
    if env:
        guesses.append(env)
    for base in (here, os.getcwd(), os.path.dirname(os.getcwd()),
                 os.path.dirname(os.path.dirname(here))):
        for sub in ("jadx", "tools", "tools\jadx", "jadx\bin", "..\tools"):
            guesses.append(os.path.normpath(os.path.join(base, sub)))
    guesses += [r"C:\tools\jadx", r"/opt/jadx",
                os.path.expanduser("~/jadx"), os.path.expanduser("~/tools/jadx")]
    home = os.environ.get("ANDROID_HOME")
    if home:
        guesses.append(os.path.join(home, "tools", "jadx"))
    for g in guesses:
        if not _is_jadx_dir(g):
            continue
        # locate the actual bin dir (may be g/bin or nested)
        for root, dirs, _ in os.walk(g):
            if "bin" in dirs:
                exe = os.path.join(root, "bin", "jadx" + (".bat" if os.name == "nt" else ""))
                if os.path.exists(exe):
                    return [exe]
    return None

def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    apk = sys.argv[1]
    out = None
    no_res = "--no-res" in sys.argv
    for i, a in enumerate(sys.argv):
        if a == "--out" and i + 1 < len(sys.argv):
            out = sys.argv[i + 1]
    if out is None:
        base = os.path.splitext(os.path.basename(apk))[0]
        out = base + "_jadx"
    jadx = find_jadx()
    if not jadx:
        print("jadx not found. Install: https://github.com/skylot/jadx/releases")
        print("then place it in PATH or next to this toolkit (../jadx/bin/jadx).")
        return 1
    argv = list(jadx) + ["-d", out, "--show-bad-code"]
    if no_res:
        argv.append("--no-res")
    argv.append(apk)
    print("$", " ".join(argv))
    r = subprocess.run(argv, capture_output=True, text=True)
    tail = (r.stderr or r.stdout or "").strip().splitlines()[-5:]
    print("\n".join(tail))
    # jadx exits 1 when SOME classes fail (normal — usually 1-5%); success =
    # the sources tree exists with real content.
    srcdir = os.path.join(out, "sources")
    if os.path.isdir(srcdir):
        n = sum(len(fs) for _, _, fs in os.walk(srcdir))
        print(f"\nOK: sources at {srcdir}  ({n} files)")
        print("next:  python find_endpoints.py <that dir>   &&   python find_secrets.py <that dir>")
        return 0
    print("FAILED: no sources tree produced")
    return 1

if __name__ == "__main__":
    sys.exit(main())
