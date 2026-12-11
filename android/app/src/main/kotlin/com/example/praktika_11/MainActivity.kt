package com.example.praktika_11

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.os.Build
import android.net.Uri
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import androidx.core.content.FileProvider
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.qrcode.QRCodeReader
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val videoFiles by lazy { FarmVideoFiles(this) }
    private val database by lazy { FarmDatabase(applicationContext) }
    private val disk = Executors.newSingleThreadExecutor()
    private var platform: MethodChannel? = null
    private var fileResult: MethodChannel.Result? = null
    private var fileAction: ((Uri) -> Unit)? = null
    private var locationResult: MethodChannel.Result? = null
    private var locationAction: (() -> Unit)? = null
    private val prefs by lazy { getSharedPreferences("aqyldy", MODE_PRIVATE) }
    private val aiPrefs by lazy { getSharedPreferences("aqyldy_ai", MODE_PRIVATE) }
    private val keyAlias = "aqyldy_gemini_v1"
    private var photoResult: MethodChannel.Result? = null
    private var cameraFile: File? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        platform = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "aqyldy/android")
        platform?.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "load" -> runDisk(result) {
                            database.read("farm") ?: prefs.getString("farm", null)?.also {
                                if (database.write("farm", it)) prefs.edit().remove("farm").apply()
                            }
                        }
                        "save" -> runDisk(result) {
                            val saved = database.write("farm", call.arguments as String)
                            if (saved) runCatching { FarmReminder.schedule(applicationContext) }
                            saved
                        }
                        "docRead" -> runDisk(result) { database.read(call.arguments as String) }
                        "docWrite" -> {
                            val arguments = call.arguments as List<*>
                            runDisk(result) { database.write(arguments[0] as String, arguments[1] as String) }
                        }
                        "photoSave" -> runDisk(result) {
                            val bytes = call.arguments as ByteArray
                            require(bytes.isNotEmpty() && bytes.size <= 8 * 1024 * 1024)
                            val dir = File(filesDir, "photos").apply { mkdirs() }
                            val extension = if ((bytes.first().toInt() and 255) == 137) ".png" else ".jpg"
                            val image = File.createTempFile("photo-", extension, dir)
                            image.writeBytes(bytes)
                            image.absolutePath
                        }
                        "decodeAnimalQr" -> runDisk(result) { decodeAnimalQr(call.arguments as ByteArray) }
                        "initialLink" -> result.success(intent.dataString)
                        "network" -> {
                            val manager = getSystemService(ConnectivityManager::class.java)
                            val connection = manager.getNetworkCapabilities(manager.activeNetwork)
                            result.success(connection?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true)
                        }
                        "dial" -> {
                            startActivity(Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", call.arguments as String, null)))
                            result.success(null)
                        }
                        "gps" -> requestLocation(result, call.arguments == true)
                        "fileExport" -> {
                            val arguments = call.arguments as List<*>
                            val kind = arguments[0] as String
                            val csv = arguments[1] as? String
                            val isCsv = kind == "csv"
                            val choose = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = if (isCsv) "text/csv" else "application/zip"
                                putExtra(Intent.EXTRA_TITLE, if (isCsv) "aqyldy-egin.csv" else "aqyldy-egin-backup.zip")
                            }
                            farmFile(choose, result) { uri -> FarmFiles.export(applicationContext, uri, kind, csv) }
                        }
                        "fileRestore" -> {
                            val choose = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/zip"
                            }
                            farmFile(choose, result) { uri ->
                                FarmFiles.restore(applicationContext, uri)
                                prefs.edit().remove("farm").apply()
                                runCatching { FarmReminder.schedule(applicationContext) }
                            }
                        }
                        "aiRead" -> runDisk(result) { readAiKey() }
                        "aiSave" -> runDisk(result) { saveAiKey(call.arguments as String) }
                        "aiDelete" -> runDisk(result) { aiPrefs.edit().remove("credential").commit() }
                        "marketSessionRead" -> runDisk(result) { readAiKey("market_session") }
                        "marketSessionSave" -> runDisk(result) { saveAiKey(call.arguments as String, "market_session") }
                        "videoSessionRead" -> runDisk(result) { readAiKey("video_session") }
                        "videoSessionSave" -> runDisk(result) { saveAiKey(call.arguments as String, "video_session") }
                        "videoDirectory" -> result.success(File(cacheDir, "farm-video").apply { mkdirs() }.absolutePath)
                        "videoDeviceDirectory" -> result.success(File(filesDir, "farm-video").apply { mkdirs() }.absolutePath)
                        "videoPick", "videoRecord", "videoAttach" -> videoFiles.pick(call.method, result)
                        "videoExport" -> {
                            val file = videoFiles.cached(call.argument<String>("path")!!)
                            val choose = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = call.argument<String>("mime")!!
                                putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                            }
                            farmFile(choose, result) { uri ->
                                checkNotNull(contentResolver.openOutputStream(uri)).use { output ->
                                    file.inputStream().use { it.copyTo(output) }
                                }
                            }
                        }
                        "videoOpen" -> {
                            val file = videoFiles.cached(call.argument<String>("path")!!)
                            val uri = FileProvider.getUriForFile(this, "$packageName.farmphotos", file)
                            startActivity(Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, call.argument<String>("mime")!!)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            })
                            result.success(null)
                        }
                        "videoShare" -> {
                            val send = Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                            }
                            startActivity(Intent.createChooser(send, null))
                            result.success(null)
                        }
                        "marketCacheRead" -> runDisk(result) {
                            marketCacheFile(call.arguments as String).takeIf { it.isFile }?.absolutePath
                        }
                        "marketCacheWrite" -> runDisk(result) {
                            val args = call.arguments as List<*>
                            val target = marketCacheFile(args[0] as String)
                            val bytes = args[1] as ByteArray
                            require(bytes.isNotEmpty() && bytes.size <= 204800)
                            val directory = requireNotNull(target.parentFile).apply { mkdirs() }
                            val temp = File.createTempFile("download-", ".jpg", directory)
                            try {
                                temp.writeBytes(bytes)
                                check(temp.renameTo(target))
                            } finally {
                                temp.delete()
                            }
                            directory.listFiles()?.sortedByDescending { it.lastModified() }
                                ?.drop(250)?.forEach { it.delete() }
                            target.absolutePath
                        }
                        "open" -> {
                            val uri = Uri.parse(call.arguments as String)
                            require(uri.scheme == "https")
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(null)
                        }
                        "photo", "camera", "marketGallery", "marketCamera" -> {
                            if (photoResult != null) {
                                result.error("busy", "Photo picker is active", null)
                            } else {
                                val market = call.method.startsWith("market")
                                val intent = if (call.method == "camera" || call.method == "marketCamera") {
                                    val directory = File(cacheDir, "farm-camera").apply { mkdirs() }
                                    val file = File.createTempFile("capture-", ".jpg", directory)
                                    cameraFile = file
                                    val uri = FileProvider.getUriForFile(this, "$packageName.farmphotos", file)
                                    Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                                        putExtra(MediaStore.EXTRA_OUTPUT, uri)
                                        clipData = ClipData.newRawUri("farm-camera", uri)
                                        addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                } else Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "image/*"
                                    if (market) putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                                }
                                startActivityForResult(intent, if (market) 703 else 701)
                                photoResult = result
                            }
                        }
                        "alert" -> result.success(allowAlerts() && FarmReminder.post(this, call.arguments as String))
                        "enableAlerts" -> {
                            val enabled = allowAlerts() && FarmReminder.enabled(this)
                            if (enabled) FarmReminder.schedule(this)
                            result.success(enabled)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    if (call.method == "camera") {
                        cameraFile?.delete()
                        cameraFile = null
                    }
                    result.error("android", error.message, null)
                }
            }
    }

    private fun runDisk(result: MethodChannel.Result, action: () -> Any?) {
        disk.execute {
            try {
                val value = action()
                runOnUiThread { result.success(value) }
            } catch (_: Exception) {
                runOnUiThread { result.error("local", "Local operation failed", null) }
            }
        }
    }

    private fun decodeAnimalQr(bytes: ByteArray): String? {
        require(bytes.size <= 8 * 1024 * 1024)
        val dimensions = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, dimensions)
        var sample = 1
        while (maxOf(dimensions.outWidth, dimensions.outHeight) / sample > 1800) sample *= 2
        val bitmap = BitmapFactory.decodeByteArray(
            bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample }
        ) ?: return null
        try {
            val pixels = IntArray(bitmap.width * bitmap.height)
            bitmap.getPixels(pixels, 0, bitmap.width, 0, 0, bitmap.width, bitmap.height)
            val image = RGBLuminanceSource(bitmap.width, bitmap.height, pixels)
            val qr = runCatching {
                QRCodeReader().decode(BinaryBitmap(HybridBinarizer(image)), mapOf(DecodeHintType.TRY_HARDER to true)).text
            }.getOrNull() ?: return null
            return qr.takeIf { it.matches(Regex("aqyldy://animal/[0-9]{10,24}")) }
        } finally {
            bitmap.recycle()
        }
    }

    private fun farmFile(intent: Intent, result: MethodChannel.Result, action: (Uri) -> Unit) {
        if (fileResult != null) {
            result.error("busy", "File picker is active", null)
            return
        }
        startActivityForResult(intent, 707)
        fileResult = result
        fileAction = action
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.data?.scheme == "aqyldy") platform?.invokeMethod("animalLink", intent.dataString)
    }

    private fun requestLocation(result: MethodChannel.Result, exact: Boolean) {
        if (locationResult != null) {
            result.error("busy", "Location request in progress", null)
            return
        }
        val fine = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (fine || (!exact && coarse)) {
            locate(result, fine)
            return
        }
        locationResult = result
        locationAction = {
            locationResult = null
            val precise = checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
            val approximate = checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
            if (precise || (!exact && approximate)) locate(result, precise)
            else result.error("permission", "Location permission declined", null)
        }
        requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION), 705)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, permissions, grants)
        if (code == 705) {
            val action = locationAction
            locationAction = null
            action?.invoke()
        }
    }

    @Suppress("MissingPermission", "DEPRECATION")
    private fun locate(result: MethodChannel.Result, fine: Boolean) {
        val manager = getSystemService(LOCATION_SERVICE) as LocationManager
        val providers = if (fine) listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
            else listOf(LocationManager.NETWORK_PROVIDER)
        val provider = providers.firstOrNull { manager.isProviderEnabled(it) }
        if (provider == null) {
            result.error("gps_disabled", "Enable location", null)
            return
        }
        locationResult = result
        val handler = Handler(Looper.getMainLooper())
        var complete = false
        fun finish(location: Location?) {
            if (complete) return
            complete = true
            locationResult = null
            if (location == null) result.error("gps_timeout", "Location unavailable", null)
            else result.success(mapOf("lat" to location.latitude, "lon" to location.longitude,
                "accuracy" to location.accuracy.toDouble()))
        }
        val listener = object : LocationListener {
            override fun onLocationChanged(location: Location) = finish(location)
            override fun onProviderEnabled(provider: String) = Unit
            override fun onProviderDisabled(provider: String) = Unit
            @Deprecated("Compatibility with Android versions before API 30")
            override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) = Unit
        }
        try {
            manager.requestSingleUpdate(provider, listener, Looper.getMainLooper())
            handler.postDelayed({
                manager.removeUpdates(listener)
                val last = manager.getLastKnownLocation(provider)
                finish(last?.takeIf { System.currentTimeMillis() - it.time in 0..30_000 })
            }, 9_000)
        } catch (error: Exception) {
            if (!complete) {
                complete = true
                locationResult = null
                result.error("gps", error.message, null)
            }
        }
    }

    private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    private fun marketCacheFile(name: String): File {
        require(Regex("[A-Za-z0-9_-]{1,100}").matches(name))
        return File(File(filesDir, "market-cache"), "$name.jpg")
    }

    private fun saveAiKey(value: String, preference: String = "credential"): Boolean {
        require(value.isNotBlank())
        val key = keyStore().getKey(keyAlias, null) as? SecretKey
            ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
                init(KeyGenParameterSpec.Builder(keyAlias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build())
                generateKey()
            }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key)
        val encoded = Base64.encodeToString(cipher.iv + cipher.doFinal(value.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
        return aiPrefs.edit().putString(preference, encoded).commit()
    }

    private fun readAiKey(preference: String = "credential"): String? {
        val stored = aiPrefs.getString(preference, null) ?: return null
        val key = keyStore().getKey(keyAlias, null) as? SecretKey ?: error("Credential unavailable")
        val bytes = Base64.decode(stored, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes, 0, 12))
        return cipher.doFinal(bytes, 12, bytes.size - 12).toString(Charsets.UTF_8)
    }

    @Deprecated("Used by the document picker")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (videoFiles.finish(requestCode, resultCode, data)) return
        if (requestCode == 707) {
            val pending = fileResult ?: return
            val action = fileAction
            fileResult = null
            fileAction = null
            val uri = data?.data
            if (resultCode != Activity.RESULT_OK || uri == null || action == null) {
                pending.success(false)
                return
            }
            runDisk(pending) { action(uri); true }
            return
        }
        if (requestCode != 701 && requestCode != 703) return
        val pending = photoResult ?: return
        photoResult = null
        val file = cameraFile
        cameraFile = null
        val uri = if (file != null) Uri.fromFile(file) else data?.data
        if (resultCode != Activity.RESULT_OK) {
            file?.delete()
            pending.success(null)
            return
        }
        Thread {
            try {
                if (requestCode == 703) {
                    val selection = data?.clipData
                    val sources = if (selection == null) listOf(requireNotNull(uri)) else
                        (0 until minOf(5, selection.itemCount)).map { selection.getItemAt(it).uri }
                    val images = sources.map { marketPhoto(it, file) }
                    runOnUiThread { pending.success(images) }
                    return@Thread
                }
                requireNotNull(uri)
                val bytes = if (Build.VERSION.SDK_INT >= 28) {
                    val source = if (file == null) ImageDecoder.createSource(contentResolver, uri) else ImageDecoder.createSource(file)
                    val bitmap = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                        val factor = maxOf(1.0, maxOf(info.size.width, info.size.height) / 1600.0)
                        decoder.setTargetSize(
                            (info.size.width / factor).toInt().coerceAtLeast(1),
                            (info.size.height / factor).toInt().coerceAtLeast(1)
                        )
                        decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    }
                    ByteArrayOutputStream().use { output ->
                        check(bitmap.compress(Bitmap.CompressFormat.JPEG, 90, output))
                        output.toByteArray()
                    }
                } else {
                    require(file != null || contentResolver.getType(uri) in listOf("image/jpeg", "image/png"))
                    val limit = 8 * 1024 * 1024
                    requireNotNull(contentResolver.openInputStream(uri)).use { input ->
                        val output = ByteArrayOutputStream()
                        val buffer = ByteArray(8192)
                        while (true) {
                            val size = input.read(buffer)
                            if (size == -1) break
                            require(output.size() + size <= limit)
                            output.write(buffer, 0, size)
                        }
                        output.toByteArray()
                    }
                }
                runOnUiThread { pending.success(bytes) }
            } catch (error: Exception) {
                runOnUiThread { pending.error("photo", error.message, null) }
            } finally {
                file?.delete()
            }
        }.start()
    }

    private fun marketPhoto(uri: Uri, file: File?): ByteArray {
        val bitmap = if (Build.VERSION.SDK_INT >= 28) {
            val source = if (file == null) ImageDecoder.createSource(contentResolver, uri) else ImageDecoder.createSource(file)
            ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                val scale = maxOf(1.0, maxOf(info.size.width, info.size.height) / 1000.0)
                decoder.setTargetSize(
                    (info.size.width / scale).toInt().coerceAtLeast(1),
                    (info.size.height / scale).toInt().coerceAtLeast(1)
                )
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else {
            val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, options) }
            require(options.outWidth > 0 && options.outHeight > 0)
            options.inJustDecodeBounds = false
            var sample = 1
            while (maxOf(options.outWidth, options.outHeight) / sample > 1000) sample *= 2
            options.inSampleSize = sample
            requireNotNull(contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it, null, options) })
        }
        try {
            for (quality in listOf(84, 68, 52, 36, 20, 10)) {
                val bytes = ByteArrayOutputStream().use {
                    check(bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it))
                    it.toByteArray()
                }
                if (bytes.size <= 204800) return bytes
            }
            error("Image is too large")
        } finally {
            bitmap.recycle()
        }
    }

    private fun allowAlerts(): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 702)
            return false
        }
        return true
    }
}
