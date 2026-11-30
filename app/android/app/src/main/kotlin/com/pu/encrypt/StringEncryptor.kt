package com.pu.encrypt

/**
 * JNI bridge to the official libsecure_lib_v2.so (shipped in jniLibs from the
 * official APK). The native symbols are bound to this exact class + method
 * names (Java_com_pu_encrypt_StringEncryptor_obf_1encrypt_117d4a1 etc.), so
 * the FQCN must stay com.pu.encrypt.StringEncryptor.
 */
class StringEncryptor {
    external fun obf_encrypt_17d4a1(bytes: ByteArray): ByteArray?
    external fun obf_decrypt_18f3c2(bytes: ByteArray): ByteArray?

    companion object {
        init {
            System.loadLibrary("secure_lib_v2")
        }

        fun encrypt(s: String): String? {
            if (s.isEmpty() || s.length > 1000) return null
            return try {
                val r = StringEncryptor().obf_encrypt_17d4a1(s.toByteArray(Charsets.UTF_8))
                    ?: return null
                android.util.Base64.encodeToString(r, android.util.Base64.NO_WRAP)
            } catch (_: Exception) {
                null
            }
        }
    }
}
