# 360 加固（libjiagu）脱壳实战记录 + 可复用方案

> 样本：`pu-7.1.39.apk`（PocketUni，包名 `com.xyhui`，Android 9 / arm64，BlueStacks 5 + frida 17）
> 本文所有结论均由工作区实物证据支撑（脚本、日志、dump 产物、时间线），非推测。
> 记录日期：2026-09-02（脱壳），整理：2026-09-28。

---

## 0. 一句话结论

该 APK **确为 360 加固（libjiagu）**：DEX 中只有壳的 stub，真实业务代码
（`com/lut/*`、`com/pu/*`、`com/xyhui/*`）**完全不在 DEX 里**，是运行时由 `libjiagu.so`
解密后交给 ART 加载的。最终通过 **frida hook `art::ClassLinker::DefineClass`**
在内存中截获解密后的 DEX，dump 出 **16 个 dex（约 101 MB）**，jadx 反编译得到
**31,507 个 Java 文件**的完整源码。

---

## 1. 加固判定：5 分钟确认清单

对任何可疑 APK，按序跑这几条即可定性（本样本实测值已填好）：

```bash
python - <<'EOF'
import zipfile, re
z = zipfile.ZipFile('target.apk')
n = z.namelist()
d = z.read('classes.dex')
print('dex count:', len([x for x in n if re.match(r'classes\d*\.dex$', x)]))
print('dex magic :', d[:8])
for k in ['com/stub/StubApp','libjiagu','com/qihoo','ijiami','StubApplication',
          'com/tencent/StubShell','com/wrapper/proxyapplication','SecShell','libDexHelper']:
    print(f'  {k:32} -> {k.encode() in d}')
print('assets   :', [x for x in n if re.search(r'(?i)jiagu|ijiami|stub|shell|protect|\.dat$', x)])
print('libs     :', [x for x in n if re.search(r'(?i)jiagu|jgdtc|shield|protect', x)])
EOF
```

**本样本实测结果：**

| 判据 | 实测值 | 结论 |
|---|---|---|
| DEX 数量 | **1 个**（`classes.dex`，34,443,020 字节） | 单 dex 却 34 MB → 极可能是壳 dex |
| DEX 头部 | `dex\n035\x00` | 合法 dex（壳 dex 本身是合法的） |
| 含 `com/stub/StubApp` | **True** | ✅ 360 壳入口 |
| 含 `libjiagu` 字符串 | **True** | ✅ 360 特征 |
| `assets/libjiagu.so` | **存在**（718,608 字节） | ✅ 360 加固铁证 |
| `assets/libjiagu_a64.so` | **存在**（890,720 字节） | ✅ arm64 壳 so |
| 含 `com/lut/activity` | **False** | ⚠️ **真实代码不在 DEX 里** |
| 含 `com/pu/resources/api` | **False** | ⚠️ 同上 |
| 含 `com/xyhui` | **False** | ⚠️ 同上 |
| `com/qihoo` / `ijiami` / `StubApplication` | False | 排除 360 旧版/爱加密混淆项 |

**判定口径（重要）**：只要「有 `libjiagu*.so` 特征 + 真实业务包名在 DEX 中缺失」，
就是 360 加固。**只看壳类名会被绕过**（壳类名可被混淆），但 **`assets/libjiagu*.so`
这个文件名是壳的加载器硬需求，改不掉**——这是最可靠的指纹。

---

## 2. 为什么必须脱壳

对加固样本直接 jadx 反编译原始 APK，你只能拿到壳：

```
原始 APK 的 classes.dex  →  34 MB，全是 360 壳 + 混淆的假类
                            找不到任何一个业务类
```

而**脱壳产物**（`dumps/`）反编译后：

```
decompiled-app/sources/   →  31,507 个 java 文件
  com/lut/activity/       →  296 个（活动业务）
  com/pu/resources/api/   →   20 个（Retrofit 接口 = 完整 API 地图）
  com/xyhui/              →  593 个（App 主体）
```

差距就是「能不能做逆向」的区别。

---

## 3. 环境准备

