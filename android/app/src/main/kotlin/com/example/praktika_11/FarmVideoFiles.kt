package com.example.praktika_11

import android.app.Activity
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.File

internal class FarmVideoFiles(private val activity: Activity) {
    private val requestCode = 711
    private var result: MethodChannel.Result? = null
    private var attachment = false

    @Suppress("DEPRECATION")
    fun pick(method: String, callback: MethodChannel.Result) {
        check(result == null)
        attachment = method == "videoAttach"
        val intent = when (method) {
            "videoRecord" -> Intent(MediaStore.ACTION_VIDEO_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_VIDEO_QUALITY, 0)
                putExtra(MediaStore.EXTRA_DURATION_LIMIT, 180)
                putExtra(MediaStore.EXTRA_SIZE_LIMIT, 48L * 1024 * 1024)
            }
            else -> Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = if (attachment) "*/*" else "video/*"
            }
        }
        result = callback
        try {
            activity.startActivityForResult(intent, requestCode)
        } catch (error: Exception) {
            result = null
            throw error
        }
    }

    fun cached(path: String): File {
        val file = File(path).canonicalFile
        val directory = File(activity.cacheDir, "farm-video/media").canonicalFile
        val deviceDirectory = File(activity.filesDir, "farm-video").canonicalFile
        require(file.parentFile in listOf(directory, deviceDirectory) && file.isFile)
        return file
    }

    fun finish(code: Int, status: Int, data: Intent?): Boolean {
        if (code != requestCode) return false
        val pending = result ?: return true
        result = null
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) {
            pending.success(null)
            return true
        }
        val limit = (if (attachment) 12L else 48L) * 1024 * 1024
        Thread {
            var file: File? = null
            try {
                val resolver = activity.contentResolver
                val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null }
                    ?: if (limit > 12L * 1024 * 1024) "video.mp4" else "attachment"
                val directory = File(activity.cacheDir, "farm-video/import").apply { mkdirs() }
                val stale = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
                directory.listFiles()?.filter { it.lastModified() < stale }?.forEach { it.delete() }
                val target = File.createTempFile("upload-", ".tmp", directory)
                file = target
                var bytes = 0L
                checkNotNull(resolver.openInputStream(uri)).use { input ->
                    target.outputStream().use { output ->
                        val buffer = ByteArray(64 * 1024)
                        while (true) {
                            val count = input.read(buffer)
                            if (count == -1) break
                            bytes += count
                            require(bytes <= limit)
                            output.write(buffer, 0, count)
                        }
                    }
                }
                require(bytes > 0)
                if (limit > 12L * 1024 * 1024) {
                    val metadata = MediaMetadataRetriever()
                    try {
                        metadata.setDataSource(target.absolutePath)
                        require(metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) == "yes")
                        require((metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull() ?: 0L) > 0L)
                    } finally {
                        metadata.release()
                    }
                }
                activity.runOnUiThread {
                    pending.success(mapOf("path" to target.absolutePath, "name" to name))
                }
            } catch (error: Exception) {
                file?.delete()
                activity.runOnUiThread { pending.error("media_import", error.message, null) }
            }
        }.start()
        return true
    }
}
