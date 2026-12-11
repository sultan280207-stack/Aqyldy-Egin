package com.example.praktika_11

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

class FarmDatabase(context: Context) : SQLiteOpenHelper(context, "aqyldy.db", null, 1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE records (name TEXT PRIMARY KEY, data TEXT NOT NULL)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) = Unit

    fun read(name: String): String? {
        val db = readableDatabase
        val length = db.rawQuery("SELECT length(data) FROM records WHERE name = ?", arrayOf(name))
            .use { if (it.moveToFirst()) it.getInt(0) else return null }
        val chunkSize = 128_000
        return buildString {
            for (offset in 1..length step chunkSize) {
                db.rawQuery(
                    "SELECT substr(data, ?, ?) FROM records WHERE name = ?",
                    arrayOf(offset.toString(), chunkSize.toString(), name)
                ).use { if (it.moveToFirst()) append(it.getString(0)) }
            }
        }
    }

    fun write(name: String, value: String): Boolean {
        val row = ContentValues().apply {
            put("name", name)
            put("data", value)
        }
        return writableDatabase.insertWithOnConflict("records", null, row, SQLiteDatabase.CONFLICT_REPLACE) != -1L
    }
}
