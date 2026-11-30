/*
 * 360-jiagu anti-emulator / anti-VM bypass — reusable template.
 *
 * Provenance: used against com.xyhui on BlueStacks 5 (x86_64 + houdini).
 * 360 probes /proc and /sys for emulator/root/debug traces and suicides when it
 * finds them (observed as an instant crash on start).
 *
 * What it does:
 *   a) remaps /proc/cpuinfo, /proc/version, /proc/meminfo to pre-staged fake files
 *   b) remembers the fd of any /proc/<pid>/maps open and, on read(), rewrites the
 *      buffer to drop houdini / X86Bridge / BlueStacks lines
 *   c) logs every /proc and /sys open so you can SEE what the packer probes
 *
 * Pre-staging (do this BEFORE running; see ANDROID_360_JIAGU_UNPACK.md §6):
 *   adb shell "su -c 'cp /proc/cpuinfo /data/local/tmp/fake_cpuinfo'"
 *   then hand-edit the fake files to remove emulator fingerprints.
 *
 * frida 17 NOTE: the original version used Module.getExportByName(null, n),
 * which throws "TypeError: not a function" on frida 17 -> the whole spoof layer
 * silently died while the unpacker still succeeded. Fixed below.
 */
'use strict';

const FAKE = {
    '/proc/cpuinfo': '/data/local/tmp/fake_cpuinfo',
    '/proc/version': '/data/local/tmp/fake_version',
    '/proc/meminfo': '/data/local/tmp/fake_meminfo'
};
const mapsFds = {};

function log(o) { try { send(o); } catch (e) {} }

/* frida 17-safe global export lookup */
function globalExport(name) {
    try {
        if (Module.findGlobalExportByName) return Module.findGlobalExportByName(name);
    } catch (e) {}
    try { return Module.getExportByName(null, name); } catch (e) { return null; }
}

function hookOpen(name, hasDirfd) {
    const fn = globalExport(name);
    if (!fn) { log({ t: 'no-symbol', name: name }); return; }
    Interceptor.attach(fn, {
        onEnter: function (args) {
            try {
                const path = hasDirfd ? args[1].readCString() : args[0].readCString();
                if (!path) return;
                if (path.indexOf('/proc') === 0 || path.indexOf('/sys/') === 0) {
                    log({ t: 'open', path: path });
                }
                if (FAKE[path]) {
                    log({ t: 'remap', from: path, to: FAKE[path] });
                    const p = Memory.allocUtf8String(FAKE[path]);
                    if (hasDirfd) { args[1] = p; } else { args[0] = p; }
                } else if (/\/proc\/(\d+|self|thread-self)\/maps$/.test(path)) {
                    this.isMaps = true;
                }
            } catch (e) {}
        },
        onLeave: function (rv) {
            try {
                if (this.isMaps && rv.toInt32() >= 0) mapsFds[rv.toInt32()] = true;
            } catch (e) {}
        }
    });
}

function filterMaps(buf, n) {
    try {
        const s = buf.readUtf8String(n);
        if (s === null) return n;
        if (s.indexOf('houdini') === -1 && s.indexOf('X86Bridge') === -1 && s.indexOf('bluestacks') === -1) return n;
        const out = [];
        for (const line of s.split('\n')) {
            if (line.indexOf('houdini') !== -1 || line.indexOf('X86Bridge') !== -1 || line.indexOf('bluestacks') !== -1) continue;
            out.push(line);
        }
        const res = out.join('\n') + '\n';
        buf.writeUtf8String(res);
        return res.length;
    } catch (e) { return n; }
}

function hookRead() {
    const fn = globalExport('read');
    if (!fn) { log({ t: 'no-symbol', name: 'read' }); return; }
    Interceptor.attach(fn, {
        onEnter: function (args) {
            this.fd = args[0].toInt32();
            this.buf = args[1];
        },
        onLeave: function (rv) {
            try {
                if (mapsFds[this.fd] && rv.toInt32() > 0) {
                    const nn = filterMaps(this.buf, rv.toInt32());
                    if (nn !== rv.toInt32()) {
                        log({ t: 'maps-filter', fd: this.fd, before: rv.toInt32(), after: nn });
                        this.returnValue = ptr(nn);
                    }
                }
            } catch (e) {}
        }
    });
}

hookOpen('open', false);
hookOpen('openat', true);
hookRead();
log({ t: 'loaded', note: 'anti-emulator spoof active' });
