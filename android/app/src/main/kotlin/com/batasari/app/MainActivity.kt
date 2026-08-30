package com.batasari.app

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private val channel = "batasari/share"

    private val instagram = "com.instagram.android"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channel
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasInstagram" -> result.success(isInstalled(instagram))

                "instagramStory" -> {
                    val path = call.argument<String>("path")

                    if (path == null) {
                        result.success(false)
                    } else {
                        result.success(openStory(path))
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun isInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, 0)
            true
        } catch (e: PackageManager.NameNotFoundException) {
            false
        }
    }

    /**
     * Hands the image to Instagram's Story editor.
     *
     * Instagram cannot read our private files directly, so the image
     * goes through a FileProvider content:// URI with read permission
     * granted to that one intent.
     *
     * This opens the editor with the image already placed - the user
     * still taps "Your story" to publish. Posting without that tap is
     * not available to third-party apps.
     */
    private fun openStory(path: String): Boolean {
        return try {
            val file = File(path)

            if (!file.exists()) {
                return false
            }

            val uri: Uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file
            )

            val intent = Intent("com.instagram.share.ADD_TO_STORY").apply {
                setDataAndType(uri, "image/jpeg")
                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION
                setPackage(instagram)
            }

            if (intent.resolveActivity(packageManager) == null) {
                return false
            }

            grantUriPermission(
                instagram,
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )

            startActivity(intent)

            true
        } catch (e: Exception) {
            false
        }
    }
}
