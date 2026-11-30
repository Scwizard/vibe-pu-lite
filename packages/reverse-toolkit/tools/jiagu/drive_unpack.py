#!/usr/bin/env python3
"""Drive the 360-jiagu unpacker against a running emulator/device (frida).

Usage:
  python drive_unpack.py <package> [--wait 120] [--host 127.0.0.1:27042]
                         [--script unpack_360_jiagu.js] [--spawn] [--no-spoof]

What it does (mirrors the proven com.xyhui run):
  1. connect to frida-server (default: adb-forwarded 127.0.0.1:27042)
  2. dev.spawn([pkg]) -> attach -> load script -> resume
  3. keep the process alive for --wait seconds (default 120; the original run
     needed 90~120s for all lazily-decrypted dex to be handed to ART)
  4. print the adb commands to pull /data/data/<pkg>/files/dumps

Prereqs (see ANDROID_360_JIAGU_UNPACK.md §6):
  adb forward tcp:27042 tcp:27042
  frida-server matching the DEVICE arch running as root
  fake /proc files staged in /data/local/tmp (if using the spoof layer)
"""
import argparse, os, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))

def load_source(path):
    with open(path, encoding='utf-8') as f:
        return f.read()

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('package')
    ap.add_argument('--wait', type=int, default=120)
    ap.add_argument('--host', default='127.0.0.1:27042')
    ap.add_argument('--script', default=os.path.join(HERE, 'unpack_360_jiagu.js'))
    ap.add_argument('--spoof', default=os.path.join(HERE, 'spoof_360.js'))
    ap.add_argument('--no-spoof', action='store_true')
    args = ap.parse_args()

    try:
        import frida
    except ImportError:
        print('pip install frida  (and push frida-server to the device)')
        return 1

    mgr = frida.get_device_manager()
    dev = None
    for cand in (args.host, '127.0.0.1:5555'):
        try:
            dev = mgr.add_device(cand)
            print('[*] device:', cand)
            break
        except Exception as e:
            print('[-]', cand, 'failed:', str(e)[:120])
    if dev is None:
        try:
            dev = frida.get_usb_device(timeout=10)
            print('[*] device: usb', dev.id)
        except Exception as e:
            print('[-] no device:', e)
            return 1

    src = load_source(args.script)
    if not args.no_spoof and os.path.exists(args.spoof):
        src = load_source(args.spoof) + '\n\n' + src      # spoof first, then unpack
        print('[*] spoof layer prepended')

    print('[*] spawning', args.package)
    pid = dev.spawn([args.package])
    session = dev.attach(pid)
    script = session.create_script(src)
    script.on('message', lambda m, d: print('[msg]', m))
    script.load()
    dev.resume(pid)
    print('[*] resumed, waiting %ds ...' % args.wait)
    try:
        time.sleep(args.wait)
    except KeyboardInterrupt:
        pass
    try:
        session.detach()
    except Exception:
        pass
    pkg = args.package
    out = '/data/data/%s/files/dumps' % pkg
    print('[=] finished. Pull the dumps:')
    print('    adb shell "su -c \'cp -r %s /data/local/tmp/dumps\'"' % out)
    print('    adb pull /data/local/tmp/dumps ./dumps')
    print('    jadx -d decompiled-app --show-bad-code dumps/classes*.dex')
    return 0

if __name__ == '__main__':
    sys.exit(main())
