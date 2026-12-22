package pe.glpcontrol.glp_control

import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Canal `glp/sistema` (ver `lib/datos/sistema.dart`): estado del ahorro de batería y ajustes de la app. */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "glp/sistema").setMethodCallHandler { llamada, resultado ->
            when (llamada.method) {
                // true si Android no restringe la app por batería (la tarea de envío corre con la app cerrada).
                "sinRestriccionBateria" -> {
                    val energia = getSystemService(POWER_SERVICE) as PowerManager
                    resultado.success(energia.isIgnoringBatteryOptimizations(packageName))
                }
                // Pantalla «Información de la app», donde está el ahorro de batería (también en Xiaomi).
                "abrirAjustesApp" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    resultado.success(null)
                }
                else -> resultado.notImplemented()
            }
        }
    }
}
