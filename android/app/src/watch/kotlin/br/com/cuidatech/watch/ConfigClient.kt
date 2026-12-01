package br.com.cuidatech.watch

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Busca as áreas combinadas (função watch-config). Bloqueante: chame fora da thread principal. */
object ConfigClient {
    /** Áreas combinadas e agenda do dia numa só chamada. null = falha (mantenha o que já tem). */
    fun fetchAll(store: DeviceStore): Pair<List<Fence>, List<AgendaItem>>? {
        val text = fetchText(store) ?: return null
        return runCatching { parse(text) to AgendaItem.parseResponse(text) }.getOrNull()
    }

    /** null = falha de rede/servidor (mantenha o que já tem). Lista vazia = não há áreas. */
    fun fetchFences(store: DeviceStore): List<Fence>? = fetchText(store)?.let { runCatching { parse(it) }.getOrNull() }

    private fun fetchText(store: DeviceStore): String? {
        val url = store.supabaseUrl; val token = store.deviceToken; val anon = store.anonKey
        if (url == null || token == null || anon == null) return null
        val c = URL("${url.trimEnd('/')}/functions/v1/watch-config").openConnection() as HttpURLConnection
        return try {
            c.requestMethod = "POST"; c.connectTimeout = 10_000; c.readTimeout = 15_000
            c.setRequestProperty("apikey", anon)
            c.setRequestProperty("Authorization", "Bearer $token")
            if (c.responseCode == 401) { store.clearPairing(); return null }
            if (c.responseCode != 200) return null
            c.inputStream.bufferedReader().readText()
        } catch (_: Throwable) { null } finally { c.disconnect() }
    }

    fun parse(text: String): List<Fence> {
        val arr = JSONObject(text).getJSONArray("geofences")
        return (0 until arr.length()).map {
            val o = arr.getJSONObject(it)
            Fence(o.getString("id"), o.getString("name"), o.getDouble("lat"), o.getDouble("lng"), o.getInt("radius"), o.optInt("grace", 5).coerceIn(1, 120))
        }
    }
}
