package com.pulite.pu_lite

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.Log
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.FrameLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import android.webkit.JavascriptInterface
import java.net.URLEncoder

/**
 * In-app WebView with the official "Android" JS bridge.
 *
 * Kernel: system WebView only. (The official app uses the Tencent X5
 * kernel, but the 44286 kernel channel is dead - config server 500, CDN
 * domain gone - so it cannot be downloaded or bundled. The mobile web
 * builds (mobile.pocketuni.net) render correctly in the system WebView.)
 *
 * Class web (class.pocketuni.net) login strategy, mirrors the official app:
 * the Android bridge supplies token/sid/uid at runtime (web self-login) and
 * token/sid are appended as query params.
 *
 * Diagnostics: a probe with retries reports title / body / final URL / bridge
 * / store / JS errors / recent load log so a broken page can be diagnosed
 * from a screenshot.
 */
class PuWebActivity : Activity() {

    private interface PuWeb {
        val view: View
        fun load(u: String)
        fun evaluate(js: String, cb: (String?) -> Unit)
        fun reload()
        fun canGoBack(): Boolean
        fun goBack()
        fun destroy()
    }

    private class SysWeb(private val w: android.webkit.WebView) : PuWeb {
        override val view: View get() = w
        override fun load(u: String) { w.loadUrl(u) }
        override fun evaluate(js: String, cb: (String?) -> Unit) {
            w.evaluateJavascript(js) { cb(it) }
        }
        override fun reload() { w.reload() }
        override fun canGoBack() = w.canGoBack()
        override fun goBack() { w.goBack() }
        override fun destroy() { w.destroy() }
    }

    private var web: PuWeb? = null
    private lateinit var bar: ProgressBar
    private var info: TextView? = null
    private var root_container: FrameLayout? = null
    private var titleView: TextView? = null
    private val handler = Handler(Looper.getMainLooper())

    private var isClassWeb = false
    private var pendingSeed: String? = null
    private var seedDone = false
    private var probeTries = 0
    private val loadLog = ArrayList<String>()
    private var diagBar: TextView? = null
    private var diagFull = ""
    private var bridge: PuBridge? = null
    private var lastMainUrl = ""

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val root = FrameLayout(this)

