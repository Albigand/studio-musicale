package io.github.albigand.studio_musicale

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var onStop: ((String?) -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "studio_musicale/app")
        onStop = { reason -> runOnUiThread { channel.invokeMethod("stop", reason) } }
        MetronomeService.onStopRequested = onStop
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    askNotifications()
                    val intent = Intent(this, MetronomeService::class.java)
                        .putExtra("title", call.argument<String>("title"))
                        .putExtra("stop", call.argument<String>("stop"))
                    if (Build.VERSION.SDK_INT >= 26) startForegroundService(intent) else startService(intent)
                    result.success(null)
                }
                "stop" -> {
                    stopService(Intent(this, MetronomeService::class.java))
                    result.success(null)
                }
                "settings" -> {
                    startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        // chi riapre subito l'app ha già la schermata nuova: il servizio adesso è suo
        if (MetronomeService.onStopRequested === onStop) {
            MetronomeService.onStopRequested = null
            stopService(Intent(this, MetronomeService::class.java))
        }
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** Se la notifica viene negata il metronomo suona lo stesso: manca solo il pulsante Ferma. */
    private fun askNotifications() {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }
}
