package br.com.cuidatech.watch

import org.junit.Assert.*
import org.junit.Test

private class Mem : QueueStorage {
    var text: String? = null
    override fun read() = text
    override fun write(text: String) { this.text = text }
}

class EventQueueTest {
    private fun ev(i: Int) = QueuedEvent("id-$i", "teste", i.toLong())

    @Test fun `limite de 200 descarta o mais antigo (RF24)`() {
        val q = EventQueue(Mem())
        for (i in 1..205) q.add(ev(i))
        assertEquals(200, q.size())
        assertEquals("id-6", q.peek()!!.id)
    }

    @Test fun `mesmo id nao duplica`() {
        val q = EventQueue(Mem()); q.add(ev(1)); q.add(ev(1))
        assertEquals(1, q.size())
    }

    @Test fun `ack tira da fila e a ordem e mantida`() {
        val q = EventQueue(Mem()); q.add(ev(1)); q.add(ev(2))
        assertEquals("id-1", q.peek()!!.id)
        q.ack("id-1")
        assertEquals("id-2", q.peek()!!.id)
    }

    @Test fun `sobrevive a reinicio`() {
        val m = Mem(); EventQueue(m).apply { add(ev(1)); add(ev(2)) }
        val q2 = EventQueue(m)
        assertEquals(2, q2.size()); assertEquals("id-1", q2.peek()!!.id)
    }

    @Test fun `armazenamento corrompido nao derruba`() {
        val m = Mem().apply { text = "{{lixo" }
        assertEquals(0, EventQueue(m).size())
    }
}
