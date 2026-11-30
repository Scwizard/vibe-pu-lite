package com.pulite.pu_lite

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.UUID

/**
 * Official legacy-system login (pocketuni.net Sitelist/login). The legacy
 * endpoints (banner list, event list, ...) authenticate with the legacy
 * oauth pair, which the official app obtains from exactly this call. The
 * server verifies the X-Sign header produced by libsecure_lib_v2.so
 * (see com.pu.encrypt.StringEncryptor), so this call cannot be faked from
 * a non-official client without that library.
 */
object LegacyLogin {
    private val UA = "client:Android version:7.1.39 Brand:" + android.os.Build.BRAND +
        " Product:" + android.os.Build.MODEL + " OsVersion:" + android.os.Build.VERSION.RELEASE

    fun xSign(): String? {
        return try {
            val o = JSONObject()
            o.put("echo", UUID.randomUUID().toString())
            o.put("client", "android")
            o.put("timestamp", (System.currentTimeMillis() / 1000).toString())
            com.pu.encrypt.StringEncryptor.encrypt(o.toString())
        } catch (_: Exception) {
            null
        }
    }

    /**
     * Legacy password login. Returns mapOf("token", "secret") or null when
     * the call fails / the account has no legacy profile.
     */
    fun login(account: String, password: String): Map<String, String>? {
        val sign = xSign() ?: return null
        return try {
            val data = "email=" + URLEncoder.encode(account, "UTF-8") +
                "&password=" + URLEncoder.encode(password, "UTF-8") +
                "&client=1"
            val conn = URL("https://pocketuni.net/index.php?app=api&mod=Sitelist&act=login")
                .openConnection() as HttpURLConnection
            conn.requestMethod = "POST"
            conn.connectTimeout = 15000
            conn.readTimeout = 15000
            conn.doOutput = true
            conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
            conn.setRequestProperty("User-Agent", UA)
            conn.setRequestProperty("X-Sign", sign)
            conn.outputStream.use { it.write(data.toByteArray(Charsets.UTF_8)) }
            if (conn.responseCode != 200) return null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            // response shape varies; pull the pair wherever it sits
            val mTok = Regex("\"oauth_token\"\\s*:\\s*\"([^\"]+)\"").find(body)
            val mSec = Regex("\"oauth_token_secret\"\\s*:\\s*\"([^\"]+)\"").find(body)
            val ot = mTok?.groupValues?.get(1) ?: ""
            val os = mSec?.groupValues?.get(1) ?: ""
            if (ot.isEmpty()) null else mapOf("token" to ot, "secret" to os)
        } catch (_: Exception) {
            null
        }
    }
}
