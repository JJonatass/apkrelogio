package br.com.cuidatech.watch

import org.json.JSONArray
import org.json.JSONObject

/** Item da agenda do dia: remédio ("med") ou rotina ("routine"). [timeMin] = minutos desde 00:00. */
data class AgendaItem(
    val id: String,
    val kind: String,
    val title: String,
    val detail: String,
    val timeMin: Int,
    val done: Boolean,
) {
    val eventType get() = if (kind == "med") "tomeiRemedio" else "rotinaFeita"
    val timeText get() = "%02d:%02d".format(timeMin / 60, timeMin % 60)

    fun toJson() = JSONObject().put("id", id).put("kind", kind).put("title", title)
        .put("detail", detail).put("time", timeText).put("done", done)

    companion object {
        fun parseTime(s: String): Int {
            val p = s.split(":")
            return (p[0].toInt() * 60 + p[1].toInt()).coerceIn(0, 24 * 60 - 1)
        }

        fun fromJson(o: JSONObject, kind: String) = AgendaItem(
            id = o.getString("id"), kind = kind,
            title = if (kind == "med") o.getString("name") else o.getString("title"),
            detail = if (kind == "med") o.optString("dose", "") else "",
            timeMin = parseTime(o.getString("time")), done = o.optBoolean("done", false),
        )

        /** Resposta do watch-config: { meds: [...], routine: [...] }. */
        fun parseResponse(text: String): List<AgendaItem> {
            val root = JSONObject(text)
            val out = mutableListOf<AgendaItem>()
            root.optJSONArray("meds")?.let { a -> for (i in 0 until a.length()) out += fromJson(a.getJSONObject(i), "med") }
            root.optJSONArray("routine")?.let { a -> for (i in 0 until a.length()) out += fromJson(a.getJSONObject(i), "routine") }
            return out.sortedBy { it.timeMin }
        }

        /** Formato guardado no aparelho (lista de itens já com "kind"). */
        fun parseStored(text: String): List<AgendaItem> = runCatching {
            val a = JSONArray(text)
            (0 until a.length()).map {
                val o = a.getJSONObject(it)
                AgendaItem(o.getString("id"), o.getString("kind"), o.getString("title"), o.optString("detail", ""),
                    parseTime(o.getString("time")), o.optBoolean("done", false))
            }
        }.getOrDefault(emptyList())

        fun toStored(items: List<AgendaItem>): String = JSONArray(items.map { it.toJson() }).toString()
    }
}

/**
 * Decide quais lembretes tocar agora. Sem Android (testável com JUnit puro).
 * Regras: só itens NÃO feitos; começa no horário e vale por [windowMin] minutos (depois disso fica "atrasado" na
 * lista, sem insistir); repete a cada [repeatMin] minutos, no máximo [maxReminders] vezes; zera a cada dia.
 */
class ReminderPlanner(
    private val windowMin: Int = 90,
    private val repeatMin: Int = 10,
    private val maxReminders: Int = 4,
) {
    private class Sent(var count: Int, var lastMs: Long)
    private val sent = mutableMapOf<String, Sent>()
    private var day = ""

    @Synchronized
    fun due(items: List<AgendaItem>, nowMin: Int, nowMs: Long, today: String): List<AgendaItem> {
        if (today != day) { sent.clear(); day = today }
        val out = mutableListOf<AgendaItem>()
        for (it in items) {
            if (it.done) { sent.remove(it.id); continue }
            if (nowMin < it.timeMin || nowMin - it.timeMin > windowMin) continue
            val s = sent[it.id]
            if (s != null && (s.count >= maxReminders || nowMs - s.lastMs < repeatMin * 60_000L)) continue
            if (s == null) sent[it.id] = Sent(1, nowMs) else { s.count++; s.lastMs = nowMs }
            out += it
        }
        return out
    }
}