        bar = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
            max = 10000
            layoutParams = FrameLayout.LayoutParams(MATCH_PARENT, 6, Gravity.TOP)
        }
        root.addView(bar)

        val title = intent.getStringExtra("title") ?: ""
        if (title.isNotEmpty()) {
            val tv = TextView(this)
            tv.text = title
            tv.setBackgroundColor(Color.parseColor("#FFF5F5F5"))
            tv.setPadding(48, 10, 16, 10)
            tv.setTextColor(Color.parseColor("#FF222222"))
            tv.textSize = 15f
            root.addView(tv, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))
            titleView = tv
        }

        setContentView(root)
        root_container = root

        diagBar = TextView(this).apply {
            setBackgroundColor(Color.parseColor("#CCFFF8E1"))
            setTextColor(Color.parseColor("#FF8D6E00"))
            setPadding(48, 8, 48, 8)
            textSize = 12f
            maxLines = 2
            ellipsize = TextUtils.TruncateAt.END
            visibility = View.GONE
            setOnClickListener { showFullDiag() }
        }
        root.addView(diagBar, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM))

        ViewCompat.setOnApplyWindowInsetsListener(root) { v, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars())
            root.setPadding(0, bars.top, 0, bars.bottom)
            insets
        }

        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val seedTok = intent.getStringExtra("token") ?: ""
        val seedSid = intent.getStringExtra("sid") ?: ""
        bridge = PuBridge(this, prefs, seedTok, seedSid)

        var url = intent.getStringExtra("url") ?: ""
        if (url.contains("class.pocketuni.net")) {
            isClassWeb = true
            // NO localStorage seeding: the guard's branch 1 syncs the pinia
            // store from the bridge. A hand-built seed JSON can desync
            // store.token => unauthenticated requests => 401.
            pendingSeed = null
            // intent extras (Dart in-memory session) are authoritative;
            // prefs may lag behind a just-finished login
            val tok = seedTok.ifEmpty { prefs.getString("lut_token", "") ?: "" }
            val sid = seedSid.ifEmpty {
                (prefs.getString("school_go_id", "") ?: "").ifEmpty {
                    prefs.getString("go_id", "") ?: ""
                }
            }
            if (tok.isNotEmpty()) {
                // insert the query BEFORE the hash fragment (hash router)
                val hashIdx = url.indexOf('#')
                val base = if (hashIdx >= 0) url.substring(0, hashIdx) else url
                val frag = if (hashIdx >= 0) url.substring(hashIdx) else ""
                val sep = if (base.contains("?")) "&" else "?"
                url = base + sep + "token=" + URLEncoder.encode(tok, "UTF-8") + "&sid=" + sid + frag
            }
        }
        if (url.isEmpty()) {
            showInfo("未提供网址")
            return
        }

        setupWeb(url)
    }

    private fun setupWeb(url: String) {
        val w = android.webkit.WebView(this)
        web = SysWeb(w)
        root_container?.addView(w, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        diagBar?.bringToFront()
        bar.bringToFront()
        val s = w.settings
        s.javaScriptEnabled = true
        s.setBlockNetworkImage(false)
        s.setSaveFormData(true)
        s.setSavePassword(true)
        s.setJavaScriptCanOpenWindowsAutomatically(true)
        s.setAllowFileAccess(true)
        s.setAllowContentAccess(true)
        s.layoutAlgorithm = android.webkit.WebSettings.LayoutAlgorithm.SINGLE_COLUMN
        s.setUseWideViewPort(true)
        s.setSupportZoom(true)
        s.setBuiltInZoomControls(true)
        s.setSupportMultipleWindows(true)
        s.setLoadWithOverviewMode(true)
        s.databaseEnabled = true
        s.domStorageEnabled = true
        s.mediaPlaybackRequiresUserGesture = false
        s.cacheMode = android.webkit.WebSettings.LOAD_NO_CACHE
        s.pluginState = android.webkit.WebSettings.PluginState.ON_DEMAND
        s.mixedContentMode = android.webkit.WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
        s.setAllowFileAccessFromFileURLs(true)
        s.userAgentString = s.userAgentString + " puapp/7.1.39"
        s.displayZoomControls = false
        w.setInitialScale(0)
        w.webChromeClient = object : android.webkit.WebChromeClient() {
            override fun onProgressChanged(view: android.webkit.WebView, newProgress: Int) {
                bar.progress = newProgress * 100
                bar.visibility = if (newProgress >= 100) View.INVISIBLE else View.VISIBLE
            }

            override fun onReceivedTitle(view: android.webkit.WebView, t: String) {
                super.onReceivedTitle(view, t)
                if (!TextUtils.isEmpty(t)) titleView?.text = t
            }
        }
        w.webViewClient = SysWebClient(this)
        val br = bridge ?: return
        w.addJavascriptInterface(br, "Android")
        clearPocketUniCookies()
        web?.load(url)
        // inject the JS error hook early (idempotent)
        web?.evaluate(HOOK_JS) { _ -> }
        // if the page never reports finished, force the probe so the diag
        // bar appears
        handler.postDelayed({
            if (!isFinishing && diagBar?.visibility != View.VISIBLE) scheduleProbe()
        }, 12000)
    }

        // --- Java WebViewClient callbacks (see SysWebClient.java: K2 cannot
        // override onShouldInterceptRequest against the platform android.jar
        // stubs; javac can, so the client object lives in Java) ---
        public fun onSysPageStarted(u: String?) {
            info?.visibility = View.GONE
            bar.progress = 0
            if (u != null && u.startsWith("http")) lastMainUrl = u
        }

        public fun onSysPageFinished() {
            onPageFinished()
        }

        public fun onSysReceivedError(main: Boolean, u: String, desc: CharSequence?) {
            addLog((if (main) "" else "SUB ") + shortUrl(u) + " → ERR " + desc)
        }

        public fun sysNav(u: String): Boolean {
            nav(u)
            return true
        }

            @Deprecated("Deprecated in Java")
    public fun sysInterceptImage(url: String, headers: Map<String, String>, method: String): android.webkit.WebResourceResponse? {
                val ru = url
                if (!ru.startsWith("http")) return null
                val p = url.substringAfterLast('/').substringBefore('?').lowercase()
                val isImg = p.endsWith(".png") || p.endsWith(".jpg") || p.endsWith(".jpeg") ||
                    p.endsWith(".webp") || p.endsWith(".gif")
                if (!isImg) {
                    // full request log: the page's data calls are invisible to the JS
                    // hooks (injected too late), but every subresource request passes
                    // through this intercept - record them all, and re-issue api-looking
                    // calls ourselves with the page's own headers
                    val host = ru.substring(8, ru.indexOf('/', 8).let { if (it > 0) it else ru.length })
                    if (host.contains("pocketuni", true)) addLog("REQ " + method.take(4) + " " + shortUrl(ru))
                    if (host.contains("api", true) || ru.contains("/api/")) {
                        addLog("APIREQ " + ru.take(170))
                        Thread {
                            try {
                                val conn = java.net.URL(ru).openConnection() as java.net.HttpURLConnection
                                conn.connectTimeout = 10000
                                conn.readTimeout = 10000
                                for ((k, v) in headers) {
                                    if (k.equals("User-Agent", true) || k.equals("Authorization", true) ||
                                        k.equals("X-Sign", true) || k.equals("Content-Type", true) ||
                                        k.equals("Referer", true) || k.equals("X-Token", true)) {
                                        try { conn.setRequestProperty(k, v) } catch (_: Exception) {}
                                    }
                                }
                                if (method != "GET") {
                                    conn.requestMethod = method
                                    conn.doOutput = true
                                    conn.outputStream.use { it.write(byteArrayOf()) }
                                }
                                val code = conn.responseCode
                                val body = try {
                                    conn.inputStream.bufferedReader().use { it.readText() }
                                } catch (_: Exception) { "" }
                                addLog("APIRESP $code len" + body.length + " " +
                                    body.take(160).replace(10.toChar(), ' ').replace(13.toChar(), ' '))
                            } catch (e: Exception) {
                                addLog("APIRESP ERR " + (e.message ?: "?").take(40) + " " + shortUrl(ru))
                            }
                        }.start()
                    }
                    return null
                }
                addLog("IMGREQ " + shortUrl(ru))
                val ua = "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/100.0.4896.127 Mobile Safari/537.36 TBS/044286"
                val referer = try {
                    android.net.Uri.parse(lastMainUrl.ifEmpty { ru })
                        .buildUpon().clearQuery().toString()
                } catch (_: Exception) { ru }
                fun open(): java.net.HttpURLConnection {
                    val conn = java.net.URL(ru).openConnection() as java.net.HttpURLConnection
                    conn.connectTimeout = 12000
                    conn.readTimeout = 12000
                    conn.setRequestProperty("User-Agent", ua)
                    conn.setRequestProperty("Referer", referer)
                    return conn
                }
                return try {
                    val conn = open()
                    val code = conn.responseCode
                    if (code !in 200..299) {
                        addLog("IMGFAIL $code " + shortUrl(ru))
                        return null
                    }
                    val ct = (conn.getHeaderField("Content-Type") ?: "").substringBefore(';')
                    val opts = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    android.graphics.BitmapFactory.decodeStream(conn.inputStream, null, opts)
                    conn.inputStream.close()
                    val w = opts.outWidth
                    val hh2 = opts.outHeight
                    addLog("IMGINFO ${w}x${hh2} ${ct} " + shortUrl(ru))
                    if (w <= 0 || hh2 <= 0) {
                        // not a decodable bitmap (gif/svg/etc.) - pass through
                        val conn2 = open()
                        val resp = android.webkit.WebResourceResponse(
                            if (ct.isNotEmpty()) ct else "image/jpeg", "UTF-8", 200, "OK",
                            mapOf("Content-Type" to if (ct.isNotEmpty()) ct else "image/jpeg"),
                            conn2.inputStream
                        )
                        return resp
                    }
                    // downscale huge images: the banner box is ~360px wide and
                    // the device is low-RAM; full-size decodes OOM (blank img)
                    var sample = 1
                    while (w / sample > 1400 || hh2 / sample > 1400) sample *= 2
                    val conn3 = open()
                    val inOpts = android.graphics.BitmapFactory.Options().apply { inSampleSize = sample }
                    val bmp = android.graphics.BitmapFactory.decodeStream(conn3.inputStream, null, inOpts)
                    conn3.inputStream.close()
                    if (bmp == null) {
                        addLog("IMGDECODEFAIL " + shortUrl(ru))
                        return null
                    }
                    val isPng = ct.contains("png") || p.endsWith(".png")
                    val out = java.io.ByteArrayOutputStream()
                    bmp.compress(if (isPng) android.graphics.Bitmap.CompressFormat.PNG else android.graphics.Bitmap.CompressFormat.JPEG, 88, out)
                    val sw = bmp.width
                    val shh = bmp.height
                    bmp.recycle()
                    val scaled = out.toByteArray()
                    addLog("IMGSCALED ${sw}x${shh} ->${scaled.size / 1024}KB " + shortUrl(ru))
                    android.webkit.WebResourceResponse(
                        if (isPng) "image/png" else "image/jpeg", "UTF-8", 200, "OK",
                        mapOf("Content-Type" to if (isPng) "image/png" else "image/jpeg"),
                        java.io.ByteArrayInputStream(scaled)
                    )
                } catch (e: Exception) {
                    addLog("IMGERR " + (e.message ?: e::class.java.simpleName).take(40) + " " + shortUrl(ru))
                    null
                }
            }
    private fun onPageFinished() {
        bar.visibility = View.INVISIBLE
        if (isClassWeb && !seedDone) {
            seedDone = true
            val s = pendingSeed
            pendingSeed = null
            if (s == null) {
                scheduleProbe()
                return
            }
            // seed the persisted user store (retry until accepted), then
            // reload once so the SPA boots with the store populated
            fun doSeed(attempt: Int) {
                if (isFinishing) return
                web?.evaluate("try{localStorage.setItem('user', $s);'ok'}catch(e){'err'}") { res ->
                    if (isFinishing) return@evaluate
                    if (res != null && res.contains("ok")) {
                        handler.postDelayed({
                            if (isFinishing) return@postDelayed
                            clearPocketUniCookies()
                            web?.reload()
                        }, 250)
                    } else if (attempt < 4) {
                        handler.postDelayed({ doSeed(attempt + 1) }, 700)
                    } else {
                        scheduleProbe()
                    }
                }
            }
            doSeed(0)
            return
        }
        scheduleProbe()
    }

    private fun nav(u: String): Boolean {
        if (u.contains("pocketuni.net")) return false
        if (u.startsWith("http://") || u.startsWith("https://")) {
            try {
                startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, Uri.parse(u)))
            } catch (_: Exception) {}
            return true
        }
        return false
    }

    // Stale session cookies (WebView cookie jar persists across launches)
    // make the server reject the Authorization header with 401 - the web
    // re-auths through the bridge on every open, so wiping is safe.
    private fun clearPocketUniCookies() {
        try {
            val cm = android.webkit.CookieManager.getInstance()
            cm.removeAllCookies(null)
            cm.flush()
        } catch (_: Exception) {}
    }

    private fun addLog(line: String) {
        synchronized(loadLog) {
            loadLog.add(line)
            while (loadLog.size > 40) loadLog.removeAt(0)
        }
    }

    private fun shortUrl(u: String): String {
        return if (u.length > 90) u.substring(0, 87) + "..." else u
    }

    private fun showInfo(msg: String) {
        if (info == null) {
            info = TextView(this).apply {
                setBackgroundColor(Color.parseColor("#CCFFF3CD"))
                setTextColor(Color.parseColor("#FF856404"))
                setPadding(48, 24, 48, 24)
                textSize = 12f
                visibility = View.GONE
            }
            root_container?.addView(info, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM))
        }
        info?.text = msg
        info?.visibility = View.VISIBLE
    }

    private fun scheduleProbe() {
        probeTries = 0
        fun tryProbe() {
            if (isFinishing) return
            probeTries++
            web?.evaluate(PROBE_JS) { res ->
                if (isFinishing) return@evaluate
                val r = res?.trim() ?: "null"
                val usable = r != "null" && r.contains("\"u\"") && !r.contains("\"u\":\"\"")
                if (usable || probeTries >= 8) {
                    handleProbe(r)
                } else {
                    handler.postDelayed({ tryProbe() }, 2000)
                }
            }
        }
        handler.postDelayed({ tryProbe() }, 3000)
    }

    // unescape the JS-string that WebView evaluateJavascript wraps the
    // probe JSON in (quotes, backslashes, newlines) - built without
    // literal backslash escapes so the source cannot be mangled
    private fun unescapeJs(qs: String): String {
        if (!qs.startsWith('\u0022') || !qs.endsWith('\u0022') || qs.length < 2) return qs
        var t = qs.drop(1).dropLast(1)
        val bs = 92.toChar().toString()
        val q = 34.toChar().toString()
        t = t.replace(bs + bs, "\u0001")
        t = t.replace(bs + q, q)
        t = t.replace(bs + 'n', " ")
        t = t.replace("\u0001", bs)
        return t
    }

    private fun handleProbe(res: String) {
        try {
            val s = unescapeJs(res)
            val t = field(s, "t")
            val b = field(s, "b")
            val u = field(s, "u")
            val a = field(s, "A")
            val l = field(s, "L")
            val e = field(s, "E")
            val n = field(s, "N")
            val tk = field(s, "T")
            val sd = field(s, "S")
            val f401 = field(s, "F")
            val ft = field(s, "TF")
            val fs = field(s, "SF")
            val lu = field(s, "LU")
            val au = field(s, "AU")
            val wpx = field(s, "W")
            val sb = StringBuilder()
            sb.append("标题: ").append(if (t.isEmpty()) "(无)" else t).append("\n")
            sb.append("内核: 系统\n")
            sb.append("Android桥: ").append(if (a == "Y") "正常" else "缺失").append("\n")
            if (isClassWeb) {
                sb.append("用户缓存: ").append(when (l) {
                    "Y" -> "已写入"
                    "N" -> "未写入"
                    else -> "不可用"
                }).append("\n")
                sb.append("网页令牌: ").append(if (tk.isEmpty()) "无" else tk).append("\n")
                sb.append("网页sid: ").append(if (sd.isEmpty()) "无" else sd).append("\n")
            }
            if (e.isNotEmpty()) sb.append("页面报错: ").append(e).append("\n")
            if (f401.isNotEmpty()) sb.append("401记录: ").append(f401).append("\n")
            if (n.isNotEmpty()) sb.append("网络请求: ").append(n).append("\n")
            sb.append("最终URL: ").append(if (u.isEmpty()) "(无)" else u).append("\n")
            val logLines = synchronized(loadLog) { loadLog.toList() }
            if (logLines.isNotEmpty()) {
                sb.append("加载记录:\n")
                for (line in logLines) sb.append("  ").append(line).append("\n")
            }
            if (b.isEmpty() && (t.isEmpty() || t.length < 2)) {
                sb.append("页面内容为空\n请截图告知开发者")
                showInfo(sb.toString())
                diagBar?.text = "页面未加载完（点击看详情）"
                diagBar?.visibility = View.VISIBLE
                return
            }
            sb.append("窗口宽度: ").append(if (wpx.isEmpty()) "?" else wpx + "px").append("\n")
            val im = field(s, "IM")
            if (im.isNotEmpty()) sb.append("图片加载失败: ").append(im).append("\n")
            val op = field(s, "O")
            if (op.isNotEmpty()) sb.append("旧版授权: ").append(op).append("\n")
            diagFull = sb.toString()
            val has401 = f401.isNotEmpty()
            val compact = "诊断 " +
                " 桥" + if (a == "Y") "✓" else "缺失" +
                (if (isClassWeb) " | 令牌" + if (tk.isEmpty()) "无" else tk +
                    " | sid=" + if (sd.isEmpty()) "无" else sd else "") +
                if (has401) " | 401: " + f401 else (" | " + if (n.isEmpty()) "无网络记录" else n) +
                "  ↑截图发开发者"
            diagBar?.let {
                it.setTextColor(if (has401) Color.parseColor("#FFC62828") else Color.parseColor("#FF8D6E00"))
                it.setBackgroundColor(if (has401) Color.parseColor("#FFE57373") else Color.parseColor("#CCFFF8E1"))
                it.text = compact
                it.visibility = View.VISIBLE
            }
            if (isClassWeb) {
                val bTok = bridge?.getNewToken() ?: ""
                val bSid = bridge?.getSid() ?: ""
                diagBar?.text = compact + "  验证中..."
                diagFull += "\n桥令牌: " +
                    (if (bTok.isEmpty()) "无" else "len" + bTok.length + ":" + bTok.take(6)) +
                    "\n桥sid: " + (if (bSid.isEmpty()) "无" else bSid) +
                    "\n网页localStorage原始: " + (if (lu.isEmpty()) "(空)" else lu) +
                    "\n最近请求头: " + (if (au.isEmpty()) "无" else au)
                if (ft.isNotEmpty()) {
                    verifyPair(ft, fs) { vrW ->
                        if (isFinishing) return@verifyPair
                        diagFull += "\n本机验证·网页令牌: " + vrW
                        verifyPair(bTok, bSid) { vrB ->
                            if (isFinishing) return@verifyPair
                            diagBar?.text = compact + " | 验码 网" + shortVr(vrW) + " 桥" + shortVr(vrB)
                            diagFull += "\n本机验证·桥令牌: " + vrB
                        }
                    }
                } else {
                    verifyPair(bTok, bSid) { vrB ->
                        if (isFinishing) return@verifyPair
                        diagBar?.text = compact + " | 验码 桥" + shortVr(vrB)
                        diagFull += "\n\n本机验证·桥令牌: " + vrB
                    }
                }
            }
        } catch (_: Exception) {
            diagBar?.text = "诊断可用（点击看详情）"
            diagBar?.visibility = View.VISIBLE
        }
    }

    // On-device proof: call infocurr with the exact token/sid the web uses.
    // code 0 here while the web 401s => web store mismatch (ours to fix);
    // 401 here => the token itself is dead (user must re-login).
    private fun shortVr(vr: String): String {
        val m = Regex(""""code"\s*:\s*(\d+)""").find(vr)
        return m?.groupValues?.get(1) ?: vr.take(10)
    }

    private fun verifyPair(token: String, sid: String, result: (String) -> Unit) {
        Thread {
            val vr = try {
                val conn = java.net.URL("https://apis.pocketuni.net/uc/user/infocurr")
                    .openConnection() as java.net.HttpURLConnection
                conn.requestMethod = "GET"
                conn.setRequestProperty("Authorization", "Bearer " + token + ":" + sid)
                conn.setRequestProperty("User-Agent",
                    "client:Android version:7.1.39 Product:Pixel 6 OsVersion:12")
                conn.connectTimeout = 15000
                conn.readTimeout = 15000
                val code = conn.responseCode
                val body = (if (code >= 400) conn.errorStream else conn.inputStream)
                    ?.bufferedReader()?.readText()?.take(160) ?: ""
                "HTTP" + code + " " + body
            } catch (ex: Exception) {
                "ERR " + ex.message
            }
            runOnUiThread { result(vr) }
        }.start()
    }

    private fun showFullDiag() {
        val tv = TextView(this).apply {
            text = diagFull
            textSize = 12f
            setPadding(32, 8, 32, 8)
            movementMethod = android.text.method.ScrollingMovementMethod()
        }
        android.app.AlertDialog.Builder(this)
            .setTitle("网页诊断（请截图告知开发者）")
            .setView(android.widget.ScrollView(this).apply { addView(tv) })
            .setPositiveButton("关闭", null)
            .show()
    }

    private fun field(s: String, k: String): String {
        val p = "\"" + k + "\":\""
        val i = s.indexOf(p)
        if (i < 0) return ""
        val start = i + p.length
        val end = s.indexOf("\"", start)
        return if (end < 0) s.substring(start) else s.substring(start, end)
    }

    companion object {
        private const val HOOK_JS = "(function(){ if(window.__errHook) return 'ok'; window.__errs=[]; window.addEventListener('error',function(e){ try{window.__errs.push(e.message+' @'+(e.filename||'').slice(-50)+':'+e.lineno);}catch(_){} }); window.addEventListener('unhandledrejection',function(e){ try{window.__errs.push('promise: '+String(e.reason).slice(0,150));}catch(_){} }); if(!window.__netlog) window.__netlog=[]; if(window.__netHook) return 'ok'; window.__netHook=1; function log(u,st){ try{ window.__netlog.push(String(u||'').slice(-80)+' -> '+st); if(window.__netlog.length>12) window.__netlog.shift(); }catch(_){} } try{ var of=window.fetch; if(of){ window.fetch=function(){ var a=arguments; var p=of.apply(this,a); try{ var bu=''; try{ var opt=(a.length>1&&a[1])?a[1]:null; if(opt&&opt.body){bu=' body:'+String(opt.body).slice(0,120);} }catch(_){} p.then(function(r){ try{ log((typeof a[0]==='string'?a[0]:(a[0]&&a[0].url))||'', r.status+bu); }catch(_){} }); }catch(_){} return p; }; } }catch(_){} try{ var oo=XMLHttpRequest.prototype.open, os=XMLHttpRequest.prototype.send, oset=XMLHttpRequest.prototype.setRequestHeader; XMLHttpRequest.prototype.setRequestHeader=function(nm,v){ try{ if(String(nm).toLowerCase()==='authorization'){ window.__auth=String(v); } }catch(_){} return oset.apply(this,arguments); }; XMLHttpRequest.prototype.open=function(m,u){ try{ this.__u=u; }catch(_){} return oo.apply(this,arguments); }; XMLHttpRequest.prototype.send=function(){ var x=this; try{ x.__b=String(arguments[0]||'').slice(0,120); x.addEventListener('loadend',function(){ try{ var au=window.__auth?String(window.__auth).length+':'+String(window.__auth).slice(7,13)+':'+String(window.__auth).split(':').slice(-1)[0]:'NONE'; log(x.__u+' [A:'+au+']'+(x.__b?' body:'+x.__b:''), x.status); window.__auth=''; }catch(_){} }); }catch(_){} return os.apply(this,arguments); }; }catch(_){} window.__errHook=1; return 'ok'; })()"
        private const val PROBE_JS = "JSON.stringify({t:document.title||'',b:(document.body?document.body.innerText:'').slice(0,80),u:location.href,A:(typeof Android!=='undefined'?'Y':'N'),L:(function(){try{return localStorage.getItem('user')?'Y':'N'}catch(e){return 'E'}})(),E:(window.__errs?window.__errs.slice(0,2).join(' | '):''),N:(window.__netlog?window.__netlog.slice(-6).join(' | '):''),T:(function(){try{var u=JSON.parse(localStorage.getItem('user')||'null');if(!u||!u.token)return '';return 'len' + String(u.token).length + ':' + String(u.token).slice(0,6);}catch(e){return ''}})(),S:(function(){try{var u=JSON.parse(localStorage.getItem('user')||'null');return String(u&&u.sid!=null?u.sid:'');}catch(e){return ''}})(),F:(window.__netlog?window.__netlog.filter(function(x){return String(x).indexOf('401')>=0}).slice(-3).join(' | '):''),LU:(function(){try{var x=localStorage.getItem('user')||'';return x.length>420?x.slice(0,420)+'...':x}catch(e){return ''}})(),TF:(function(){try{var u=JSON.parse(localStorage.getItem('user')||'null');return String(u&&u.token?u.token:'')}catch(e){return ''}})(),SF:(function(){try{var u=JSON.parse(localStorage.getItem('user')||'null');return String(u&&u.sid!=null?u.sid:'')}catch(e){return ''}})(),AU:(window.__auth?String(window.__auth).length+':'+String(window.__auth).slice(7,13)+':'+String(window.__auth).split(':').slice(-1)[0]:'NONE'),W:String(window.innerWidth),DR:String(window.devicePixelRatio),O:(function(){try{return String(Android.getToken()).length+':' +String(Android.getSecretToken()).length}catch(e){return 'E'}})(),IM:(function(){try{var all=Array.prototype.slice.call(document.images);var bad=all.filter(function(i){return i.complete&&i.naturalWidth===0});return bad.slice(0,5).map(function(i){return String(i.currentSrc||i.src||'').slice(0,150)}).join(' || ')+' ['+bad.length+'/'+all.length+']'}catch(e){return 'E'}})()})"
    }
    override fun onResume() {
        super.onResume()
        // inject the JS error hook early (idempotent)
        web?.evaluate(HOOK_JS) { _ -> }
    }

    override fun onBackPressed() {
        if (web?.canGoBack() == true) {
            web?.goBack()
        } else {
            super.onBackPressed()
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        web?.destroy()
        super.onDestroy()
    }

    class PuBridge(private val activity: Activity, private val prefs: android.content.SharedPreferences,
                   private val seedToken: String, private val seedSid: String) {
        // seed (Dart in-memory) first: it is always the freshest value;
        // prefs lag behind until the SharedPreferences disk flush settles.
        // @JavascriptInterface is what the system WebView needs
        // (X5 accepted it too, per the official PuJSInterface).
        @JavascriptInterface fun getNewToken(): String =
            seedToken.ifEmpty { prefs.getString("lut_token", "") ?: "" }
        @JavascriptInterface fun getSid(): String =
            seedSid.ifEmpty {
                (prefs.getString("go_id", "") ?: "").ifEmpty {
                    prefs.getString("school_go_id", "") ?: ""
                }
            }
        @JavascriptInterface fun getNewUid(): String = prefs.getString("uid", "") ?: ""
        @JavascriptInterface fun getToken(): String = prefs.getString("oauth_token", "") ?: ""
        @JavascriptInterface fun getSecretToken(): String = prefs.getString("oauth_secret", "") ?: ""
        @JavascriptInterface fun getUid(): String = getNewUid()
        @JavascriptInterface fun getPuVersion(): String = "7.1.39"
        @JavascriptInterface fun getPuVersionCode(): String = "7139"
        @JavascriptInterface fun getOSVersion(): String = "Android " + Build.VERSION.RELEASE
        @JavascriptInterface fun log(msg: String) { Log.d("PuWebBridge", msg) }
        @JavascriptInterface fun closeWeb() { activity.runOnUiThread { activity.finish() } }
    }
}