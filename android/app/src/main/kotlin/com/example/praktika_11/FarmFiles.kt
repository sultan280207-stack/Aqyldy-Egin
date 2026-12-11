package com.example.praktika_11

import android.content.Context
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.util.UUID
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

object FarmFiles {
    private val entries = setOf("farm", "farm_features", "settings", "weather")
    private val photoName = Regex("photo-[0-9]+\\.(jpg|png)")

    fun export(context: Context, uri: Uri, kind: String, csv: String?) {
        val stream = requireNotNull(context.contentResolver.openOutputStream(uri, "wt"))
        if (kind == "csv") {
            stream.bufferedWriter(Charsets.UTF_8).use { it.write(requireNotNull(csv)) }
            return
        }
        require(kind == "backup")
        val docs = FarmDatabase(context).use { db ->
            entries.mapNotNull { name -> db.read(name)?.let { name to JSONObject(it) } }.toMap()
        }
        ZipOutputStream(stream.buffered()).use { zip ->
            val manifest = JSONObject().put("version", 1).put("documents", JSONObject(docs))
            zip.putNextEntry(ZipEntry("manifest.json"))
            zip.write(manifest.toString().toByteArray(Charsets.UTF_8))
            zip.closeEntry()
            val directory = File(context.filesDir, "photos")
            val names = mutableSetOf<String>()
            docs.values.forEach { doc -> photos(doc) { path -> File(path).name.also { names.add(it) }; path } }
            names.filter { photoName.matches(it) }.forEach { name ->
                val photo = File(directory, name)
                if (photo.isFile) {
                    zip.putNextEntry(ZipEntry("photos/$name"))
                    photo.inputStream().use { it.copyTo(zip) }
                    zip.closeEntry()
                }
            }
        }
    }

    fun restore(context: Context, uri: Uri) {
        val temporary = File(context.cacheDir, "restore-${UUID.randomUUID()}").apply { mkdirs() }
        val created = mutableListOf<File>()
        var committed = false
        try {
            var manifest: JSONObject? = null
            var total = 0L
            ZipInputStream(requireNotNull(context.contentResolver.openInputStream(uri)).buffered()).use { zip ->
                while (true) {
                    val entry = zip.nextEntry ?: break
                    when {
                        entry.name == "manifest.json" -> {
                            require(manifest == null)
                            manifest = JSONObject(readLimited(zip, 32L * 1024 * 1024))
                        }
                        entry.name.startsWith("photos/") && !entry.isDirectory -> {
                            val name = entry.name.removePrefix("photos/")
                            require(photoName.matches(name))
                            val file = File(temporary, name)
                            require(!file.exists())
                            file.outputStream().use { output ->
                                val buffer = ByteArray(8192)
                                var size = 0
                                while (true) {
                                    val read = zip.read(buffer)
                                    if (read < 0) break
                                    size += read
                                    total += read
                                    require(size <= 8 * 1024 * 1024 && total <= 512L * 1024 * 1024)
                                    output.write(buffer, 0, read)
                                }
                            }
                        }
                        else -> error("Unexpected entry")
                    }
                    zip.closeEntry()
                }
            }
            val parsed = requireNotNull(manifest)
            require(parsed.getInt("version") == 1)
            val documents = parsed.getJSONObject("documents")
            require(documents.keys().asSequence().all { it in entries })
            val photos = File(context.filesDir, "photos").apply { mkdirs() }
            val restored = mutableMapOf<String, String>()
            val remapped = mutableMapOf<String, String>()
            for (name in entries) {
                val doc = documents.optJSONObject(name) ?: continue
                photos(doc) { original ->
                    val fileName = File(original).name
                    val from = File(temporary, fileName)
                    if (!photoName.matches(fileName) || !from.isFile) return@photos null
                    remapped.getOrPut(fileName) {
                        val suffix = if (fileName.endsWith(".png")) ".png" else ".jpg"
                        val destination = File.createTempFile("photo-", suffix, photos)
                        created.add(destination)
                        from.copyTo(destination, overwrite = true)
                        destination.absolutePath
                    }
                }
                restored[name] = doc.toString()
            }
            FarmDatabase(context).use { db ->
                val sql = db.writableDatabase
                sql.beginTransaction()
                try {
                    for (name in entries) {
                        val value = restored[name]
                        if (value != null) check(db.write(name, value))
                        else sql.delete("records", "name = ?", arrayOf(name))
                    }
                    sql.setTransactionSuccessful()
                } finally {
                    sql.endTransaction()
                }
            }
            committed = true
        } finally {
            if (!committed) created.forEach { it.delete() }
            temporary.deleteRecursively()
        }
    }

    private fun photos(value: Any?, transform: (String) -> String?) {
        when (value) {
            is JSONObject -> value.keys().asSequence().toList().forEach { key ->
                val child = value.opt(key)
                if (key == "photos" && child is JSONArray) {
                    val replacements = (0 until child.length()).mapNotNull { i ->
                        (child.opt(i) as? String)?.let(transform)
                    }
                    value.put(key, JSONArray(replacements))
                } else photos(child, transform)
            }
            is JSONArray -> for (index in 0 until value.length()) photos(value.opt(index), transform)
        }
    }

    private fun readLimited(stream: InputStream, limit: Long): String {
        val output = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(8192)
        while (true) {
            val read = stream.read(buffer)
            if (read < 0) break
            require(output.size().toLong() + read <= limit)
            output.write(buffer, 0, read)
        }
        return output.toString("UTF-8")
    }
}
