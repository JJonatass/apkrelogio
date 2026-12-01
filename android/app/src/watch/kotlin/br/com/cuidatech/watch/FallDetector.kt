package br.com.cuidatech.watch

import kotlin.math.abs

/**
 * Máquina de estados da queda, sem dependência de Android (testável com JUnit puro).
 *
 *   IDLE -> FREE_FALL (aceleração ~0) -> IMPACT (pico) -> imobilidade por alguns segundos
 *        -> validação (giroscópio + relógio no pulso) -> onPossibleFall()
 *
 * Os limiares são pontos de partida e NÃO foram calibrados com quedas reais.
 * Pressão (barômetro) entra só como dado extra do evento (details), não como condição.
 */
class FallDetector(private val onPossibleFall: (Details) -> Unit) {

    data class Details(val gyroPeak: Float, val pressureDeltaHpa: Float?, val onBody: Boolean)

    private enum class State { IDLE, FREE_FALL, IMPACT }

    var freeFallThreshold = 3f      // m/s²
    var impactThreshold = 25f       // m/s²
    var impactWindowMs = 1_000L
    var stillnessMs = 3_000L
    var stillnessTolerance = 2f
    var maxWaitMs = 10_000L
    var gyroThreshold = 3f          // rad/s
    var rotationWindowMs = 5_000L
    var cooldownMs = 60_000L
    private val gravity = 9.81f

    private var state = State.IDLE
    private var freeFallAt = 0L
    private var impactAt = 0L
    private var lastMovementAt = 0L
    private var lastGyroPeakAt = Long.MIN_VALUE / 2
    private var gyroPeak = 0f
    private var lastAlertAt = Long.MIN_VALUE / 2
    private var onBody = true

    private var pressureBefore: Float? = null
    private var pressureNow: Float? = null

    fun onBody(value: Boolean) { onBody = value }

    fun onPressure(hpa: Float) {
        if (state == State.IDLE) pressureBefore = hpa // referência antes do evento
        pressureNow = hpa
    }

    fun onGyro(magnitude: Float, now: Long) {
        if (magnitude > gyroThreshold) {
            lastGyroPeakAt = now
            if (magnitude > gyroPeak) gyroPeak = magnitude
        }
    }

    /** [mag] = módulo da aceleração em m/s²; [now] em ms monotônicos. */
    fun onAccel(mag: Float, now: Long) {
        when (state) {
            State.IDLE -> if (mag < freeFallThreshold) {
                state = State.FREE_FALL
                freeFallAt = now
            }
            State.FREE_FALL -> when {
                mag > impactThreshold -> { state = State.IMPACT; impactAt = now; lastMovementAt = now }
                now - freeFallAt > impactWindowMs -> state = State.IDLE
            }
            State.IMPACT -> {
                if (abs(mag - gravity) > stillnessTolerance) lastMovementAt = now
                when {
                    now - lastMovementAt >= stillnessMs -> { state = State.IDLE; possibleFall(now) }
                    now - impactAt > maxWaitMs -> state = State.IDLE // voltou a se mover
                }
            }
        }
    }

    private fun possibleFall(now: Long) {
        if (now - lastAlertAt < cooldownMs) return
        val rotated = now - lastGyroPeakAt < rotationWindowMs
        if (!onBody || !rotated) return
        lastAlertAt = now
        val delta = pressureBefore?.let { b -> pressureNow?.let { it - b } }
        val d = Details(gyroPeak, delta, onBody)
        gyroPeak = 0f
        onPossibleFall(d)
    }
}
