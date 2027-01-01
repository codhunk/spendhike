package com.example.spendhike

import android.Manifest
import android.content.ContentValues
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterFragmentActivity() {
    private lateinit var fileSaverChannel: MethodChannel
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveBytes: ByteArray? = null
    private var pendingSaveFilename: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        fileSaverChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            FILE_SAVER_CHANNEL
        )
        fileSaverChannel.setMethodCallHandler { call, result ->
            if (call.method != "saveReportFile") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val bytes = call.argument<ByteArray>("bytes")
            val filename = call.argument<String>("filename")
            val mimeType = call.argument<String>("mimeType")
            if (bytes == null || filename.isNullOrBlank() || mimeType.isNullOrBlank()) {
                result.error("INVALID_ARGUMENT", "File bytes, filename, and MIME type are required", null)
                return@setMethodCallHandler
            }

            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    result.success(saveWithMediaStore(bytes, filename, mimeType))
                } else {
                    saveToLegacyDownloads(bytes, filename, result)
                }
            } catch (error: Exception) {
                result.error("SAVE_FAILED", error.message ?: "Could not save file", null)
            }
        }
    }

    private fun saveWithMediaStore(bytes: ByteArray, filename: String, mimeType: String): String {
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, filename)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create file in Downloads")

        try {
            contentResolver.openOutputStream(uri)?.use { output ->
                output.write(bytes)
            } ?: throw IllegalStateException("Could not open file in Downloads")
            values.clear()
            values.put(MediaStore.MediaColumns.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return "${Environment.DIRECTORY_DOWNLOADS}/$filename"
        } catch (error: Exception) {
            contentResolver.delete(uri, null, null)
            throw error
        }
    }

    private fun saveToLegacyDownloads(
        bytes: ByteArray,
        filename: String,
        result: MethodChannel.Result
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            checkSelfPermission(Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED
        ) {
            if (pendingSaveResult != null) {
                result.error("SAVE_IN_PROGRESS", "Another file save is waiting for permission", null)
                return
            }
            pendingSaveResult = result
            pendingSaveBytes = bytes
            pendingSaveFilename = filename
            requestPermissions(
                arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
                WRITE_PERMISSION_REQUEST
            )
            return
        }
        result.success(writeLegacyDownload(bytes, filename))
    }

    @Suppress("DEPRECATION")
    private fun writeLegacyDownload(bytes: ByteArray, filename: String): String {
        val downloads = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        if (!downloads.exists() && !downloads.mkdirs()) {
            throw IllegalStateException("Could not create Downloads folder")
        }
        val file = File(downloads, filename)
        FileOutputStream(file).use { it.write(bytes) }
        return "${Environment.DIRECTORY_DOWNLOADS}/$filename"
    }

    @Suppress("DEPRECATION")
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != WRITE_PERMISSION_REQUEST) return

        val result = pendingSaveResult ?: return
        val bytes = pendingSaveBytes
        val filename = pendingSaveFilename
        pendingSaveResult = null
        pendingSaveBytes = null
        pendingSaveFilename = null

        if (grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            result.error("PERMISSION_DENIED", "Storage permission is required to save to Downloads", null)
            return
        }
        try {
            if (bytes == null || filename == null) {
                throw IllegalStateException("File data was lost while requesting permission")
            }
            result.success(writeLegacyDownload(bytes, filename))
        } catch (error: Exception) {
            result.error("SAVE_FAILED", error.message ?: "Could not save file", null)
        }
    }

    companion object {
        private const val FILE_SAVER_CHANNEL = "spendhike/file_saver"
        private const val WRITE_PERMISSION_REQUEST = 4201
    }
}
