package br.com.cuidatech.watch

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import br.com.cuidatech.MainActivity

/**
 * Religa a vigilância depois que o aparelho reinicia ou o app é atualizado (só se estava ligada).
 * O Android 14+ pode recusar iniciar o serviço de localização/saúde "do nada" no boot: nesse caso
 * mostramos um aviso para o usuário tocar e reativar, em vez de falhar em silêncio.
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        val store = runCatching { DeviceStore(context) }.getOrNull() ?: return
        if (!store.tracking || store.deviceToken == null) return
        try {
            FallDetectionService.start(context)
        } catch (_: Throwable) {
            askToReactivate(context)
        }
    }

    private fun askToReactivate(c: Context) {
        val nm = c.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel("reativar", "Reativar vigilância", NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        nm.notify(3, NotificationCompat.Builder(c, "reativar")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle("CuidaTech parado")
            .setContentText("Toque para voltar a vigiar quedas.")
            .setContentIntent(open).setAutoCancel(true).build())
    }
}
