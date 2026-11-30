# APK Reverse Engineering Playbook

> Hard-won methodology from a complete real-world engagement: reverse-engineered a
> Chinese university app (PocketUni 7.1.39, Java + Retrofit + encrypted custom signing,
> dual backends, CDN image pipeline, third-party uploads) and shipped a working Flutter
> clone of its native screens. This playbook is GENERAL — apply it to any APK.
> Model-readable: every claim was verified live, every pitfall cost real time.

---

## 0. The winning strategy (in one paragraph)

**Decompile → find the API layer → replicate the signing in Python → live-probe every
endpoint before trusting any assumption → build the clone incrementally with a
build/sign/verify loop.** Static analysis alone gets you the *shape* of the protocol;
only live probing tells you the *live* shape (field names drift, endpoints die,
endpoints appear). Never ship a feature from decompiled-source fields alone — verify
against the running server. Never trust a cached login: tokens die in HOURS and server
redeploys kill them without notice.

---

## 0.5 STOP — is the APK packed? (do this before anything else)

If the app is packed (加固), jadx on the original APK gives you **only the shell** and
the whole engagement stalls. Check first (5 minutes, see
`ANDROID_360_JIAGU_UNPACK.md` §1 for the script):

1. Does the DEX contain the app's **own** package/classes? If **no** → packed.
2. Look for packer fingerprints — **trust the .so FILENAME, not class names**
   (class names can be obfuscated; the loader's `.so` name cannot):
   `assets/libjiagu*.so` = 360, `libshell*.so` = Tencent Legu, `libDexHelper.so` =
   Bangcle, `libijiami*.so` = ijiami, `libnqshield.so` = NQ.
3. Packed → go to `ANDROID_360_JIAGU_UNPACK.md`: frida spawn → hook
   `art::ClassLinker::DefineClass` → dump decrypted DEX from memory → jadx the dumps.
   Only then continue with §1 below.

> This step is not theoretical: the sample this playbook was built from (PocketUni)
> **was** 360-jiagu packed — the 31,507 java files we reverse-engineered came from
> 16 memory-dumped dex, not from the APK's single stub dex.

## 1. Toolchain setup

| Tool | Purpose | Notes |
|---|---|---|
| **jadx** | DEX → Java sources | The single most valuable tool. `jadx -d out app.apk`. Look at `sources/` not `resources/`. |
| apktool | Manifest + resources + smali | `apktool d app.apk` — manifest first thing. |
| frida / mitmproxy | Dynamic (optional) | Rarely needed if the API layer is Retrofit-annotated (90% of apps). Keep as fallback for obfuscated clients. |
| Python 3 (stdlib) | Probing | **Stdlib only** — the tools in `tools/` work with zero pip installs. |
| Android SDK build-tools | Sign/verify | zipalign + apksigner. |

Setup checklist for a NEW target:
1. `python tools/decompile.py app.apk` → jadx output tree.
2. Read `AndroidManifest.xml`: package, permissions (camera/location/phone → feature hints), activities (screen inventory), `<provider>` authorities, `applicationInfo` meta-data (API keys leak here: map SDK keys, push keys, etc.).
3. Run `python tools/find_endpoints.py <jadx-dir>/sources` — this prints the ENTIRE Retrofit API surface. It is the map.
4. Run `python tools/find_secrets.py <jadx-dir>/sources` — keys, base URLs, signing constants.

---

## 2. Static phase: read the app like its developer wrote it

### 2.1 The Retrofit API layer is the goldmine
Java apps that use Retrofit have interfaces like:
```java
@POST("apis/activity/info")
Observable<BaseResponse<ActivityDetailResult>> getActivityInfo(@Body JsonObject body);

@GET("uc/oss/token")
Observable<BaseResponse<OssToken>> getOssToken();
```
**Every `@GET`/`@POST`/`@Multipart` annotation = a real, callable endpoint.** The
annotation value is the path; the method's `@Body`/`@Path`/`@Query` params tell you the
request shape; the generic type tells you the response entity. `find_endpoints.py`
extracts all of this. Group them by interface file — each interface = one feature area
(activity, tribe, user, comment…).

**Framework discriminator (do this FIRST):**
- `find_endpoints.py` returns **0 endpoints** + the APK has `libflutter.so` / a
  `FlutterActivity` → it's a **Flutter app**: the HTTP layer is Dart code inside
  `assets/flutter_assets/kernel_blob.bin` (debug) or the AOT snapshot (release). In
  debug APKs grep the kernel blob for `https://` and path strings — that IS the API
  map. (Our own clone behaves exactly like this.)
- `android/app/.../MainActivity` + Kotlin/Java UI + Retrofit interfaces → classic
  native app: the annotation map is the API surface.
- React Native / Cordova / H5 wrappers: look for `assets/index.android.bundle` or a
  webview loading a URL — the API layer is then JavaScript or a remote site.

### 2.2 Entity classes tell you the response schema — with a big caveat
`com.*.entity.*Entity` / `*Result` classes show fields the decompiled app *understands*.
**CAVEAT (learned the hard way): the live server often DRIFTS from the decompiled schema.**
In our target the decompiled `CommonFileEntity` said the image field was `url`/`path`; the
live server returned `picUrl`. The clone's gallery rendered 77 gray boxes until we probed
the LIVE response and discovered the real field. **Rule: decompiled entities are HINTS;
live JSON is TRUTH.** Always print `json.dumps(live_item)` for at least one item of every
list you consume.

### 2.3 UI → API mapping (how to know which screen calls which endpoint)
- **Adapters/ViewHolders** (`*Adapter`, `*ViewHolder`): bind entity fields to views —
  tells you which fields the UI actually reads.
- **Activities** (`*Act`, `*Activity`): `initData()` = the load flow (which endpoints,
  in what order, with what params); `initParam()` = how it receives id/title/cover from
  the launcher; `btnClick`/`onClick` lambdas = the action flows (join/cancel/sign/…).
- **Data binding classes** (`databinding/*Binding.java`): the view ids, cheap but noisy.
- **Jump utils** (`*JumpUtils`): the inter-screen navigation graph — follow them to
  enumerate all screens from one entry point.

### 2.4 Server-driven UI — the biggest architectural lesson
Modern apps don't hardcode button visibility. The server returns a **button list**:
```json
"buttonInfo": [{"name": "收藏", "event": "collect"}, {"name": "评价", "event": "evaluate"}]
```
The client just executes `event` on tap. **The set of events IS the server's state
machine** — we verified across 10 activities that `event:"evaluate"` appears exactly
when joined+signed-in+signed-out+not-yet-reviewed. In the clone, **do not re-implement
the condition from status fields; consume the event list verbatim.** Similarly look for:
- `joinStatus: {name, ruleName, joinStatus:int}` — server-rendered status + rules text;
- `todo/<name>` endpoints (`apis/todo/evaluate`, `apis/todo/sign…`) — the official
  pending-action lists; use them for "我的" tabs instead of guessing;
- `pageInfo: {count, total, page, limit}` — the universal pagination envelope.

### 2.5 Auth & signing — where the keys live
Typical patterns (in decreasing order of how often we saw them):
1. **Token header**: `Authorization: Bearer <token>` (sometimes `Bearer <token>:<schoolId>` —
   check how the header string is *built* in the code, not just that a Bearer exists).
2. **Custom sign header** (e.g. `X-Sign`): a crypto function over a small JSON
   `{"echo":<uuid>,"client":"android","timestamp":<sec>}`. The key is a 16-byte constant
   in the signer class. Find it: search for `X-Sign`, `sign`, `Signature`, `AES`, `iv`,
   then read the class. `find_secrets.py` greps the usual constants.
3. **OAuth pair** (legacy backends): `oauth_token` + `oauth_token_secret` in BOTH query
   string AND headers AND body. These pairs die fast (hours) — always treat them as
   disposable and re-login before probes.
4. **Device/client headers**: a custom `User-Agent` like
   `client:Android version:7.1.39 Product:Pixel 6 OsVersion:12` — the server may gate
   on it. Copy it verbatim from the code.

**Implementation gotchas (each cost us):**
- **Java UUID format**: some signers build the `echo` UUID as a `java.util.UUID` string.
  Python's `uuid.uuid4()` already matches (8-4-4-4-12 hex) — but if the app builds the
  UUID from hex bytes manually, check the *byte ordering*.
- **JSON separators**: the signer serializes with `separators=(",",":")` — compact, no
  spaces. A single space in the plaintext changes the ciphertext → 401/403 that looks
  like "wrong key" but is actually "wrong serialization".
- **Padding**: PKCS#7 is almost always the padding. **IV**: random per request,
  prepended to the ciphertext, whole thing base64'd.
- **Timestamp**: seconds (not ms) unless the code says otherwise. Clock skew > a few
  minutes → signature rejected.
- **Key bytes**: in smali/java the key is usually `new byte[]{0x79,0x79,...}` — copy the
  exact list, don't transcribe by eye.
- Write your signer in **pure Python first** (or with pyaes/pycryptodome if present),
  validate against one live 200 before building anything on it. The reference
  implementation (AES-128-CBC, random IV prepended, base64) is in `tools/netlib.py`
  as `sign_example()`.

---

## 3. Live probing discipline (the part that saves weeks)

### 3.1 The state file
Keep ONE JSON state file (e.g. `probe_state.json`) with: token, id(s), oauth pair,
last-login time. Every probe script:
1. Loads state.
2. Fires one cheap call.
3. **If 401/"Please Login"/code!=0 → re-login automatically, rewrite state, retry once.**
4. Proceeds.
Tokens expire in hours AND server redeploys kill them silently. Any claim made without
a fresh login is suspect. (We hit this ~6 times across the engagement.)

### 3.2 Probe loop for every feature
For each screen you want to clone:
1. Read the Activity's `initData()` → list endpoints + params.
2. Write ONE probe script that calls them in that order, printing `code`, `message`,
   and `json.dumps(data, ensure_ascii=False)[:800]`.
3. Record in your notes: endpoint, method, exact params (names AND types — see 3.3),
   the list field name, the pagination envelope, and one full sample item.
4. Only then write clone code.

### 3.3 Types are part of the protocol
- **IDs**: some endpoints want the id as a **JSON number** (`"id": 123`), others as a
  string (`"id": "123"`). A wrong type gives you a 500 or a generic error that looks
  like a bug in your code. The decompiled call site shows which (`addProperty` vs
  `addProperty(... Long.valueOf ...)` vs `@Path String`).
- **Booleans as ints**: `"my": 1`, `"isApply": 1` — follow the source, don't normalize.
- **Enum-ish ints**: `type: 5` = pending-audit tab, `order: 0` = popular — the constants
  are in the calling code (look for the tab definitions / enum).
- **Nested lists**: `"pics": [123, 456]` (file IDs, not URLs) — uploads return IDs.

### 3.4 Error taxonomy (learn your target's dialect)
- `code: 0` + `"message":"成功"` = success (some backends use `code:200`).
- `code: 401` + `"message":"Please Login"` = token dead → re-login.
- `code: 500` + human sentence = **permission/scope error with a message** — e.g. our
  cross-school activity info returned `500 对不起，您不是该活动所属学校学生，暂时无法查看`.
  These messages are FEATURES: the clone should surface them verbatim (they tell the
  user exactly why).
- `code: 106005` = domain-specific "none" (our "no join record").
- Empty `data:{}` + code 0 = legit empty (e.g. no published surveys) — the clone must
  distinguish "empty" from "error" or users think they're logged out.

### 3.5 Dead-end detection
Some endpoints are **dead on purpose** (server retired them, app still calls them):
our legacy `Event/bestEventList` always returned an empty list. If an endpoint returns
a *consistent empty* while the corresponding UI in the real app shows content, the app
must be reading a DIFFERENT endpoint — find it by following the ViewModel/adapter,
not by guessing. (We found the real one: `apis/activity/grade`.)

---

## 4. Images, files, uploads

### 4.1 CDN image URLs — always probe the raw URL
- Image CDNs (Qiniu/aliyun/…) support **resize params in the URL**: our target used
  `?imageView2/0/w/300/h/300` (Qiniu syntax). Bare URLs serve the **original**.
- **Bug we shipped and fixed**: gallery tiles used bare original URLs (1024×768,
  ~3MB decoded each, 12 at once) → every tile gray. Fix: ALWAYS append a resize param
  when building an image URL; decode-downscale (`cacheWidth`/`cacheHeight` in Flutter);
  explicit widget sizes; UA header on image requests.
- When probing image URLs, test: status, Content-Type, Content-Length, and **pixel
  dimensions** (parse the JPEG SOF / PNG IHDR — `tools/img_probe.py` does all of it,
  including per-UA comparison, because some CDNs gate on User-Agent/Referer).

### 4.2 Upload pipelines — the 3-step pattern
Most Chinese app backends use: **1) get upload token from API** (`uc/oss/token` →
`{token, bucket, object-prefix}`) **2) PUT directly to the CDN** (Qiniu form-PUT with
`token`+`key=prefix+name`+`file` multipart) **3) register the file with the API**
(`uc/attach/upload {list:[{attchType, name, path:key}]}` → `{ids:[fileId]}`). The
`fileId`s (longs) are what you pass to content APIs (e.g. `evaluate/add {pics:[ids]}`).
Find the equivalent in any target by searching for `Upload`, `Oss`, `Qiniu`, `七牛`,
`uploadManager.put`. CDN upload hosts are region-scoped (`upload.qiniup.com`,
`upload-z2.qiniup.com`, `upload-z1.qiniup.com`) — probe in order with fallback.

