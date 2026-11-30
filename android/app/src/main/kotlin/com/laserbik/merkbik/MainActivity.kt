package com.laserbik.merkbik

import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Канал «ссылки»: какие приложения умеют открыть ссылку и открыть её в выбранном
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "merkbik/links")
            .setMethodCallHandler { call, result ->
                val url = call.argument<String>("url") ?: ""
                when (call.method) {
                    "handlers" -> result.success(handlers(url))
                    "open" -> result.success(open(url, call.argument<String>("package") ?: ""))
                    else -> result.notImplemented()
                }
            }
    }

    private fun viewIntent(url: String): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse(url)).addCategory(Intent.CATEGORY_BROWSABLE)

    private fun handlers(url: String): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        try {
            val pm = packageManager
            val seen = HashSet<String>()
            @Suppress("DEPRECATION")
            val found = pm.queryIntentActivities(viewIntent(url), PackageManager.MATCH_ALL)
            for (info in found) {
                val pkg = info.activityInfo.packageName
                if (pkg == packageName || !seen.add(pkg)) continue
                val app = info.activityInfo.applicationInfo
                out.add(
                    mapOf(
                        "package" to pkg,
                        "label" to pm.getApplicationLabel(app).toString(),
                        "icon" to iconBytes(pm.getApplicationIcon(app)),
                    )
                )
            }
        } catch (e: Exception) {
            // вернём то, что успели собрать
        }
        return out
    }

    private fun open(url: String, pkg: String): Boolean {
        return try {
            startActivity(viewIntent(url).setPackage(pkg).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun iconBytes(drawable: Drawable): ByteArray? {
        return try {
            val size = 96
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            drawable.setBounds(0, 0, size, size)
            drawable.draw(Canvas(bitmap))
            val stream = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
            stream.toByteArray()
        } catch (e: Exception) {
            null
        }
    }
}