| 项 | 本样本所用 | 说明 |
|---|---|---|
| 运行环境 | BlueStacks 5（Android 9，x86_64 + houdini 跑 arm 码） | 也可用真机；模拟器便于快照重试 |
| 注入框架 | **frida 17.x**（PC 端 `frida` python 包 + 设备端 `frida-server`） | ⚠️ 17.x 有 API 破坏性变更，见 §7 |
| 连接方式 | `adb forward tcp:27042 tcp:27042` → `frida.get_device_manager().add_device('127.0.0.1:27042')` | 比 `get_usb_device` 稳 |
| 反编译 | jadx（`-d out --show-bad-code`） | 大 dex 建议 `--no-res` 先出源码 |
| 提权 | `adb shell su -c ...`（BlueStacks 默认 root） | 需要能写 `/data/data/<pkg>/files` |

**frida-server 必须与设备架构匹配**：x86_64 模拟器上如果用 arm 版 frida-server 会直接
`ServerNotRunningError`（本样本真实踩过，见 §7）。

---

## 4. 核心原理：三条 dump 路径

360 加固的运行链是：**壳 so（libjiagu）解密 DEX → 交给 ART → ART 从内存加载**。
所以在「交给 ART」这个瞬间截获即可。脚本设计了三层，按可靠性排序：

### 路径 1（主力）：hook `art::ClassLinker::DefineClass`

```js
const re = /ClassLinker.*DefineClass.*DexFile/;
// libart.so 的导出符号里找候选（不同 Android 版本符号名略有差异）
Module.findGlobalExportByName  // frida ≥17；旧版 Module.getExportByName(null, ...)
```

命中后**自适应扫描参数**（不同 ABI/版本 DEX 指针在第几个参数不同），对每个候选指针做
`validateDexPtr()` 校验：

```js
function validateDexPtr(p) {
    const data = p.add(PS).readPointer();     // DexFile->begin_
    const size = p.add(PS * 2).readUInt();    // DexFile->size_
    if (size < 0x200 || size > 512*1024*1024) return null;
    if (data.readU8() !== 0x64 || data.add(1).readU8() !== 0x65 ||
        data.add(2).readU8() !== 0x78 || data.add(3).readU8() !== 0x0a) return null;  // 'd','e','x','\n'
    return { data, size };
}
```

这就是 `art::DexFile` 的内存布局（`begin_` 紧跟 vtable、`size_` 在其后）。
**命中即落盘**，用 frida 的 `File` API 直接写，**不经过 Java 层**（关键，见 §7 坑 2）。

### 路径 2（兜底）：Java 层枚举 `DexFile.mCookie`

反射走 `ClassLoader.pathList → dexElements → mDexFile → mCookie`，拿到同一个
`DexFile*` 再走 `validateDexPtr`。**依赖 Java bridge，早期 spawn 阶段不可用**，
所以只作为 15s/30s 的定时兜底。

### 路径 3（最后手段）：盲扫内存 + adler32 校验

```js
Memory.scanSync(range.base, range.size, '6465780a30333500');   // 'dex\n035\0'
// 用头部 fsize 限定范围，再校验 offset 8 的 adler32（覆盖 fsize-8 字节）
if (adler32(buf) !== (cksum >>> 0)) continue;
```

`adler32` 校验能**极大降低误报**（内存里随机出现 `dex\n035` 的概率不低，但校验和
同时匹配的概率极低）。本样本最终 16 个 dex 全部通过校验落盘。

---

## 5. 反检测层（spoof）：360 在检测什么、怎么骗

360 加固会探测**模拟器 / root / 调试器**，一旦命中就**自杀或跑假逻辑**（表现为
启动闪退）。实测 360 探测的入口是 `/proc` 与 `/sys`：

```js
// 1) 把敏感 /proc 文件重定向到预置的假文件
var FAKE = {
  '/proc/cpuinfo': '/data/local/tmp/fake_cpuinfo',
  '/proc/version': '/data/local/tmp/fake_version',
  '/proc/meminfo': '/data/local/tmp/fake_meminfo'
};
// hook open/openat，命中 FAKE 就把路径参数改成假文件

// 2) /proc/self/maps 里过滤模拟器痕迹（houdini / X86Bridge / BlueStacks）
// 做法：记录 maps 的 fd，在 read() 返回后重写缓冲区，删掉含 houdini/X86Bridge 的行
```

