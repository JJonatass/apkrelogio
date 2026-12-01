package br.com.cuidatech.watch

import android.util.Log
import kotlinx.coroutines.delay
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

enum class SendResult { OK, RETRY, REJECTED }

/** Envia um evento ao watch-event. 2xx = entregue; 4xx = recusado (descarta); resto = tenta de novo. */
class EventUploader(private val store: DeviceStore) {

    fun send(e: QueuedEvent): SendResult {
        if (store.demo) { // demonstração: registra na tela em vez de enviar
            val hora = SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(Date(e.occurredAtMs))
            val titulo = e.details?.optString("item_id")?.takeIf { it.isNotEmpty() }?.let { id ->
                AgendaItem.parseStored(store.agendaJson ?: "[]").firstOrNull { it.id == id }?.title?.let { " · $it" }
            }.orEmpty()
            val extra = titulo + e.details?.let { d -> if (d.has("gyroPeak")) " · giro %.1f rad/s".format(Locale.US, d.optDouble("gyroPeak")) else "" }.orEmpty()
            WatchBridge.update { it.copy(events = (listOf("$hora · ${e.type}$extra") + it.events).take(20)) }
            return SendResult.OK
        }
        val url = store.supabaseUrl; val token = store.deviceToken; val anon = store.anonKey
        if (url == null || token == null || anon == null) return SendResult.RETRY
        val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(e.occurredAtMs))
        val body = JSONObject().put("id", e.id).put("type", e.type).put("occurred_at", iso).apply {
            e.lat?.let { put("lat", it) }; e.lng?.let { put("lng", it) }; e.details?.let { put("details", it) }
        }
        val c = URL("${url.trimEnd('/')}/functions/v1/watch-event").openConnection() as HttpURLConnection
        return try {
            c.requestMethod = "POST"; c.connectTimeout = 10_000; c.readTimeout = 15_000; c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.setRequestProperty("apikey", anon)
            c.setRequestProperty("Authorization", "Bearer $token")
            c.outputStream.use { it.write(body.toString().toByteArray()) }
            when (c.responseCode) {
                in 200..299 -> SendResult.OK
                401 -> { store.clearPairing(); SendResult.REJECTED } // relógio desvinculado/revogado (RF42)
                in 400..499 -> SendResult.REJECTED
                else -> SendResult.RETRY
            }
        } catch (t: Throwable) {
            Log.w("EventUploader", "falha de rede: ${t.message}")
            SendResult.RETRY
        } finally { c.disconnect() }
    }

    /** Esvazia a fila na ordem. Recuo exponencial entre falhas; para quando a fila zera ou cancela. */
    suspend fun drain(queue: EventQueue, onChange: () -> Unit) {
        var wait = 2_000L
        while (true) {
            val e = queue.peek() ?: return
            when (send(e)) {
                SendResult.OK, SendResult.REJECTED -> { queue.ack(e.id); wait = 2_000L; onChange() }
                SendResult.RETRY -> { delay(wait); wait = (wait * 2).coerceAtMost(60_000L) }
            }
        }
    }
}
