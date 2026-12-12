package io.github.danielangaritagit.armario

import com.google.android.gms.common.moduleinstall.InstallStatusListener
import com.google.android.gms.common.moduleinstall.ModuleInstall
import com.google.android.gms.common.moduleinstall.ModuleInstallRequest
import com.google.android.gms.common.moduleinstall.ModuleInstallStatusUpdate
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dressia/recorte").setMethodCallHandler { call, result ->
            when (call.method) {
                "prepararModelo" -> prepararModelo(result)
                else -> result.notImplemented()
            }
        }
    }

    /**
     * El modelo para quitar fondos (ML Kit) lo descarga Google Play Services. Instalada desde Play Store,
     * la meta-data del manifiesto lo baja sola; instalada por Firebase App Distribution hay que pedirlo.
     * Responde "listo" o "error:<motivo>".
     */
    private fun prepararModelo(result: MethodChannel.Result) {
        val segmentador = SubjectSegmentation.getClient(SubjectSegmenterOptions.Builder().enableForegroundBitmap().build())
        val cliente = ModuleInstall.getClient(this)
        var respondido = false
        fun responder(valor: String) {
            if (respondido) return
            respondido = true
            segmentador.close()
            runOnUiThread { result.success(valor) }
        }

        cliente.areModulesAvailable(segmentador)
            .addOnSuccessListener { disponibilidad ->
                if (disponibilidad.areModulesAvailable()) {
                    responder("listo")
                    return@addOnSuccessListener
                }
                val oyente = object : InstallStatusListener {
                    override fun onInstallStatusUpdated(update: ModuleInstallStatusUpdate) {
                        when (update.installState) {
                            ModuleInstallStatusUpdate.InstallState.STATE_COMPLETED -> {
                                cliente.unregisterListener(this)
                                responder("listo")
                            }
                            ModuleInstallStatusUpdate.InstallState.STATE_FAILED,
                            ModuleInstallStatusUpdate.InstallState.STATE_CANCELED -> {
                                cliente.unregisterListener(this)
                                responder("error:instalacion ${update.errorCode}")
                            }
                        }
                    }
                }
                val pedido = ModuleInstallRequest.newBuilder().addApi(segmentador).setListener(oyente).build()
                cliente.installModules(pedido)
                    .addOnSuccessListener { if (it.areModulesAlreadyInstalled()) responder("listo") }
                    .addOnFailureListener { responder("error:${it.message}") }
            }
            .addOnFailureListener { responder("error:${it.message}") }
    }
}
