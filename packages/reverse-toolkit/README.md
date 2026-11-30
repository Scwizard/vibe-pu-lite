# reverse-toolkit — APK 逆向工具包 / APK reverse-engineering toolkit

从 PocketUni (7.1.39) 完整逆向实战中沉淀的**方法论 + 工具**，供其他智能体逆向任意 APK 使用。
Methodology distilled from a complete real-world engagement (PocketUni 7.1.39: Retrofit
dual-backend app, AES custom signing, Qiniu CDN uploads, Flutter clone shipped) so that
other agents can reverse ANY APK with the same workflow.

## 目录结构 / Layout

```
reverse-toolkit/
├── REVERSE_PLAYBOOK.md           ← 主文档：完整方法论（先读这个）/ main playbook
├── ANDROID_360_JIAGU_UNPACK.md   ← 360 加固脱壳实战（含 5 分钟加固判定）/ packer unpack
├── README.md                     ← 本文件 / this file
├── tools/jiagu/                  ← 加固脱壳三件套（frida）/ packer unpacking
│   ├── unpack_360_jiagu.js         五层脱壳脚本（DefineClass hook 为主力）
│   ├── spoof_360.js                反模拟器/反root 欺骗
│   └── drive_unpack.py             spawn 注入驱动
└── tools/                        ← 全部 Python 3 标准库，零依赖 / stdlib-only, zero deps
    ├── decompile.py        jadx 封装：APK → Java 源码 / APK -> jadx sources
    ├── find_endpoints.py   一键提取全部 Retrofit API 端点（静态分析核心）/ full API map
    ├── find_secrets.py     密钥/URL/签名常量/SDK Key 扫描 / keys & constants scan
    ├── netlib.py           通用探测库：HTTP 重试、状态文件、签名模板(AES-CBC)、响应解析
    ├── probe_template.py   探测脚本模板：填 CONFIG 即可对新目标开打 / copy-adapt probe
    ├── img_probe.py        图片 URL 探测：多 UA 对比、像素尺寸、CDN 缩图参数 / image probe
    ├── apk_tools.py        buildcheck / sign(zipalign+apksigner) / symbols 标记校验 / zipinfo
    └── balance_check.py    括号平衡检查（编译前拦截编辑损伤）/ bracket pre-check
```

## 快速开始 / Quick start (agent)

```bash
# 0. IS IT PACKED?  (packed app -> jadx only gives you the shell!)
#    python tools/jiagu/unpack_360_jiagu.js  via drive_unpack.py  → see ANDROID_360_JIAGU_UNPACK.md
python tools/decompile.py target.apk                  # 1. decompile
python tools/find_endpoints.py target_jadx/sources    # 2. API map (the most important output)
python tools/find_secrets.py target_jadx/sources      # 3. keys / URLs / signer hints
# 4. read: AndroidManifest.xml, the API interface files, the signer class
# 5. adapt tools/probe_template.py (CONFIG block) -> get a token -> probe live endpoints
python tools/img_probe.py <image url>                 # 6. when images misbehave
# 7. clone build loop:
python tools/balance_check.py <changed files...>
python tools/apk_tools.py buildcheck build.log
python tools/apk_tools.py sign app.apk %USERPROFILE%\.android\debug.keystore
python tools/apk_tools.py symbols app.apk "your" "markers"
```

## 三条铁律 / Three iron rules

1. **反编译的字段名只是提示，线上 JSON 才是真相** — decompiled entity fields are HINTS;
   always dump one LIVE item of every list you consume (PocketUni: `url` in source vs
   `picUrl` live → 77 gray boxes).
2. **每次探测前重新登录** — tokens die in hours, server redeploys kill them silently;
   auto-relogin on 401 in every probe script.
3. **交付前校验产物** — verify the shipped artifact (grep kernel blob for your markers),
   not just the source code.

## 来源 / Provenance

Built from the PU-reverse project (workspace `C:\Users\Scwizard\Desktop\PU-reverse`):
- full protocol documented in `REVERSE_NOTES.md` (target-specific endpoint table)
- 170+ signed build iterations, 17 documented pitfalls (see playbook §6)
- every tool in `tools/` was exercised against the real target during that engagement
