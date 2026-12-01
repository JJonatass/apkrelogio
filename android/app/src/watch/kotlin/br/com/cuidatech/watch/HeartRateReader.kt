package br.com.cuidatech.watch

import android.content.Context
import androidx.health.services.client.HealthServices
import androidx.health.services.client.MeasureCallback
import androidx.health.services.client.data.Availability
import androidx.health.services.client.data.DataPointContainer
import androidx.health.services.client.data.DataType
import androidx.health.services.client.data.DeltaDataType
import kotlinx.coroutines.delay
import kotlinx.coroutines.guava.await
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Lê a frequência cardíaca por alguns segundos usando o Health Services (MeasureClient)
 * e devolve a média em bpm. Retorna null se o relógio não suporta a medição
 * ou se nenhuma amostra chegou (ex.: relógio frouxo ou fora do pulso).
 *
 * Requer a permissão BODY_SENSORS concedida em tempo de execução.
 */
class HeartRateReader(context: Context) {

    private val measureClient = HealthServices.getClient(context).measureClient

    suspend fun readAverageBpm(durationMs: Long = 8_000): Double? {
        val capabilities = measureClient.getCapabilitiesAsync().await()
        if (DataType.HEART_RATE_BPM !in capabilities.supportedDataTypesMeasure) return null

        val samples = CopyOnWriteArrayList<Double>()
        val callback = object : MeasureCallback {
            override fun onAvailabilityChanged(
                dataType: DeltaDataType<*, *>,
                availability: Availability,
            ) = Unit

            override fun onDataReceived(data: DataPointContainer) {
                data.getData(DataType.HEART_RATE_BPM).forEach { samples += it.value }
            }
        }

        measureClient.registerMeasureCallback(DataType.HEART_RATE_BPM, callback)
        try {
            delay(durationMs)
        } finally {
            measureClient.unregisterMeasureCallbackAsync(DataType.HEART_RATE_BPM, callback)
        }

        // Ignora leituras zeradas (sensor sem contato com a pele).
        val valid = samples.filter { it > 0.0 }
        return if (valid.isEmpty()) null else valid.average()
    }
}