### 4.3 Saving images locally (Android clone detail)
- Strip query strings before deriving the extension (`?imageView2/…` corrupts the ext
  → invalid MIME → MediaStore rejects with "well-defined collection not allowed").
- Whitelist extensions, set an explicit `mime`, and **fall back to the app's private
  dir** (`getExternalFilesDir(DIRECTORY_PICTURES)`) when MediaStore writes fail —
  some ROMs are restrictive.

---

## 5. Building a clone (Flutter target; the loop generalizes)

### 5.1 Build/sign/verify loop
1. Build: `flutter build apk --debug` (or your equivalent). Log to `buildNNN.log`.
2. Check: grep the log for `e: ` / `Error:` / `FAILURE` — automated in
   `tools/apk_tools.py buildcheck`.
3. **Bracket-balance pre-check**: `tools/balance_check.py <files…>` — a string-aware
   bracket counter that catches 90% of Dart/JS/Python widget-tree edits BEFORE the
   compiler (the compiler error for an unbalanced tree is 50 lines of noise).
4. Sign: `zipalign -f 4` → `apksigner sign` (debug keystore is fine for testing) →
   `apksigner verify` → record MD5 + size. `tools/apk_tools.py sign` does all of it.
5. **Symbol verification**: for Flutter, grep the kernel blob
   (`assets/flutter_assets/kernel_blob.bin`) for strings you just added (endpoint
   paths, field names, method names) — proof the change actually shipped:
   `tools/apk_tools.py symbols app.apk "apis/todo/evaluate" "picUrl"`.
   (Note: Chinese UI strings are UTF-8 in the blob — search ASCII fragments only, or
   encode explicitly.)

