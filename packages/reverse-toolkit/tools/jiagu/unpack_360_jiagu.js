/*
 * 360-jiagu (libjiagu) memory unpacker — reusable template.
 *
 * Provenance: battle-tested against com.xyhui (pu-7.1.39.apk, 360 jiagu,
 * Android 9 / arm64, BlueStacks + frida 17) -> 16 decrypted dex, ~101 MB,
 * 31,507 java files after jadx. See ANDROID_360_JIAGU_UNPACK.md.
 *
 * Layers:
 *   1) fork block           (360 runs real code in forked children)
 *   2) dlopen monitor       (decorative: reports packer lib loads)
 *   3) art::ClassLinker::DefineClass hook  <-- MAIN PATH, pure native, no Java
 *   4) Java-level DexFile mCookie enumeration (fallback, needs Java bridge)
 *   5) blind memory scan for 'dex\n035\0' + adler32 verify (last resort)
 *
 * HARD-WON RULES:
 *   - frida 17+: use Module.findGlobalExportByName(name); the old
 *     Module.getExportByName(null, name) silently throws "not a function".
 *   - NEVER let the Java bridge be required for the main path: at spawn time
 *     'Java' is not defined yet -> a Java.perform() in an unguarded path caused
 *     a 3687-line error avalanche in the original run.
 *   - Dumping must be native (frida File API). Java bridge = optional extra.
 *
 * CONFIG: change PKG below (or pass via frida -e).
 */
'use strict';

const PKG = 'com.xyhui';                          // <-- target package
const OUT_DIR = '/data/data/' + PKG + '/files/dumps';
const PS = Process.pointerSize;
const seen = new Set();
let dumpCount = 0;

function log(s) { try { console.log(s); } catch (e) { try { send(s); } catch (e2) {} } }
function hasJava() { try { return typeof Java !== 'undefined' && Java.available; } catch (e) { return false; } }

/* create output dir purely in native land (NO Java) */
function ensureOutDir() {
    // The app's own /data/data/<pkg>/files exists and is writable by the app uid.
    // frida's File API writes as the app uid, so 'files' already exists; we only
    // need the subdir, which mkdir() creates.
    try {
        const d = new File(OUT_DIR, 'rb');
        d.close();
        log('[=] out dir already present: ' + OUT_DIR);
        return;
    } catch (e) {}
    try {
        // frida has no mkdir; create it through a Java call ONLY if available
        if (hasJava()) {
            Java.perform(function () {
                const F = Java.use('java.io.File');
                const d = F.getInstance(OUT_DIR);
                if (!d.exists()) d.mkdirs();
            });
            log('[+] out dir created via Java bridge');
        } else {
            log('[!] Java bridge unavailable and out dir missing — pre-create it via adb:\n'
              + '    adb shell "su -c \'mkdir -p ' + OUT_DIR + '\'"');
        }
    } catch (e) { log('[-] ensureOutDir: ' + e); }
}

function saveDex(data, size, tag) {
    const key = data.toString();
    if (seen.has(key)) return false;
    seen.add(key);
    try {
        const buf = data.readByteArray(size);
        const file = new File(OUT_DIR + '/classes' + (++dumpCount) + '_' + tag + '.dex', 'wb');
        file.write(buf);
        file.close();
        log('[+] dumped classes' + dumpCount + '_' + tag + '.dex (' + size + ' bytes) -> ' + OUT_DIR);
        return true;
    } catch (e) {
        dumpCount--;
        log('[-] dump write failed: ' + e);
        return false;
    }
}

/* ---------- 1) fork block ---------- */
(function () {
    const forkSym = Module.findGlobalExportByName('fork');
    if (!forkSym) { log('[*] fork symbol not found, skip'); return; }
    let errnoPtr = null;
    try {
        const errLoc = Module.findGlobalExportByName('__errno_location');
        if (errLoc) errnoPtr = new NativeFunction(errLoc, 'pointer', [])();
    } catch (e) {}
    const cb = new NativeCallback(function () {
        log('[!] fork() blocked');
        if (errnoPtr) errnoPtr.writeS32(1);          // EPERM
        return -1;
    }, 'int', []);
    try {
        Interceptor.replace(forkSym, cb);
        log('[+] fork hook active');
    } catch (e) { log('[-] fork hook fail: ' + e); }
})();

/* ---------- 2) dlopen monitor (decorative) ---------- */
(function () {
    const linker = Process.findModuleByName(PS === 8 ? 'linker64' : 'linker');
    if (!linker) { log('[-] linker not found'); return; }
    let sym = null;
    try {
        sym = linker.findExportByName('android_dlopen_ext') || linker.findExportByName('dlopen');
    } catch (e) {}
    if (!sym) { log('[-] dlopen export not found (harmless)'); return; }
    const reg = PS === 8 ? 'x0' : 'r0';
    Interceptor.attach(sym, {
        onEnter: function (args) {
            try {
                const lib = this.context[reg].readCString();
                if (lib && /libjiagu|libjgdtc|libshell|libDexHelper|libSecShell|ijiami|zxprotect|StubApp/i.test(lib)) {
                    log('[*] [packer-dlopen] ' + lib);
                }
            } catch (e) {}
        }
    });
    log('[+] dlopen monitor active');
})();

