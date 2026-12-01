package br.com.cuidatech.watch

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ReminderPlannerTest {
    private fun med(id: String, hhmm: String, done: Boolean = false) =
        AgendaItem(id, "med", "Remédio $id", "1 cp", AgendaItem.parseTime(hhmm), done)
    private val min = 60_000L

    @Test fun naoAvisaAntesDoHorario() {
        val p = ReminderPlanner()
        assertTrue(p.due(listOf(med("a", "08:00")), 7 * 60 + 59, 0, "d1").isEmpty())
    }

    @Test fun avisaNoHorarioERepeteACadaDezMinutosAteQuatroVezes() {
        val p = ReminderPlanner()
        val items = listOf(med("a", "08:00"))
        assertEquals(1, p.due(items, 480, 0, "d1").size)
        assertTrue(p.due(items, 485, 5 * min, "d1").isEmpty())
        assertEquals(1, p.due(items, 490, 10 * min, "d1").size)
        assertEquals(1, p.due(items, 500, 20 * min, "d1").size)
        assertEquals(1, p.due(items, 510, 30 * min, "d1").size)
        assertTrue("no máximo 4 avisos", p.due(items, 520, 40 * min, "d1").isEmpty())
    }

    @Test fun naoAvisaOQueJaFoiFeito() {
        val p = ReminderPlanner()
        assertTrue(p.due(listOf(med("a", "08:00", done = true)), 480, 0, "d1").isEmpty())
    }

    @Test fun depoisDaJanelaNaoInsisteMais() {
        val p = ReminderPlanner(windowMin = 90)
        assertTrue(p.due(listOf(med("a", "08:00")), 480 + 91, 0, "d1").isEmpty())
    }

    @Test fun diaNovoZeraOsAvisos() {
        val p = ReminderPlanner()
        val items = listOf(med("a", "08:00"))
        repeat(1) { p.due(items, 480, 0, "d1") }
        assertEquals(1, p.due(items, 480, 24 * 60 * min, "d2").size)
    }

    @Test fun agendaRoundTripEFormatoDoServidor() {
        val json = """{"geofences":[],"meds":[{"id":"m1","name":"Losartana","dose":"50 mg","time":"08:00","done":false}],
            "routine":[{"id":"r1","title":"Caminhar","time":"07:00","done":true}]}"""
        val items = AgendaItem.parseResponse(json)
        assertEquals(listOf("r1", "m1"), items.map { it.id })
        assertEquals("tomeiRemedio", items[1].eventType)
        assertEquals("rotinaFeita", items[0].eventType)
        assertEquals(items, AgendaItem.parseStored(AgendaItem.toStored(items)))
    }
}