### 5.2 Widget/code pitfalls we hit (Dart, but the class of bug is universal)
- **Negative `EdgeInsets` crashes debug builds** (`padding.isNonNegative` assertion).
  Use `Transform.translate` for overlap effects, never negative padding.
- `EdgeInsets`/`BoxConstraints` assertions are the #1 cause of "opens page then
  crashes" — when a page crashes on open in debug, suspect layout invariants first.
- Async image widgets inside `shrinkWrap` grids inside scrollables: give images
  EXPLICIT width/height + `cacheWidth`/`cacheHeight` + loading/error builders.
- `const` context: `const Icon(color: Colors.grey.shade400)` does NOT compile —
  `shade400` is a getter, not a const. Use a plain `Icon(...)` (no `const`) or a
  literal `Color(0x…)`. (Cost us one full build cycle.)
- Nullable API results (`pickMultiImage` → `List<XFile>?`): null-check before member
  access.
- When editing generated-look code with scripts (line rewrites), the edit tool's
  read-cache goes stale — re-read the file after scripted edits.
- Keep a per-change marker list (strings you added) and verify all markers in the
  final artifact before declaring success.

---

## 6. The pitfall checklist (every one of these happened)

1. **Live schema drift** — decompiled entity field `url` ≠ live field `picUrl`. Probe the live item.
2. **Token decay** — re-login before EVERY probe session; auto-relogin on 401.
3. **Server redeploys** — invalidate tokens/pairs overnight without notice.
4. **JSON number vs string ids** — wrong type = 500 that looks like your bug.
5. **Signer serialization** — compact separators, exact key bytes, seconds timestamp, PKCS#7, random-IV-prepended-base64.
6. **Custom UA gating** — copy the exact User-Agent string.
7. **OAuth pairs in 3 places** — query AND headers AND body; both values; or 401.
8. **Consistently-empty endpoint ≠ dead feature** — find the endpoint the UI actually reads.
9. **code!=0 with human message** — surface it verbatim; it's the server explaining itself.
10. **Empty data vs auth failure** — distinct UX; don't conflate.
11. **Bare CDN image URLs** — originals are huge; always resize; probe per-UA.
12. **Uploads return IDs, not URLs** — 3-step token/CDN/register; pass IDs downstream.
13. **Query string corrupts saved-image extension** — strip before ext/MIME; fallback dir.
14. **Negative padding / const shade getters / nullable lists** — compile+layout invariants that only surface at build/runtime.
15. **Verify the artifact, not the code** — grep the shipped blob for your markers.
16. **Node/network flakiness** — retry transient 2-3× before concluding an endpoint is down.
17. **Don't trust your own earlier probe** — the server changed since yesterday; re-probe before re-claiming.

