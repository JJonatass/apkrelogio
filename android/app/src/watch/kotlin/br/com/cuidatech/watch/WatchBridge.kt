package br.com.cuidatech.watch

import kotlinx.coroutines.flow.MutableStateFlow

/** Estado compartilhado entre o serviço (dono da lógica) e a tela Flutter (só exibe). */
data class Snap(
    val paired: Boolean = false,
    val elderName: String? = null,
    val tracking: Boolean = false,
    val phase: String = "idle", // idle | countdown | cancelled | sent
    val secondsLeft: Int = 0,
    val queued: Int = 0,
    val lastDeliveredAt: Long? = null,
    // Só preenchidos no modo demonstração:
    val events: List<String> = emptyList(),
    val accel: Float = 0f,
    val gyro: Float = 0f,
    val agenda: List<AgendaItem> = emptyList(),
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "paired" to paired, "elderName" to elderName, "tracking" to tracking, "phase" to phase,
        "secondsLeft" to secondsLeft, "queued" to queued, "lastDeliveredAt" to lastDeliveredAt,
        "agenda" to agenda.map { mapOf("id" to it.id, "kind" to it.kind, "title" to it.title, "detail" to it.detail, "time" to it.timeText, "done" to it.done) },
        "events" to events, "accel" to accel.toDouble(), "gyro" to gyro.toDouble(),
    )
}

object WatchBridge {
    val state = MutableStateFlow(Snap())
    fun update(f: (Snap) -> Snap) { state.value = f(state.value) }
}