同时还挂了 `fork` 阻断（360 会 fork 子进程继续跑，dump 主进程会漏）：

```js
const cb = new NativeCallback(() => { errno_p.writeS32(1); return -1; }, 'int', []);
Interceptor.replace(Module.findGlobalExportByName('fork'), cb);
```

> **教训**：本样本的 spoof 层用了旧 API `Module.getExportByName`，在 frida 17 下**静默失效**
> （`TypeError: not a function`）——但脱壳仍然成功，因为主力路径（DefineClass hook）
> 用了新 API `Module.findGlobalExportByName`。**spoof 失败不等于脱壳失败**，先跑主力路径。

---

## 6. 完整操作流程

```bash
# 0) 环境
adb connect 127.0.0.1:5555                 # BlueStacks
adb push frida-server-<ver>-android-x86_64 /data/local/tmp/
adb shell "su -c 'chmod 755 /data/local/tmp/frida-server-*; /data/local/tmp/frida-server-* &'"
adb forward tcp:27042 tcp:27042
frida-ps -H 127.0.0.1:27042                # 验证连通

# 1) 准备假 /proc 文件（骗模拟器检测）
adb shell "su -c 'cp /proc/cpuinfo /data/local/tmp/fake_cpuinfo'"   # 手工改掉模拟器特征行
#   ... fake_version / fake_meminfo 同理

# 2) 跑脱壳（spawn 注入）
python tools/jiagu/drive_unpack.py com.xyhui
#   内部：spawn -> attach -> load(unpack_360_jiagu.js) -> resume -> 等 90~120s -> detach

# 3) 拉取 dump
adb shell "su -c 'cp -r /data/data/com.xyhui/files/dumps /data/local/tmp/dumps'"
adb pull /data/local/tmp/dumps ./dumps

# 4) 反编译（大 dex 分目录，避免单次 OOM）
jadx -d decompiled-app --show-bad-code dumps/classes*.dex

# 5) 验证：真实业务类必须出现
ls decompiled-app/sources/com/lut/activity | head
```

---

## 7. 实测踩坑与修复（全部来自本样本日志）

| # | 现象 | 根因 | 修复 |
|---|---|---|---|
| 1 | `frida.ServerNotRunningError: unable to connect to remote frida-server`（`final_run2.log`，11 行即退） | frida-server 未起 / 架构不符 | 按设备架构选 server，先 `frida-ps -H` 验证连通 |
| 2 | `ReferenceError: 'Java' is not defined at ensureOutDir`，日志雪崩 **3687 行**（`final_run.log`） | **spawn 早期 Java bridge 尚未就绪**，脚本在 `Java.perform` 里抛错后仍被反复调用 | 所有 Java 相关代码加 `hasJava()` 守卫；**落盘路径改用纯 native 的 frida `File` API**，不依赖 Java |
| 3 | `[-] java bridge unavailable`，但脚本继续正常 dump（`final_run4/5/6.log`，仅 32 行日志） | 同 #2 的教训应用后，Java 路径降级为可选 | ✅ 这就是正确形态：**日志短 = 健康**。主力路径不需要 Java |
| 4 | `TypeError: not a function`（`guard-mmap-err` / `read-err`） | **frida 17 移除/改名了 API**：`Memory.mmap` 不可用；`Module.getExportByName(null, n)` → `Module.findGlobalExportByName(n)` | 统一用新 API；旧 API 调用要 try/catch 且**不要把失败当致命** |
| 5 | `[-] dlopen export not found` | `linker64` 的 `dlopen`/`android_dlopen_ext` 符号在部分版本不可直接枚举 | 属**装饰性监控**，非必需；去掉不影响脱壳 |
| 6 | dump 出的 dex 个数 ≠ 预期（早期失败轮次） | 360 会 fork 子进程执行；也有的 dex 是延迟加载的（懒加载/多阶段解密） | 阻断 `fork`；**等待时间给足 90~120s**；三路 dump 互补（DefineClass + Java 枚举 + 盲扫） |

**frida 17 API 迁移速查**：