---

## 7. Worked-example timeline (what actually happened, condensed)

1. jadx decompile → found `com.pu.resources.api.*Interface` Retrofit interfaces →
   complete endpoint map in one grep pass (`find_endpoints.py`).
2. Login flow: `uc/user/login` returns `{token, sid, oldUserInfo:{oauth_token…}}` —
   the **new backend** uses `Bearer token:sid + X-Sign`; the **legacy backend** uses the
   oauth pair. We implemented both (the app has dual backends, and some screens still
   hit legacy).
3. X-Sign: 16-byte key found in the signer class; pure-Python AES-CBC; validated with
   one 200.
4. Screen by screen: probe `apis/activity/list`, `info`, `myList/new` (status tabs),
   `todo/evaluate`, tribe `info/joinInfo/join/gallery/list`, `activity/grade` (the live
   replacement for a dead legacy list)… each probe recorded the exact live shape.
5. Clone screens shipped incrementally; each build: balance-check → build → sign →
   marker-verify → deliver MD5.
6. Bug round 1: gallery gray → live probe revealed `picUrl` + original-size images →
   fixed with resize + hardening.
7. Bug round 2: audit semantics (`joinType==2`, `joinStatus` 1/2/3, `ruleName`) and
   pending lists (`myList/new type:5`, `todo/evaluate`) wired into detail + calendar.
8. Feature round: review submission (star+text+images) via the full upload pipeline —
   all verified live before shipping.

---

## 8. Agent quick-start (copy-paste sequence for a NEW target)

```bash
# 0) tools live in tools/ ; python3 stdlib only
python tools/decompile.py path/to/target.apk            # → <target>_jadx/
python tools/find_endpoints.py <target>_jadx/sources    # → API map (read this first)
python tools/find_secrets.py   <target>_jadx/sources    # → keys, URLs, signer hints
# 1) read manifest + top 3 API interface files + the signer class
# 2) adapt tools/probe_template.py: set CONFIG (base URL, UA, sign fn, login fn),
#    run it, get a token, save state
# 3) for each endpoint you need: probe → record live shape → code the clone
# 4) verify images:  python tools/img_probe.py <imageUrl>
# 5) build loop:     python tools/apk_tools.py buildcheck build.log
#                    python tools/balance_check.py <changed files…>
#                    python tools/apk_tools.py sign <unsigned.apk> <keystore>
#                    python tools/apk_tools.py symbols <signed.apk> <marker1> <marker2>
```

Keep your own `NOTES.md` like this one: endpoint table (method, path, params, live
response sample, quirks) + a pitfalls section. It is the asset that makes the next
session 10× faster.
