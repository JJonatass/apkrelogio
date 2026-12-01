package br.com.cuidatech.watch

import org.junit.Assert.*
import org.junit.Test

class GeofenceMonitorTest {
    // Casa no Recife, raio de 300 m. 0,001° de latitude ~ 111 m.
    private val home = Fence("g1", "Casa", -8.0476, -34.8770, 300, graceMin = 0)
    private val alerts = mutableListOf<Pair<Fence, Double>>()
    private fun monitor(cooldown: Long = 30 * 60_000L) = GeofenceMonitor(2, cooldown) { f, d -> alerts += f to d }.also { it.update(listOf(home)) }
    private val inside = -8.0476 to -34.8770
    private val far = -8.0476 - 0.005 to -34.8770 // ~555 m ao sul

    @Test fun `distancia de 0,001 grau e cerca de 111 m`() {
        assertEquals(111.2, distanceM(0.0, 0.0, 0.001, 0.0), 0.5)
    }

    @Test fun `sair da area com duas leituras seguidas avisa`() {
        val m = monitor()
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 180_000)
        assertTrue(alerts.isEmpty()) // uma leitura só não basta
        m.onLocation(far.first, far.second, 20f, 360_000)
        assertEquals(1, alerts.size)
        assertEquals("Casa", alerts[0].first.name)
        assertTrue(alerts[0].second > 500)
    }

    @Test fun `uma leitura ruim no meio nao alarma`() {
        val m = monitor()
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 180_000)
        m.onLocation(inside.first, inside.second, 20f, 360_000) // voltou
        m.onLocation(far.first, far.second, 20f, 540_000)
        assertTrue(alerts.isEmpty())
    }

    @Test fun `ligar o relogio ja fora da area nao avisa`() {
        val m = monitor()
        repeat(5) { m.onLocation(far.first, far.second, 20f, it * 180_000L) }
        assertTrue(alerts.isEmpty())
    }

    @Test fun `depois de avisar so rearma ao voltar para dentro`() {
        val m = monitor(cooldown = 0)
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 1); m.onLocation(far.first, far.second, 20f, 2)
        repeat(4) { m.onLocation(far.first, far.second, 20f, 10L + it) }
        assertEquals(1, alerts.size)
        m.onLocation(inside.first, inside.second, 20f, 100)
        m.onLocation(far.first, far.second, 20f, 101); m.onLocation(far.first, far.second, 20f, 102)
        assertEquals(2, alerts.size)
    }

    @Test fun `intervalo minimo entre avisos da mesma area`() {
        val m = monitor(cooldown = 30 * 60_000L)
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 1); m.onLocation(far.first, far.second, 20f, 2)
        m.onLocation(inside.first, inside.second, 20f, 3)
        m.onLocation(far.first, far.second, 20f, 4); m.onLocation(far.first, far.second, 20f, 5)
        assertEquals(1, alerts.size) // saiu de novo em menos de 30 min
    }

    @Test fun `leitura com precisao pior que o raio e ignorada`() {
        val m = monitor()
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 500f, 1); m.onLocation(far.first, far.second, 500f, 2)
        assertTrue(alerts.isEmpty())
    }

    @Test fun `na borda dentro da incerteza do GPS nao conta como fora`() {
        val m = monitor()
        m.onLocation(inside.first, inside.second, 20f, 0)
        // ~ 320 m do centro (20 m fora do raio), precisão 100 m: zona cinzenta
        val edge = -8.0476 - 0.00288 to -34.8770
        m.onLocation(edge.first, edge.second, 100f, 1); m.onLocation(edge.first, edge.second, 100f, 2)
        assertTrue(alerts.isEmpty())
    }

    @Test fun `so avisa depois do tempo configurado fora da area`() {
        val slow = Fence("g2", "Praça", -8.0476, -34.8770, 300, graceMin = 10)
        val m = GeofenceMonitor(2, 0) { f, d -> alerts += f to d }.also { it.update(listOf(slow)) }
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 180_000)
        m.onLocation(far.first, far.second, 20f, 360_000)
        m.onLocation(far.first, far.second, 20f, 540_000)
        assertTrue(alerts.isEmpty()) // 6 min fora: ainda dentro do prazo de 10 min
        m.onLocation(far.first, far.second, 20f, 780_000) // 10 min depois da primeira leitura fora
        assertEquals(1, alerts.size)
    }

    @Test fun `voltar para dentro zera o relogio do tempo fora`() {
        val slow = Fence("g2", "Praça", -8.0476, -34.8770, 300, graceMin = 10)
        val m = GeofenceMonitor(2, 0) { f, d -> alerts += f to d }.also { it.update(listOf(slow)) }
        m.onLocation(inside.first, inside.second, 20f, 0)
        m.onLocation(far.first, far.second, 20f, 180_000)
        m.onLocation(far.first, far.second, 20f, 360_000)
        m.onLocation(inside.first, inside.second, 20f, 540_000) // voltou
        m.onLocation(far.first, far.second, 20f, 720_000)
        m.onLocation(far.first, far.second, 20f, 900_000)
        m.onLocation(far.first, far.second, 20f, 1_080_000) // só 6 min desde a nova saída
        assertTrue(alerts.isEmpty())
    }

    @Test fun `interpreta a resposta do servidor`() {
        val l = ConfigClient.parse("""{"geofences":[{"id":"a","name":"Casa","lat":-8.05,"lng":-34.88,"radius":300}]}""")
        assertEquals(Fence("a", "Casa", -8.05, -34.88, 300, 5), l[0]) // sem "grace": padrão de 5 min
        val g = ConfigClient.parse("""{"geofences":[{"id":"a","name":"Casa","lat":-8.05,"lng":-34.88,"radius":300,"grace":20}]}""")
        assertEquals(20, g[0].graceMin)
    }
}
