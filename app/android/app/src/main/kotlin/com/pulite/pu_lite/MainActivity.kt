package com.pulite.pu_lite

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "pulite/web"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    val url = call.argument<String>("url") ?: ""
                    val title = call.argument<String>("title") ?: ""
                    val seed = call.argument<String>("seed")
                    val token = call.argument<String>("token") ?: ""
                    val sid = call.argument<String>("sid") ?: ""
                    if (url.isNotEmpty()) {
                        val i = Intent(this, PuWebActivity::class.java)
                        i.putExtra("url", url)
                        i.putExtra("title", title)
                        if (seed != null) i.putExtra("seed", seed)
                        i.putExtra("token", token)
                        i.putExtra("sid", sid)
                        startActivity(i)
                    }
                    result.success(true)
                } else if (call.method == "download") {
                    val url = call.argument<String>("url") ?: ""
                    if (url.isEmpty()) {
                        result.error("empty", "no url", null)
                    } else {
                        // network + storage off the platform thread
                        Thread {
                            val msg = try { saveImageToGallery(url) } catch (e: Exception) { "保存失败：" + e.message }
                            runOnUiThread { result.success(msg) }
                        }.start()
                    }
                } else if (call.method == "saveBytes") {
                    // save an in-memory PNG (e.g. the rendered QR) to the album
                    val data = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "pu_image.png"
                    if (data == null || data.isEmpty()) {
                        result.error("empty", "no bytes", null)
                    } else {
                        Thread {
                            val msg = try {
                                saveBytesToGallery(data, name, "image/png")
                            } catch (e: Exception) {
                                "保存失败：" + e.message
                            }
                            runOnUiThread { result.success(msg) }
                        }.start()
                    }
                } else if (call.method == "legacyLogin") {
                    val account = call.argument<String>("account") ?: ""
                    val password = call.argument<String>("password") ?: ""
                    if (account.isEmpty() || password.isEmpty()) {
                        result.success(null)
                    } else {
                        Thread {
                            val r = try { LegacyLogin.login(account, password) } catch (_: Exception) { null }
                            runOnUiThread { result.success(r) }
                        }.start()
                    }
                } else {
                    result.notImplemented()
                }
            }
    }

    /** Download [url] into the Pictures/PuLite album.
     *
     *  API 29+  : MediaStore insert -> openOutputStream(rowUri) -> update(rowUri).
     *             NOTE: the IS_PENDING reset MUST target the *row* uri. Updating
     *             the collection uri (…/images/media) is rejected by MediaProvider
     *             with "Movement of content://media/external/images/media which
     *             isn't part of well-defined collection not allowed".
     *  API 21-28: public Pictures dir + media scan (needs WRITE_EXTERNAL_STORAGE,
     *             declared with maxSdkVersion=28).
     *  Any failure falls back to the app's external files dir so nothing is lost.
     */
    /** Write [bytes] into Pictures/PuLite using the same well-defined-collection
     *  path as [saveImageToGallery] (row-uri finalisation). */
    private fun saveBytesToGallery(bytes: ByteArray, name: String, mime: String): String {
        if (Build.VERSION.SDK_INT >= 29) {
            var rowUri: android.net.Uri? = null
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, name)
                    put(MediaStore.Images.Media.MIME_TYPE, mime)
                    put(MediaStore.Images.Media.RELATIVE_PATH,
                        Environment.DIRECTORY_PICTURES + "/PuLite")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val collection = MediaStore.Images.Media.getContentUri(
                    MediaStore.VOLUME_EXTERNAL_PRIMARY)
                rowUri = contentResolver.insert(collection, values)
                    ?: throw IllegalStateException("insert returned null")
                contentResolver.openOutputStream(rowUri)?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: throw IllegalStateException("openOutputStream returned null")
                contentResolver.update(rowUri,
                    ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) },
                    null, null)
                return "已保存到相册 Pictures/PuLite"
            } catch (e: Exception) {
                try { rowUri?.let { contentResolver.delete(it, null, null) } } catch (_: Exception) {}
            }
        } else {
            try {
                @Suppress("DEPRECATION")
                val dir = java.io.File(
                    Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_PICTURES), "PuLite")
                if (!dir.exists()) dir.mkdirs()
                val f = java.io.File(dir, name)
                f.writeBytes(bytes)
                android.media.MediaScannerConnection.scanFile(
                    this, arrayOf(f.absolutePath), arrayOf(mime), null)
                return "已保存到相册 Pictures/PuLite"
            } catch (_: Exception) {
            }
        }
        return try {
            val dir = getExternalFilesDir(Environment.DIRECTORY_PICTURES)
            val f = java.io.File(dir, name)
            f.writeBytes(bytes)
            "已保存到应用目录 " + f.absolutePath + "（相册不可写，请检查存储权限）"
        } catch (e2: Exception) {
            "保存失败：" + e2.message
        }
    }

    private fun saveImageToGallery(url: String): String {
        val conn = java.net.URL(url).openConnection()
        conn.connectTimeout = 20000
        conn.readTimeout = 60000
        val inStream: InputStream = conn.getInputStream()
        val bytes = inStream.readBytes()
        inStream.close()
        if (bytes.isEmpty()) return "保存失败：下载为空"
        // strip query/fragment before deriving the extension (img.pocketuni.net
        // urls carry ?imageView2/... which corrupts ext + MIME and makes the
        // MediaStore provider reject the insert on some ROMs)
        val pathOnly = url.substringBefore('?').substringBefore('#')
        var ext = pathOnly.substringAfterLast('.', "jpg")
        ext = ext.filter { it.isLetterOrDigit() }.take(4).lowercase()
        val okExt = setOf("jpg", "jpeg", "png", "webp", "gif", "bmp")
        if (!okExt.contains(ext)) ext = "jpg"
        val mime = if (ext == "jpg") "image/jpeg" else "image/" + ext
        val name = "pu_" + System.currentTimeMillis() + "." + ext
        if (Build.VERSION.SDK_INT >= 29) {
            var rowUri: android.net.Uri? = null
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, name)
                    put(MediaStore.Images.Media.MIME_TYPE, mime)
                    put(MediaStore.Images.Media.RELATIVE_PATH,
                        Environment.DIRECTORY_PICTURES + "/PuLite")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val collection = MediaStore.Images.Media.getContentUri(
                    MediaStore.VOLUME_EXTERNAL_PRIMARY)
                rowUri = contentResolver.insert(collection, values)
                    ?: throw IllegalStateException("insert returned null")
                contentResolver.openOutputStream(rowUri)?.use { out ->
                    out.write(bytes)
                    out.flush()
                } ?: throw IllegalStateException("openOutputStream returned null")
                // finalise on the ROW uri — collection updates are treated as a
                // media "move" and rejected on Android 11+
                val done = ContentValues().apply {
                    put(MediaStore.Images.Media.IS_PENDING, 0)
                }
                contentResolver.update(rowUri, done, null, null)
                return "已保存到相册 Pictures/PuLite"
            } catch (e: Exception) {
                // never leave a pending row behind
                try { rowUri?.let { contentResolver.delete(it, null, null) } } catch (_: Exception) {}
            }
        } else {
            try {
                @Suppress("DEPRECATION")
                val dir = java.io.File(
                    Environment.getExternalStoragePublicDirectory(
                        Environment.DIRECTORY_PICTURES), "PuLite")
                if (!dir.exists()) dir.mkdirs()
                val f = java.io.File(dir, name)
                f.writeBytes(bytes)
                android.media.MediaScannerConnection.scanFile(
                    this, arrayOf(f.absolutePath),
                    arrayOf(mime), null)
                return "已保存到相册 Pictures/PuLite"
            } catch (_: Exception) {
                // permission denied / no external storage -> fall through
            }
        }
        // last resort: app-private external dir (always writable, invisible in
        // the system gallery but the file is kept)
        return try {
            val dir = getExternalFilesDir(Environment.DIRECTORY_PICTURES)
            val f = java.io.File(dir, name)
            f.writeBytes(bytes)
            "已保存到应用目录 " + f.absolutePath + "（相册不可写，请检查存储权限）"
        } catch (e2: Exception) {
            "保存失败：" + e2.message
        }
    }
}
