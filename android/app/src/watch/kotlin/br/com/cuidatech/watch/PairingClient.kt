package br.com.cuidatech.watch

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

class PairingException(message: String) : Exception(message)

/** Troca o código de 12 caracteres pelo token do dispositivo (função pair-device, action=redeem). */
object PairingClient {
    /** Bloqueante: chame fora da thread principal. Devolve (token, nome do idoso). */
    fun redeem(baseUrl: String, anonKey: String, code: String): Pair<String, String> {
        val c = URL("${baseUrl.trimEnd('/')}/functions/v1/pair-device").openConnection() as HttpURLConnection
        try {
            c.requestMethod = "POST"; c.connectTimeout = 10_000; c.readTimeout = 15_000; c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.setRequestProperty("apikey", anonKey)
            c.setRequestProperty("Authorization", "Bearer $anonKey")
            c.outputStream.use { it.write(JSONObject().put("action", "redeem").put("code", code).toString().toByteArray()) }
            val ok = c.responseCode == 200
            val text = (if (ok) c.inputStream else c.errorStream)?.bufferedReader()?.readText().orEmpty()
            if (!ok) {
                val msg = runCatching { JSONObject(text).getString("error") }.getOrDefault("Não foi possível parear")
                throw PairingException(if (c.responseCode == 404) "Código inválido ou expirado" else msg)
            }
            val j = JSONObject(text)
            return j.getString("device_token") to j.getString("elder_name")
        } finally { c.disconnect() }
    }
}
