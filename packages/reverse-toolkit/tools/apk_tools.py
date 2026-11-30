#!/usr/bin/env python3
"""APK build/sign/verify helpers for a clone pipeline.

Usage:
  python apk_tools.py buildcheck <build.log>                 # parse a flutter/gradle log
  python apk_tools.py sign <unsigned.apk> <keystore> [pass]  # zipalign + apksigner + verify + md5
  python apk_tools.py symbols <apk.apk> <marker1> [marker2..] # grep artifact for markers
  python apk_tools.py zipinfo <apk.apk> [substr]             # list zip entries

Requires Android build-tools on PATH or ANDROID_HOME set (zipalign, apksigner).
Default: debug keystore %USERPROFILE%\.android\debug.keystore (pass: android, alias: androiddebugkey).
"""
import hashlib, os, re, subprocess, sys, io, zipfile, glob

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

def find_build_tools():
    home = os.environ.get("ANDROID_HOME") or os.environ.get("ANDROID_SDK_ROOT")
    cands = []
    if home:
        cands.append(os.path.join(home, "build-tools"))
        cands.append(home)
    for base in cands:
        if not os.path.isdir(base):
            continue
        vers = sorted(glob.glob(os.path.join(base, "[0-9]*")), reverse=True)
        for v in vers + [base]:
            if os.path.exists(os.path.join(v, "apksigner" + (".bat" if os.name == "nt" else ""))):
                return v
    return None

def bt(bin, v=None):
    v = v or find_build_tools()
    return os.path.join(v, bin + (".bat" if os.name == "nt" else ""))

def md5(p):
    h = hashlib.md5()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest().upper()

def cmd(argv):
    print("$", " ".join(str(a) for a in argv))
    r = subprocess.run([str(a) for a in argv], capture_output=True, text=True)
    if r.stdout.strip():
        print(r.stdout.strip()[:800])
    if r.stderr.strip():
        print("[stderr]", r.stderr.strip()[:400])
    return r.returncode

def buildcheck(logpath):
    raw = open(logpath, "rb").read()
    t = None
    for enc in ("utf-8", "utf-16"):
        try:
            t = raw.decode(enc)
            break
        except Exception:
            continue
    t = t or raw.decode("utf-8", "replace")
    lines = t.splitlines()
    print(f"{os.path.basename(logpath)} lines: {len(lines)}")
    bad = 0
    for l in lines:
        s = l.strip()
        if s.startswith("e: ") or s.startswith("Error:") or "FAILURE" in l or "What went wrong" in l or "Built build" in l or "daemon has disappeared" in l:
            print(">>", s[:170])
            if s.startswith("e: ") or "FAILURE" in l:
                bad += 1
    print("RESULT:", "FAIL" if bad else "PASS (no compile errors seen)")
    return bad

def sign(apk, keystore, kpass="android", alias="androiddebugkey", kkeypass=None):
    tmp = os.path.join(os.path.dirname(os.path.abspath(apk)), ".aligned_tmp.apk")
    if cmd([bt("zipalign"), "-f", "4", apk, tmp]) != 0:
        print("zipalign FAILED"); return 1
    argv = [bt("apksigner"), "sign", "--ks", keystore, "--ks-pass", f"pass:{kpass}",
            "--ks-key-alias", alias, "--out", apk, tmp]
    if kkeypass:
        argv[4:4] = ["--key-pass", f"pass:{kkeypass}"]
    if cmd(argv) != 0:
        print("apksigner FAILED"); return 1
    if cmd([bt("apksigner"), "verify", apk]) != 0:
        print("verify FAILED"); return 1
    os.remove(tmp)
    print(f"signed+verified  md5={md5(apk)}  size={os.path.getsize(apk)}")
    return 0

def _blob_names(z):
    names = z.namelist()
    # Flutter kernel/snapshot; otherwise all dex + native libs + assets
    kernel = [n for n in names if "kernel_blob" in n or "flutter_assets" in n]
    if kernel:
        return kernel
    return [n for n in names if n.endswith(".dex") or n.endswith(".so") or n.startswith("assets/")]

def symbols(apk, markers):
    z = zipfile.ZipFile(apk)
    blob = b"".join(z.read(n) for n in _blob_names(z))
    print(f"searched {len(blob)//(1<<20)} MB across {_blob_names(z)[:4]}{'...' if len(_blob_names(z))>4 else ''}")
    ok = True
    for m in markers:
        found = m.encode("utf-8") in blob
        ok = ok and found
        print(f"  marker {m!r}: {found}")
    print("RESULT:", "ALL MARKERS PRESENT" if ok else "MISSING MARKERS — change did not ship")
    return 0 if ok else 1

def zipinfo(apk, substr=None):
    z = zipfile.ZipFile(apk)
    n = 0
    for info in z.infolist():
        if substr and substr.lower() not in info.filename.lower():
            continue
        print(f"{info.file_size:>12}  {info.filename}")
        n += 1
        if n > 200:
            print("... (truncated at 200)")
            break
    return 0

def main():
    if len(sys.argv) < 3:
        print(__doc__); return 1
    op, rest = sys.argv[1], sys.argv[2:]
    if op == "buildcheck":
        return buildcheck(rest[0])
    if op == "sign":
        return sign(rest[0], rest[1], rest[2] if len(rest) > 2 else "android")
    if op == "symbols":
        return symbols(rest[0], rest[1:])
    if op == "zipinfo":
        return zipinfo(rest[0], rest[1] if len(rest) > 1 else None)
    print("unknown op:", op); return 1

if __name__ == "__main__":
    sys.exit(main())
