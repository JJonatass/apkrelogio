package br.com.cuidatech.watch

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.content.pm.PackageManager
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.core.app.NotificationCompat
import br.com.cuidatech.MainActivity
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import org.json.JSONObject
import java.util.UUID
import kotlin.math.sqrt

/**
 * Dono de tudo no relógio: sensores, contagem de 30 s, fila e envio.
 * Funciona sem a tela Flutter aberta. Neste app não há plano: TODOS os sensores ficam ativos.
 */
class FallDetectionService : Service(), SensorEventListener {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private lateinit var store: DeviceStore
    private lateinit var queue: EventQueue
    private lateinit var uploader: EventUploader
    private lateinit var sm: SensorManager
    // Só existe no relógio: o Health Services exige Android 11+ e não mede pulso no celular.
    private val isWatch by lazy { packageManager.hasSystemFeature(PackageManager.FEATURE_WATCH) }
    private val hr by lazy { HeartRateReader(this) }
    private val vibrator by lazy { getSystemService(Vibrator::class.java) }

    private val detector = FallDetector { details -> startCountdown(details) }
    private val geofences = GeofenceMonitor { fence, dist -> onLeftArea(fence, dist) }
    private var fenceJob: Job? = null
    private var reminderJob: Job? = null
    private val planner = ReminderPlanner()
    private var countdown: Job? = null
    private var drain: Job? = null
    private var wake: PowerManager.WakeLock? = null
    @Volatile private var okSignal: CompletableDeferred<Unit>? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        store = DeviceStore(this)
        queue = EventQueue(store.queueStorage)
        uploader = EventUploader(store)
        createChannels()
        startForegroundCompat()
        sm = getSystemService(SensorManager::class.java)
        // Celular com a tela apagada: sem isto o sistema pode parar de entregar o acelerômetro.
        if (!isWatch) {
            wake = getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "cuidatech:queda").also { it.acquire() }
        }
        registerSensors()
        publish()
        kick()
        startFenceLoop()
        startReminderLoop()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_OK) confirmOk()
        if (intent?.action == ACTION_DONE) intent.getStringExtra(EXTRA_ID)?.let { markDone(it) }
        return START_STICKY
    }
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        sm.unregisterListener(this)
        wake?.let { if (it.isHeld) it.release() }
        scope.cancel()
        if (instance === this) instance = null
        super.onDestroy()
    }

    // ---------------------------------------------------------------- sensores (todos ativos)

    private fun registerSensors() {
        val us = 20_000 // ~50 Hz
        sm.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let { sm.registerListener(this, it, us) }
        sm.getDefaultSensor(Sensor.TYPE_GYROSCOPE)?.let { sm.registerListener(this, it, us) }
        sm.getDefaultSensor(Sensor.TYPE_LOW_LATENCY_OFFBODY_DETECT)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }
        sm.getDefaultSensor(Sensor.TYPE_PRESSURE)?.let {
            sm.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL)
        }
    }

    private var lastLive = 0L
    private var liveAccel = 0f
    private var liveGyro = 0f

    override fun onSensorChanged(e: SensorEvent) {
        val now = SystemClock.elapsedRealtime()
        if (store.demo) { // valores ao vivo na tela de teste (5x por segundo)
            val m = sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2])
            if (e.sensor.type == Sensor.TYPE_ACCELEROMETER) liveAccel = m
            if (e.sensor.type == Sensor.TYPE_GYROSCOPE) liveGyro = m
            if (now - lastLive > 200) { lastLive = now; WatchBridge.update { it.copy(accel = liveAccel, gyro = liveGyro) } }
        }
        when (e.sensor.type) {
            Sensor.TYPE_ACCELEROMETER ->
                detector.onAccel(sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2]), now)
            Sensor.TYPE_GYROSCOPE ->
                detector.onGyro(sqrt(e.values[0] * e.values[0] + e.values[1] * e.values[1] + e.values[2] * e.values[2]), now)
            Sensor.TYPE_LOW_LATENCY_OFFBODY_DETECT -> detector.onBody(e.values[0] > 0.5f)
            Sensor.TYPE_PRESSURE -> detector.onPressure(e.values[0])
        }
    }

    override fun onAccuracyChanged(s: Sensor?, a: Int) = Unit

    // ---------------------------------------------------------------- contagem "Você está bem?"

    private fun startCountdown(d: FallDetector.Details) {
        if (store.deviceToken == null || !store.tracking) return // sem pareamento não há para quem avisar
        countdown?.cancel()
        countdown = scope.launch {
            val signal = CompletableDeferred<Unit>().also { okSignal = it }
            val occurredAt = System.currentTimeMillis() // RN08: horário do relógio
            // Lê o pulso DURANTE a contagem, para o envio no fim ser imediato.
            val bpmJob = async { if (isWatch) runCatching { hr.readAverageBpm(8_000) }.getOrNull() else null }
            val nm = getSystemService(NotificationManager::class.java)
            nm.notify(NOTIF_CONFIRM, confirmationNotification())
            vibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 500, 400), 0))
            var ok = false
            try {
                for (left in CONFIRM_SECONDS downTo 1) {
                    WatchBridge.update { it.copy(phase = "countdown", secondsLeft = left) }
                    if (signal.isCompleted) { ok = true; break }
                    withTimeoutOrNull(1_000) { signal.await() } // acorda na hora se tocar "Estou bem"
                }
                if (signal.isCompleted) ok = true
            } finally {
                vibrator.cancel(); nm.cancel(NOTIF_CONFIRM); okSignal = null
            }
            if (ok) {
                bpmJob.cancel()
                WatchBridge.update { it.copy(phase = "cancelled", secondsLeft = 0) } // RN09: nada é enviado
                delay(3_000)
                WatchBridge.update { it.copy(phase = "idle") }
                return@launch
            }
            val bpm = bpmJob.let { if (it.isCompleted) it.await() else { it.cancel(); null } }
            val loc = LocationHelper.lastKnown(this@FallDetectionService)
            val details = JSONObject().put("gyroPeak", d.gyroPeak.toDouble()).put("onBody", d.onBody).apply {
                bpm?.let { put("bpm", it.toInt()) }
                d.pressureDeltaHpa?.let { put("pressureDeltaHpa", it.toDouble()) }
            }
            enqueue(QueuedEvent(UUID.randomUUID().toString(), "quedaPossivel", occurredAt, loc?.latitude, loc?.longitude, details))
            WatchBridge.update { it.copy(phase = "sent", secondsLeft = 0) }
            delay(3_000)
            WatchBridge.update { it.copy(phase = "idle") }
        }
    }

    // ---------------------------------------------------------------- área combinada

    /** A cada 3 min lê a posição e confere com as áreas; a cada 30 min baixa as áreas de novo. */
    private fun startFenceLoop() {
        fenceJob?.cancel()
        fenceJob = scope.launch {
            var lastFetch = 0L
            runCatching { store.geofencesJson?.let { geofences.update(ConfigClient.parse("{\"geofences\":$it}")) } }
            while (true) {
                val now = System.currentTimeMillis()
                if (store.deviceToken != null && store.tracking && !store.demo) {
                    if (now - lastFetch > 30 * 60_000L) {
                        lastFetch = now
                        ConfigClient.fetchAll(store)?.let { (list, agenda) ->
                            mergeAgenda(agenda)
                            geofences.update(list)
                            store.geofencesJson = org.json.JSONArray(list.map {
                                JSONObject().put("id", it.id).put("name", it.name).put("lat", it.lat).put("lng", it.lng).put("radius", it.radiusM).put("grace", it.graceMin)
                            }).toString()
                        }
                    }
                    if (hasLocationPermission() && !store.geofencesJson.isNullOrBlank() && store.geofencesJson != "[]") {
                        LocationHelper.current(this@FallDetectionService)?.let {
                            geofences.onLocation(it.latitude, it.longitude, if (it.hasAccuracy()) it.accuracy else 50f, System.currentTimeMillis())
                        }
                    }
                }
                delay(3 * 60_000L)
            }
        }
    }

    private fun hasLocationPermission() =
        ContextCompat.checkSelfPermission(this, android.Manifest.permission.ACCESS_FINE_LOCATION) == android.content.pm.PackageManager.PERMISSION_GRANTED

    private fun onLeftArea(f: Fence, distM: Double) {
        val loc = LocationHelper.lastKnown(this)
        val d = JSONObject().put("area", f.name).put("distM", distM.toInt())
        enqueue(QueuedEvent(UUID.randomUUID().toString(), "foraArea", System.currentTimeMillis(), loc?.latitude, loc?.longitude, d))
    }

    // ---------------------------------------------------------------- agenda: lembretes e "Tomei"

    private fun today() = java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.US).format(java.util.Date())

    private fun currentAgenda(): List<AgendaItem> = AgendaItem.parseStored(store.agendaJson ?: "[]")

    /** Junta a agenda do servidor com o que foi marcado aqui e ainda não chegou lá (evita lembrar de novo). */
    private fun mergeAgenda(fromServer: List<AgendaItem>) {
        val localDone = if (store.localDoneDay == today()) store.localDoneIds else emptySet()
        val merged = fromServer.map { if (it.id in localDone) it.copy(done = true) else it }
        store.agendaJson = AgendaItem.toStored(merged)
        publish()
    }

    /** Dados de exemplo para o APK de teste (sem servidor): dois lembretes nos próximos minutos. */
    private fun seedDemoAgenda() {
        if (!store.demo || !store.agendaJson.isNullOrBlank()) return
        val now = java.util.Calendar.getInstance()
        val min = now.get(java.util.Calendar.HOUR_OF_DAY) * 60 + now.get(java.util.Calendar.MINUTE)
        val items = listOf(
            AgendaItem("demo-med-1", "med", "Losartana", "50 mg", (min + 1).coerceAtMost(1439), false),
            AgendaItem("demo-med-2", "med", "Metformina", "850 mg", (min + 3).coerceAtMost(1439), false),
            AgendaItem("demo-rot-1", "routine", "Caminhar 20 minutos", "", (min + 2).coerceAtMost(1439), false),
        )
        store.agendaJson = AgendaItem.toStored(items)
    }

    /** A cada 30 s confere a agenda e avisa o que está na hora. Só roda com a vigilância ligada. */
    private fun startReminderLoop() {
        reminderJob?.cancel()
        reminderJob = scope.launch {
            seedDemoAgenda()
            publish()
            while (true) {
                if (store.deviceToken != null && store.tracking) {
                    val cal = java.util.Calendar.getInstance()
                    val nowMin = cal.get(java.util.Calendar.HOUR_OF_DAY) * 60 + cal.get(java.util.Calendar.MINUTE)
                    val due = planner.due(currentAgenda(), nowMin, System.currentTimeMillis(), today())
                    due.forEach { remind(it) }
                }
                delay(30_000L)
            }
        }
    }

    private fun remind(item: AgendaItem) {
        val nm = getSystemService(NotificationManager::class.java)
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val done = PendingIntent.getService(
            this, 100 + (item.id.hashCode() and 0xFFFF),
            Intent(this, FallDetectionService::class.java).setAction(ACTION_DONE).putExtra(EXTRA_ID, item.id),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val titulo = if (item.kind == "med") "Hora do remédio" else "Hora da rotina"
        val texto = listOf(item.title, item.detail).filter { it.isNotBlank() }.joinToString(" · ") + " · ${item.timeText}"
        val n = NotificationCompat.Builder(this, CH_REMINDER)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle(titulo).setContentText(texto)
            .setPriority(NotificationCompat.PRIORITY_HIGH).setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setAutoCancel(true).setContentIntent(open)
            .addAction(0, if (item.kind == "med") "Tomei" else "Fiz", done)
            .build()
        nm.notify(NOTIF_REMINDER_BASE + (item.id.hashCode() and 0xFFFF), n)
        vibrator.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 300, 200, 300), -1))
    }

    /** "Tomei"/"Fiz": marca aqui na hora e manda pela fila (funciona sem internet, sem duplicar). */
    fun markDone(id: String) {
        val items = currentAgenda()
        val item = items.firstOrNull { it.id == id } ?: return
        if (item.done) return
        store.agendaJson = AgendaItem.toStored(items.map { if (it.id == id) it.copy(done = true) else it })
        val day = today()
        store.localDoneIds = (if (store.localDoneDay == day) store.localDoneIds else emptySet()) + id
        store.localDoneDay = day
        getSystemService(NotificationManager::class.java).cancel(NOTIF_REMINDER_BASE + (id.hashCode() and 0xFFFF))
        enqueue(QueuedEvent(UUID.randomUUID().toString(), item.eventType, System.currentTimeMillis(),
            details = JSONObject().put("item_id", id)))
    }

    // ---------------------------------------------------------------- fila e envio

    fun enqueue(e: QueuedEvent) { queue.add(e); publish(); kick() }

    /** Botões manuais (SOS, perdido, estou bem). "Estou bem" fora da contagem é só um aviso (RN09). */
    fun sendManual(type: String) {
        val loc = LocationHelper.lastKnown(this)
        enqueue(QueuedEvent(UUID.randomUUID().toString(), type, System.currentTimeMillis(), loc?.latitude, loc?.longitude))
    }

    /** Só para a tela de teste: dispara a contagem como se o detector tivesse achado uma queda. */
    fun simulateFall() = startCountdown(FallDetector.Details(0f, null, true))

    fun confirmOk() { okSignal?.complete(Unit) }

    private fun kick() {
        if (drain?.isActive == true) return
        drain = scope.launch {
            uploader.drain(queue) {
                WatchBridge.update { it.copy(lastDeliveredAt = System.currentTimeMillis()) }
                publish()
            }
            publish()
        }
    }

    private fun publish() = WatchBridge.update {
        it.copy(paired = store.deviceToken != null, elderName = store.elderName, tracking = store.tracking, queued = queue.size(), agenda = currentAgenda())
    }

    // ---------------------------------------------------------------- notificações

    private fun confirmationNotification(): Notification {
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val ok = PendingIntent.getService(
            this, 1, Intent(this, FallDetectionService::class.java).setAction(ACTION_OK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return NotificationCompat.Builder(this, CH_ALERT)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("Você está bem?")
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(open, true) // abre a tela grande mesmo com a tela apagada
            .setContentIntent(open)
            .addAction(0, "Estou bem", ok)
            .setTimeoutAfter(CONFIRM_SECONDS * 1_000L)
            .build()
    }

    private fun createChannels() {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CH_MONITOR, "Vigilância de quedas", NotificationManager.IMPORTANCE_LOW))
        nm.createNotificationChannel(NotificationChannel(CH_ALERT, "Você está bem?", NotificationManager.IMPORTANCE_HIGH))
        nm.createNotificationChannel(NotificationChannel(CH_REMINDER, "Lembretes de remédio e rotina", NotificationManager.IMPORTANCE_HIGH))
    }

    private fun startForegroundCompat() {
        val n = NotificationCompat.Builder(this, CH_MONITOR)
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("CuidaTech vigiando quedas")
            .setOngoing(true).build()
        // Android 14 exige a permissão em tempo de execução para cada tipo declarado.
        var type = 0
        if (Build.VERSION.SDK_INT >= 34) {
            val ok = android.content.pm.PackageManager.PERMISSION_GRANTED
            if (checkSelfPermission(android.Manifest.permission.BODY_SENSORS) == ok) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_HEALTH
            if (checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) == ok) type = type or ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
            if (type == 0) { stopSelf(); return }
        }
        ServiceCompat.startForeground(this, NOTIF_MONITOR, n, type)
    }

    companion object {
        const val CONFIRM_SECONDS = 30
        private const val ACTION_OK = "br.com.cuidatech.watch.ACTION_OK"
        private const val CH_MONITOR = "monitor"
        private const val CH_ALERT = "confirmacao"
        private const val CH_REMINDER = "lembrete"
        const val ACTION_DONE = "br.com.cuidatech.watch.ACTION_DONE"
        const val EXTRA_ID = "item_id"
        private const val NOTIF_REMINDER_BASE = 1000
        private const val NOTIF_MONITOR = 1
        private const val NOTIF_CONFIRM = 2
        @Volatile var instance: FallDetectionService? = null

        fun start(c: Context) = ContextCompat.startForegroundService(c, Intent(c, FallDetectionService::class.java))
    }
}
