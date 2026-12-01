package br.com.cuidatech

import br.com.cuidatech.watch.AgendaItem
import br.com.cuidatech.watch.DeviceStore
import br.com.cuidatech.watch.FallDetectionService
import br.com.cuidatech.watch.PairingClient
import br.com.cuidatech.watch.WatchBridge
import android.Manifest
import android.content.pm.PackageManager
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.os.Bundle
import android.view.WindowManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Ponte Flutter <-> serviço. A lógica não mora aqui. */
class MainActivity : FlutterActivity() {
    private val scope = CoroutineScope(Dispatchers.Main)
    private var collect: Job? = null
    private lateinit var store: DeviceStore

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // A contagem pode abrir esta tela com o relógio bloqueado.
        setShowWhenLocked(true); setTurnScreenOn(true)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        store = DeviceStore(this)
        requestPermissions()
        if (store.tracking && canRunService()) {
            FallDetectionService.start(this)
        }
    }

    private val isWatch get() = packageManager.hasSystemFeature(PackageManager.FEATURE_WATCH)

    /** Relógio: sensores corporais. Celular (flavor solo): localização (tipo do serviço em primeiro plano). */
    private fun canRunService() = ContextCompat.checkSelfPermission(
        this, if (isWatch) Manifest.permission.BODY_SENSORS else Manifest.permission.ACCESS_FINE_LOCATION,
    ) == PackageManager.PERMISSION_GRANTED

    private fun requestPermissions() {
        val wanted = buildList {
            if (isWatch) add(Manifest.permission.BODY_SENSORS)
            add(Manifest.permission.ACCESS_FINE_LOCATION)
            if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }.filter { ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED }
        if (wanted.isNotEmpty()) requestPermissions(wanted.toTypedArray(), 1)
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, perms, results)
        if (store.tracking && canRunService()) {
            FallDetectionService.start(this)
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        val messenger = engine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "cuidatech/watch").setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> { refresh(); result.success(WatchBridge.state.value.toMap()) }
                "configure" -> {
                    store.supabaseUrl = call.argument<String>("url"); store.anonKey = call.argument<String>("anonKey")
                    store.demo = call.argument<Boolean>("demo") == true
                    result.success(null)
                }
                "pair" -> {
                    val code = call.argument<String>("code").orEmpty()
                    if (store.demo) { // demonstração: aceita qualquer código de 12 caracteres, sem servidor
                        if (code.filter { it.isLetterOrDigit() }.length != 12 || code.filter { it.isLetterOrDigit() }.all { it == 'Z' || it == 'z' }) {
                            result.error("pair", "Código inválido ou expirado", null)
                        } else {
                            store.deviceToken = "demo"; store.elderName = "Demonstração"; refresh(); result.success(null)
                        }
                        return@setMethodCallHandler
                    }
                    scope.launch {
                        try {
                            val (token, name) = withContext(Dispatchers.IO) {
                                PairingClient.redeem(store.supabaseUrl.orEmpty(), store.anonKey.orEmpty(), code)
                            }
                            store.deviceToken = token; store.elderName = name; refresh()
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("pair", e.message ?: "Não foi possível parear", null)
                        }
                    }
                }
                "startTracking" -> {
                    store.tracking = true
                    // Android 14: o serviço só sobe com a permissão de sensores já concedida.
                    if (canRunService()) {
                        FallDetectionService.start(this)
                    } else {
                        requestPermissions()
                    }
                    refresh(); result.success(null)
                }
                "sendEvent" -> {
                    FallDetectionService.instance?.sendManual(call.argument<String>("type").orEmpty())
                    result.success(null)
                }
                "simulateFall" -> { FallDetectionService.instance?.simulateFall(); result.success(null) }
                "stopTracking" -> { // vigilância em segundo plano: desligar de propósito
                    store.tracking = false
                    stopService(Intent(this, FallDetectionService::class.java))
                    refresh(); result.success(null)
                }
                "markDone" -> {
                    FallDetectionService.instance?.markDone(call.argument<String>("id").orEmpty())
                    result.success(null)
                }
                "batteryOk" -> result.success(batteryOk())
                "ignoreBattery" -> {
                    // Pede ao sistema para não "dormir" o app (celular). Em alguns relógios a tela não existe: ignora.
                    runCatching {
                        if (!batteryOk()) startActivity(
                            Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
                        )
                    }
                    result.success(null)
                }
                "cancelCountdown" -> { FallDetectionService.instance?.confirmOk(); result.success(null) }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "cuidatech/watch/state").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(args: Any?, sink: EventChannel.EventSink) {
                collect = scope.launch { WatchBridge.state.collect { sink.success(it.toMap()) } }
            }
            override fun onCancel(args: Any?) { collect?.cancel() }
        })
    }

    private fun batteryOk() = getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName)

    private fun refresh() = WatchBridge.update {
        it.copy(
            paired = store.deviceToken != null, elderName = store.elderName, tracking = store.tracking,
            agenda = AgendaItem.parseStored(store.agendaJson ?: "[]"),
        )
    }

    override fun onDestroy() { scope.coroutineContext[Job]?.cancel(); super.onDestroy() }
}
