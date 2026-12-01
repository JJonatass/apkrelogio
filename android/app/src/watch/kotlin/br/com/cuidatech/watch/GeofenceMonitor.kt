package br.com.cuidatech.watch

import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

data class Fence(val id: String, val name: String, val lat: Double, val lng: Double, val radiusM: Int, val graceMin: Int = 5)

/** Distância em metros entre dois pontos (haversine). */
fun distanceM(lat1: Double, lng1: Double, lat2: Double, lng2: Double): Double {
    val r = 6_371_000.0
    val p1 = Math.toRadians(lat1); val p2 = Math.toRadians(lat2)
    val dp = Math.toRadians(lat2 - lat1); val dl = Math.toRadians(lng2 - lng1)
    val a = sin(dp / 2).pow(2) + cos(p1) * cos(p2) * sin(dl / 2).pow(2)
    return 2 * r * atan2(sqrt(a), sqrt(1 - a))
}

/**
 * Decide quando avisar "saiu da área". Sem Android, testável com JUnit.
 *  - Só avisa na passagem de DENTRO para FORA (quem liga o relógio já fora da área não dispara).
 *  - Exige [outsideChecks] leituras seguidas fora E que a pessoa fique fora por [Fence.graceMin] minutos
 *    (configurado por área na tela "Áreas combinadas"); uma leitura ruim não pode alarmar a família.
 *  - Leitura com precisão pior que o raio é ignorada.
 *  - Depois de avisar, só rearma quando a pessoa volta para dentro; e há um intervalo mínimo por área.
 */
class GeofenceMonitor(
    private val outsideChecks: Int = 2,
    private val cooldownMs: Long = 30 * 60_000L,
    private val onExit: (Fence, Double) -> Unit,
) {
    private class S { var armed = false; var outside = 0; var outsideSince = 0L; var lastAlertAt = Long.MIN_VALUE / 2 }
    private val states = HashMap<String, S>()
    private var fences: List<Fence> = emptyList()

    fun update(list: List<Fence>) {
        fences = list
        states.keys.retainAll(list.map { it.id }.toSet())
    }

    fun onLocation(lat: Double, lng: Double, accuracyM: Float, nowMs: Long) {
        for (f in fences) {
            if (accuracyM > f.radiusM) continue
            val s = states.getOrPut(f.id) { S() }
            val d = distanceM(lat, lng, f.lat, f.lng)
            when {
                d <= f.radiusM -> { s.armed = true; s.outside = 0 }
                d > f.radiusM + accuracyM * 0.5 -> {
                    if (s.outside == 0) s.outsideSince = nowMs
                    s.outside++
                    if (s.armed && s.outside >= outsideChecks && nowMs - s.outsideSince >= f.graceMin * 60_000L &&
                        nowMs - s.lastAlertAt >= cooldownMs) {
                        s.armed = false
                        s.lastAlertAt = nowMs
                        onExit(f, d)
                    }
                }
                // zona cinzenta (na borda, dentro da incerteza do GPS): não muda nada
            }
        }
    }
}
