package br.com.cuidatech.watch

import org.json.JSONArray
import org.json.JSONObject

/** Evento esperando envio. O id é gerado no relógio: o servidor ignora reenvios (RNF05). */
data class QueuedEvent(
    val id: String,
    val type: String,
    val occurredAtMs: Long,
    val lat: Double? = null,
    val lng: Double? = null,
    val details: JSONObject? = null,
) {
    fun toJson() = JSONObject().apply {
        put("id", id); put("type", type); put("occurredAtMs", occurredAtMs)
        lat?.let { put("lat", it) }; lng?.let { put("lng", it) }; details?.let { put("details", it) }
    }

    companion object {
        fun fromJson(o: JSONObject) = QueuedEvent(
            o.getString("id"), o.getString("type"), o.getLong("occurredAtMs"),
            if (o.has("lat")) o.getDouble("lat") else null,
            if (o.has("lng")) o.getDouble("lng") else null,
            o.optJSONObject("details"),
        )
    }
}

interface QueueStorage { fun read(): String?; fun write(text: String) }

/**
 * Fila offline (RF24): até [cap] eventos (200), persistida. Cheia, descarta o mais antigo.
 * Só sai da fila quando o servidor confirma (ack) — até lá o evento é "na fila".
 */
class EventQueue(private val storage: QueueStorage, private val cap: Int = 200) {
    private val items = ArrayDeque<QueuedEvent>()

    init {
        runCatching {
            val arr = JSONArray(storage.read() ?: "[]")
            for (i in 0 until arr.length()) items.addLast(QueuedEvent.fromJson(arr.getJSONObject(i)))
        }
    }

    @Synchronized fun add(e: QueuedEvent) {
        if (items.any { it.id == e.id }) return
        items.addLast(e)
        while (items.size > cap) items.removeFirst()
        save()
    }

    @Synchronized fun peek(): QueuedEvent? = items.firstOrNull()
    @Synchronized fun size(): Int = items.size

    @Synchronized fun ack(id: String) {
        if (items.removeAll { it.id == id }) save()
    }

    private fun save() = storage.write(JSONArray(items.map { it.toJson() }).toString())
}