| 旧（≤16） | 新（17+） |
|---|---|
| `Module.getExportByName(null, 'x')` | `Module.findGlobalExportByName('x')` |
| `Module.getExportByName(mod, 'x')` | `Module.findExportByName(mod, 'x')` |
| `Memory.mmap(...)` | 无对应；用 `Memory.alloc`/`Memory.allocUtf8String` |
| `Java.available` 早期不稳定 | 始终 `typeof Java !== 'undefined' && Java.available` 双判 |

---

## 8. 成功判据（怎么确认脱壳真的成功）

不要只看「dump 出了文件」——要**证明拿到了之前不存在的代码**：

1. **产物规模**：本样本 16 个 dex，合计约 **101 MB**（原始 APK 只有 1 个壳 dex 34 MB）。
2. **原缺类出现**：脱壳前 `com/lut/activity` 在 DEX 中 **False**；脱壳后
   `decompiled-app/sources/com/lut/activity/` 有 **296 个 java 文件**。
3. **dex 头合法**：每个 dump 文件头 `dex\n035\0`，adler32 自校验通过。
4. **业务可读**：能读到真实业务逻辑（如 `ActivityDetailAct.java`、`LutActivityInterface.java`）。

本样本实测（`dumps/` 全清单）：

```
classes1_dc.dex   34443020   ← 壳 dex（与原始 APK classes.dex 同大小）
classes2_dc.dex      96220
classes3_dc.dex    6241516
classes4_dc.dex    4483296
classes5_dc.dex    7370020
classes6_dc.dex    6767944
classes7_dc.dex    3702440
classes8_dc.dex    3246448
classes9_dc.dex    3836924
classes10_dc.dex   8117280
classes11_dc.dex   3839736
classes12_dc.dex   6162652
classes13_dc.dex   4772520
classes14_dc.dex   4365632
classes15_dc.dex   6027700
classes16_dc.dex   6704908
```

> 文件名后缀 `_dc` = **d**e**c**rypted（脚本 `saveDex(..., 'dc')` 生成）。
> `classes1_dc.dex` 大小与原始 `classes.dex` **完全一致** → 它是壳 dex 本体，真正的应用代码在 2~16。

---

## 9. 静态线（不跑 App 的第二条路）

动态 dump 之外，本样本还并行做过 **libjiagu 静态分析**，共产物在 `jiagu/`：

| 产物 | 用途 |
|---|---|
| `jiagu/libjiagu.so`、`libjiagu_64.so` | 从 APK `assets/` 提取的壳 so |
| `jiagu/libjiagu_64_clean.so` | 剥离/清理后的版本（便于 IDA 分析，减小干扰） |
| `jiagu/b64.txt` | 壳内提取出的编码数据 |
| `jiagu/accountData.b64` / `accountData.bin` | 壳内解密出的数据块 |
| `jiagu/des.jar`、`TestDes.class`、`TestDes2.class` | **自写 Java 类复现壳的 DES 解密**，用于解出上面的数据块 |
| `jiagu/dexout/classes.dex`、`classes035.dex` | 从解密数据中提取/拼装的 dex（035 = dex 版本号） |
| `jiagu/dexout2/` | 第二轮迭代（`TestDes2` 配套） |

**静态线适用场景**：动态环境不可用（无 root、检测过强）、或需要离线批量处理。
代价是要啃 `libjiagu.so` 的算法（本样本用「自写 DES 类 + 真机跑 app 自己的
`DesUtil` 拿 ground truth」交叉验证，见下）。

### 9.1 一个极其实用的技巧：让 App 自己告诉你算法结果

当算法有变体（自定义 S-box、魔改 DES）难以离线复现时，**不要硬啃**——
用 frida 调 App 自己的实现拿 ground truth：

```js
// desutil_probe.js（本样本实物）
var D = Java.use('com.pu.common.utils.DesUtil');
var e1 = D.encrypt('abcdefgh');
var e2 = D.encrypt('xyhui://user/42/170000000/alice');
send({ enc_abcdefgh: e1, enc_v2: e2, dec_roundtrip: D.decrypt(e1) });
```

拿到几组「明文→密文」对照，就能验证自己实现的解密器是否等价，比纯静态推演快一个量级。

