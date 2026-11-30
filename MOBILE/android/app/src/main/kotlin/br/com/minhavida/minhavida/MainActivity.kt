package br.com.minhavida.minhavida

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Aviso de atualização (lib/atualizacao/atualizacao.dart).
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "br.com.minhavida/atualizacao",
        ).setMethodCallHandler { chamada, resultado ->
            when (chamada.method) {
                "versaoInstalada" -> resultado.success(versaoInstalada())
                "pastaDownload" -> resultado.success(pastaDownload().absolutePath)
                "instalar" -> {
                    val caminho = chamada.argument<String>("caminho")
                    if (caminho == null) {
                        resultado.error("argumento", "caminho ausente", null)
                    } else {
                        resultado.success(instalar(File(caminho)))
                    }
                }
                else -> resultado.notImplemented()
            }
        }
    }

    private fun versaoInstalada(): Int {
        val info = packageManager.getPackageInfo(packageName, 0)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toInt()
        } else {
            @Suppress("DEPRECATION")
            info.versionCode
        }
    }

    /** Pasta privada do cache; a mesma declarada em caminhos_atualizacao.xml. */
    private fun pastaDownload(): File =
        File(cacheDir, "atualizacoes").apply { mkdirs() }

    /**
     * Abre o instalador do Android para o APK baixado. Sem a permissão
     * "instalar apps desconhecidos", abre essa configuração e devolve
     * "sem_permissao" para o app pedir uma nova tentativa.
     */
    private fun instalar(apk: File): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !packageManager.canRequestPackageInstalls()
        ) {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:$packageName"),
                ),
            )
            return "sem_permissao"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.atualizacao", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_ACTIVITY_NEW_TASK,
                )
            },
        )
        return "iniciada"
    }
}
