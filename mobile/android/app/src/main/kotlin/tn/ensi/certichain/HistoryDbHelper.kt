package tn.ensi.certichain

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper

/** Une ligne de l'historique local des vérifications. */
data class HistoryEntry(
    val id: Long,
    val student: String,
    val title: String,
    val verdict: String,
    val token: String,
    val hash: String,
    val checkedAt: Long,
)

/**
 * Base SQLite native (Chapitre 5, partie 2) : chaque vérification faite depuis le téléphone
 * est gardée ici, même hors connexion. Fichier privé de l'application : databases/certichain_history.db
 */
class HistoryDbHelper(context: Context) : SQLiteOpenHelper(context, DB_NAME, null, DB_VERSION) {

    companion object {
        const val DB_NAME = "certichain_history.db"
        const val DB_VERSION = 2
        const val TABLE = "verifications"
        const val COL_ID = "_id"
        const val COL_STUDENT = "student"
        const val COL_TITLE = "title"
        const val COL_VERDICT = "verdict"
        const val COL_TOKEN = "token"
        const val COL_HASH = "hash"
        const val COL_CHECKED_AT = "checked_at"
    }

    /** Appelée une seule fois, quand le fichier de base n'existe pas encore. */
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE $TABLE (
                $COL_ID INTEGER PRIMARY KEY AUTOINCREMENT,
                $COL_STUDENT TEXT NOT NULL,
                $COL_TITLE TEXT,
                $COL_VERDICT TEXT NOT NULL,
                $COL_TOKEN TEXT,
                $COL_HASH TEXT,
                $COL_CHECKED_AT INTEGER NOT NULL
            )
            """.trimIndent()
        )
    }

    /** Appelée quand DB_VERSION augmente : ici la v2 a ajouté la colonne du titre. */
    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) db.execSQL("ALTER TABLE $TABLE ADD COLUMN $COL_TITLE TEXT")
    }

    /** INSERT avec ContentValues ; renvoie l'id de la ligne ou -1. */
    fun insert(student: String, title: String, verdict: String, token: String, hash: String): Long {
        val values = ContentValues().apply {
            put(COL_STUDENT, student)
            put(COL_TITLE, title)
            put(COL_VERDICT, verdict)
            put(COL_TOKEN, token)
            put(COL_HASH, hash)
            put(COL_CHECKED_AT, System.currentTimeMillis())
        }
        return writableDatabase.insert(TABLE, null, values)
    }

    /** SELECT … ORDER BY date DESC, lu ligne par ligne avec un Cursor. */
    fun all(limit: Int = 100): List<HistoryEntry> {
        val out = mutableListOf<HistoryEntry>()
        readableDatabase.query(
            TABLE, null, null, null, null, null, "$COL_CHECKED_AT DESC", limit.toString()
        ).use { c ->
            while (c.moveToNext()) {
                out += HistoryEntry(
                    id = c.getLong(c.getColumnIndexOrThrow(COL_ID)),
                    student = c.getString(c.getColumnIndexOrThrow(COL_STUDENT)),
                    title = c.getString(c.getColumnIndexOrThrow(COL_TITLE)) ?: "",
                    verdict = c.getString(c.getColumnIndexOrThrow(COL_VERDICT)),
                    token = c.getString(c.getColumnIndexOrThrow(COL_TOKEN)) ?: "",
                    hash = c.getString(c.getColumnIndexOrThrow(COL_HASH)) ?: "",
                    checkedAt = c.getLong(c.getColumnIndexOrThrow(COL_CHECKED_AT)),
                )
            }
        }
        return out
    }

    /** UPDATE : renomme l'étudiant d'une ligne (montré dans l'appui long). */
    fun rename(id: Long, student: String): Int {
        val values = ContentValues().apply { put(COL_STUDENT, student) }
        return writableDatabase.update(TABLE, values, "$COL_ID = ?", arrayOf(id.toString()))
    }

    /** DELETE d'une ligne, ou de toute la table si id == null. */
    fun delete(id: Long? = null): Int =
        if (id == null) writableDatabase.delete(TABLE, null, null)
        else writableDatabase.delete(TABLE, "$COL_ID = ?", arrayOf(id.toString()))
}