/* ---------- dex validation: art::DexFile layout ---------- */
function validateDexPtr(p) {
    try {
        if (!p || p.isNull()) return null;
        const data = p.add(PS).readPointer();          // begin_
        const size = p.add(PS * 2).readUInt();         // size_
        if (size < 0x200 || size > 512 * 1024 * 1024) return null;
        if (!data || data.isNull()) return null;
        if (data.readU8() !== 0x64 || data.add(1).readU8() !== 0x65 ||
            data.add(2).readU8() !== 0x78 || data.add(3).readU8() !== 0x0a) return null;   // 'd','e','x','\n'
        return { data: data, size: size };
    } catch (e) { return null; }
}

/* ---------- 3) DefineClass hook (MAIN PATH) ---------- */
(function () {
    const libart = Process.findModuleByName('libart.so');
    if (!libart) { log('[-] libart.so not found'); return; }
    const re = /ClassLinker.*DefineClass.*DexFile/;
    const cands = [];
    try {
        for (const e of libart.enumerateSymbols()) {
            if (re.test(e.name)) cands.push(e);
        }
    } catch (e) { log('[-] enumerateSymbols: ' + e); }
    log('[+] DefineClass candidates: ' + cands.length + (cands.length ? ' (' + cands[0].name.slice(0, 70) + '...)' : ''));
    for (const c of cands) {
        try {
            Interceptor.attach(c.address, {
                onEnter: function (args) {
                    // adaptive: the DexFile* sits at a different arg index across
                    // ART versions/ABIs — scan the first few pointer args.
                    for (let i = 0; i < 5; i++) {
                        let p = null;
                        try { p = args[i]; } catch (e) { break; }
                        const d = validateDexPtr(p);
                        if (d) { saveDex(d.data, d.size, 'dc'); return; }
                    }
                }
            });
        } catch (e) { log('[-] attach failed: ' + e); }
    }
    log('[+] DefineClass hooks installed');
})();

/* ---------- 4) Java-level DexFile enumeration (fallback) ---------- */
function enumDexFiles() {
    if (!hasJava()) { log('[-] java bridge unavailable (fallback layer skipped)'); return; }
    Java.perform(function () {
        try {
            const ClassLoader = Java.use('java.lang.ClassLoader');
            const Thread = Java.use('java.lang.Thread');
            const visited = {};
            function walk(cl) {
                if (cl === null) return;
                let h = -1;
                try { h = cl.hashCode(); } catch (e) { return; }
                if (visited[h]) return;
                visited[h] = true;
                try {
                    const f = cl.getClass().getDeclaredField('pathList');
                    f.setAccessible(true);
                    const pl = f.get(cl);
                    if (pl !== null) {
                        const els = pl.getDexElements();
                        for (let i = 0; i < els.length; i++) {
                            try {
                                const mf = els[i].getClass().getDeclaredField('mDexFile');
                                mf.setAccessible(true);
                                const df = mf.get(els[i]);
                                if (df === null) continue;
                                const cf = df.getClass().getDeclaredField('mCookie');
                                cf.setAccessible(true);
                                const d = validateDexPtr(ptr(cf.getLong(df)));
                                if (d) saveDex(d.data, d.size, 'java');
                            } catch (e) {}
                        }
                    }
                } catch (e) {}
                try { walk(cl.getParent()); } catch (e) {}
            }
            walk(ClassLoader.getSystemClassLoader());
            try { walk(Thread.currentThread().getContextClassLoader()); } catch (e) {}
            log('[*] java-level DexFile walk done');
        } catch (e) { log('[-] java walk error: ' + e); }
    });
}

/* ---------- 5) blind memory scan (adler32 verified) ---------- */
function adler32(bytes) {
    let a = 1, b = 0;
    const MOD = 65521;
    for (let i = 0; i < bytes.length; i++) {
        a = (a + bytes[i]) % MOD;
        b = (b + a) % MOD;
    }
    return ((b << 16) | a) >>> 0;
}

function blindScan() {
    let ranges = [];
    try { ranges = Process.enumerateRanges('r--'); } catch (e) { log('[-] enumerateRanges: ' + e); return; }
    log('[*] blind scan: ' + ranges.length + ' readable ranges');
    let hits = 0;
    for (const r of ranges) {
        if (r.size < 0x2000 || r.size > 400 * 1024 * 1024) continue;
        let matches = [];
        try { matches = Memory.scanSync(r.base, r.size, '6465780a30333500'); } catch (e) { continue; }
        for (const hit of matches.slice(0, 40)) {
            try {
                const fsize = hit.address.add(32).readUInt();
                if (fsize < 0x2000 || fsize > 300 * 1024 * 1024) continue;
                if (fsize > r.size - hit.address.sub(r.base)) continue;
                const cksum = hit.address.add(8).readUInt();
                const buf = hit.address.add(12).readByteArray(fsize - 12);
                if (adler32(buf) !== (cksum >>> 0)) continue;
                if (saveDex(hit.address, fsize, 'scan')) hits++;
            } catch (e) {}
        }
    }
    log('[*] blind scan done, ' + hits + ' verified dex(es)');
}

/* ---------- orchestration ---------- */
setTimeout(ensureOutDir, 0);
log('[=] unpacker loaded for ' + PKG + ', waiting for app to initialize...');
setTimeout(enumDexFiles, 15000);
setTimeout(enumDexFiles, 30000);
setTimeout(blindScan, 45000);
setTimeout(function () {
    log('[=] summary: ' + dumpCount + ' dex dumped to ' + OUT_DIR);
}, 80000);