---

## 10. 本样本实证时间线

| 时间（2026-09-02） | 产物 | 环节 |
|---|---|---|
| 09:17 | `drive_unpack.py` | 驱动脚本 |
| 10:04 | `jiagu/libjiagu.so`、`libjiagu_64.so` | 提取壳 so |
| 10:25 | `spoof_360.js`、`jiagu/b64.txt`、`libjiagu_64_clean.so` | 反检测层 + 壳数据提取 |
| 11:32 | `unpack_360.js`、`unpack_final.js` | 最终脱壳脚本（spoof + dump 合并） |
| 11:40 | `final_run6.log`、`dumps_b64.txt` | **成功 dump**（日志仅 32 行） |
| **11:42** | **`dumps/classes1..16_dc.dex`（101 MB）** | **脱壳产物落地** |
| **11:44** | **`decompiled-app/`（31,507 java 文件）** | **jadx 反编译脱壳产物** |
| 18:29 | `jiagu/accountData.b64/.bin` | 静态线：壳数据解密 |
| 19:25 | `jiagu/des.jar`、`TestDes.class` | 静态线：DES 复现 |
| 19:59 / 20:05 | `jiagu/dexout/`、`dexout2/` | 静态线：dex 提取/修补 |

> 早期失败轮次 `final_run.log`(3687 行) / `final_run2.log`(11 行) / `final_run3.log`(5122 行)
> 保留在工作区，是 §7 表格的证据来源。

---

## 11. 复用到其他加固

同一套「三路 dump + 反检测」框架对**所有内存解密型加固**通用，只需换特征：

| 加固 | 指纹（so / assets / 类名） | 备注 |
|---|---|---|
| **360（libjiagu）** | `assets/libjiagu.so`、`assets/libjiagu_a64.so`、`com/stub/StubApp` | 本文样本；DefineClass hook 直接可用 |
| 腾讯乐固 | `libshell.so`、`libshellx.so`、`com/tencent/StubShell`、`assets/0OO00l111l1l` | 同样 DefineClass 可 dump |
| 梆梆 | `libDexHelper.so`、`libSecShell.so`、`com/secneo/apkwrapper` | 需注意多 dex 分段 |
| 爱加密 | `libijiami*.so`、`assets/ijiami.ajm` | VMP 变形较多 |
| 顶象 / 娜迦 | `libnqshield.so`、`libdx*.so` | 常见 SO 级检测加强 |
| （对比）未加固 | 无上述 so，业务包名直接在 DEX 中 | 直接 jadx，无需脱壳 |

**判定顺序永远是**：① 业务包名在不在 DEX 里 → 在则未加固，结束；② 不在则找壳指纹；
③ 按壳选 dump 路径（DefineClass 几乎通用）。

---

## 12. 交付清单（工具包内）

```
reverse-toolkit/
├── ANDROID_360_JIAGU_UNPACK.md      ← 本文
└── tools/jiagu/
    ├── unpack_360_jiagu.js           脱壳脚本（五层：fork阻断/dlopen监控/DefineClass/Java枚举/盲扫）
    ├── spoof_360.js                  反检测（/proc 重映射 + maps 过滤）
    └── drive_unpack.py               spawn 注入驱动 + 拉取提示
```

**上手三步**：改 `drive_unpack.py` 里的 `PKG` → 改 JS 里的 `PKG`/`OUT_DIR` →
`python drive_unpack.py <package>`，然后按 §6 第 3、4 步拉取反编译。

---

## 13. 铁律（一句话版）

1. **判定靠 so 文件名，不靠类名**（壳类名可混淆，`libjiagu*.so` 改不掉）。
2. **主力路径是 DefineClass hook，必须纯 native 落盘**（Java bridge 在 spawn 早期不可用）。
3. **日志越短越健康**（3687 行的报错雪崩 = 脚本在错误路径上死循环）。
4. **spoof 失败不代表脱壳失败**，先跑主路径再说。
5. **fork 必须阻断**，否则真代码可能跑在子进程里，dump 主进程会漏。
6. **成功判据是「原缺类出现了」**，不是「文件生成了」。
