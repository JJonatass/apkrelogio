package br.com.cuidatech.watch

import org.junit.Assert.*
import org.junit.Test

class FallDetectorTest {
    private var fired = 0
    private val d = FallDetector { fired++ }

    /** Queda sintética: queda livre, impacto, rotação e 4 s parado em 1 g. */
    private fun fall(start: Long, rotate: Boolean = true) {
        var t = start
        d.onAccel(1f, t); t += 100
        if (rotate) d.onGyro(5f, t)
        d.onAccel(30f, t); t += 100
        while (t < start + 4_500) { d.onAccel(9.81f, t); t += 20 }
    }

    @Test fun `queda completa dispara`() { fall(10_000); assertEquals(1, fired) }

    @Test fun `sem rotacao nao dispara`() { fall(10_000, rotate = false); assertEquals(0, fired) }

    @Test fun `relogio fora do pulso nao dispara`() { d.onBody(false); fall(10_000); assertEquals(0, fired) }

    @Test fun `continuar se mexendo depois do impacto nao dispara`() {
        d.onAccel(1f, 10_000); d.onGyro(5f, 10_050); d.onAccel(30f, 10_100)
        var t = 10_100L
        while (t < 21_000) { d.onAccel(if ((t / 100) % 2 == 0L) 15f else 4f, t); t += 20 }
        assertEquals(0, fired)
    }

    @Test fun `segunda queda dentro do cooldown e ignorada`() {
        fall(10_000); fall(20_000); assertEquals(1, fired)
        fall(80_000); assertEquals(2, fired)
    }

    @Test fun `pressao entra nos detalhes sem ser condicao`() {
        var got: FallDetector.Details? = null
        val dd = FallDetector { got = it }
        dd.onPressure(1000f); dd.onAccel(1f, 0); dd.onGyro(5f, 50); dd.onPressure(1000.1f); dd.onAccel(30f, 100)
        var t = 100L; while (t < 4_500) { dd.onAccel(9.81f, t); t += 20 }
        assertNotNull(got); assertEquals(0.1f, got!!.pressureDeltaHpa!!, 0.01f)
    }
}
