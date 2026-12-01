package br.com.cuidatech.watch

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/** Guarda token do dispositivo e fila criptografados (RF43: nunca a senha da conta). */
class DeviceStore(context: Context) {
    private val prefs: SharedPreferences = EncryptedSharedPreferences.create(
        context, "cuidatech_device",
        MasterKey.Builder(context).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
    )

    var supabaseUrl: String?
        get() = prefs.getString("url", null)
        set(v) = prefs.edit().putString("url", v).apply()
    var anonKey: String?
        get() = prefs.getString("anon", null)
        set(v) = prefs.edit().putString("anon", v).apply()
    var deviceToken: String?
        get() = prefs.getString("token", null)
        set(v) = prefs.edit().putString("token", v).apply()
    var elderName: String?
        get() = prefs.getString("elder", null)
        set(v) = prefs.edit().putString("elder", v).apply()
    /** Modo demonstração: sensores reais, mas nada vai para a rede (usado pelo APK de teste do solo). */
    var demo: Boolean
        get() = prefs.getBoolean("demo", false)
        set(v) = prefs.edit().putBoolean("demo", v).apply()
    var tracking: Boolean
        get() = prefs.getBoolean("tracking", false)
        set(v) = prefs.edit().putBoolean("tracking", v).apply()

    var geofencesJson: String?
        get() = prefs.getString("fences", null)
        set(v) = prefs.edit().putString("fences", v).apply()

    var agendaJson: String?
        get() = prefs.getString("agenda", null)
        set(v) = prefs.edit().putString("agenda", v).apply()
    /** Itens marcados como feitos neste aparelho hoje (vale até o servidor confirmar). */
    var localDoneDay: String?
        get() = prefs.getString("localDoneDay", null)
        set(v) = prefs.edit().putString("localDoneDay", v).apply()
    var localDoneIds: Set<String>
        get() = prefs.getStringSet("localDoneIds", emptySet()) ?: emptySet()
        set(v) = prefs.edit().putStringSet("localDoneIds", v).apply()

    val queueStorage = object : QueueStorage {
        override fun read() = prefs.getString("queue", null)
        override fun write(text: String) = prefs.edit().putString("queue", text).apply()
    }

    fun clearPairing() = prefs.edit().remove("token").remove("elder").remove("fences").remove("agenda").putBoolean("tracking", false).apply()
}
