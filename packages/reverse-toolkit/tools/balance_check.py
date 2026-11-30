#!/usr/bin/env python3
"""String-aware bracket balance checker (Dart/JS/Python/Kotlin/Java).

Usage:  python balance_check.py <file1> [file2 ...]

Catches the #1 class of edit-tool damage (an unbalanced widget/brace tree)
BEFORE the compiler spits out 50 lines of noise. Counts () [] {} outside
strings/comments; reports any file where they don't balance, plus the first
line where the cumulative parenthesis balance goes negative (extra ')') or
the final deficit (missing ')').
"""
import os, sys, io

sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8", errors="replace")

def check(src):
    par = brk = brace = 0
    inStr = None
    esc = False
    inLine = False
    inBlock = 0
    line = 1
    minpar, minline = 0, 0
    for i, ch in enumerate(src):
        if ch == "\n":
            line += 1
            if inLine:
                inLine = False
            continue
        if inLine:
            continue
        if inBlock:
            if ch == "*" and i + 1 < len(src) and src[i+1] == "/":
                inBlock = 0
            continue
        if inStr:
            if esc:
                esc = False
            elif ch == "\\":
                esc = True
            elif ch == inStr:
                inStr = None
            continue
        if ch in ("'", '"', "`"):
            inStr = ch
            continue
        if ch == "/" and i + 1 < len(src):
            if src[i+1] == "/":
                inLine = True
                continue
            if src[i+1] == "*":
                inBlock = 1
                continue
        if ch == "(":
            par += 1
        elif ch == ")":
            par -= 1
            if par < minpar:
                minpar, minline = par, line
        elif ch == "[":
            brk += 1
        elif ch == "]":
            brk -= 1
        elif ch == "{":
            brace += 1
        elif ch == "}":
            brace -= 1
    return par, brk, brace, minpar, minline

def main():
    if len(sys.argv) < 2:
        print(__doc__); return 1
    bad = 0
    for p in sys.argv[1:]:
        src = open(p, encoding="utf-8").read()
        par, brk, brace, minpar, minline = check(src)
        name = os.path.basename(p)
        if par == 0 and brk == 0 and brace == 0:
            print(f"{name}: OK")
        else:
            bad += 1
            hint = f"extra ')' first at line {minline}" if minpar < 0 else f"missing ')' x{-par}"
            print(f"{name}: PROBLEM par={par} brk={brk} brace={brace} {hint}")
    return 1 if bad else 0

if __name__ == "__main__":
    sys.exit(main())
