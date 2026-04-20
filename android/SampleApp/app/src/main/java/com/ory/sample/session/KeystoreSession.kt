package com.ory.sample.session

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

class KeystoreSession(
    context: Context,
    fileName: String = "ory.session"
) : SessionStore {
    private val prefs: SharedPreferences = run {
        val masterKey = MasterKey.Builder(context)
            .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
            .build()
        EncryptedSharedPreferences.create(
            context, fileName, masterKey,
            EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
            EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM
        )
    }

    override fun save(token: String) { prefs.edit().putString(KEY, token).apply() }
    override fun load(): String? = prefs.getString(KEY, null)
    override fun clear() { prefs.edit().remove(KEY).apply() }

    private companion object { const val KEY = "session_token" }
}
