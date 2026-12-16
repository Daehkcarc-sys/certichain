package tn.ensi.certichain

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.text.format.DateFormat
import android.util.Log
import android.view.MenuItem
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.ListView
import android.widget.TextView
import android.widget.Toast
import java.util.Date

/**
 * Écran 100 % natif (vues XML, pas de Flutter) ouvert par un intent explicite depuis MainActivity.
 *
 *  - Ch. 2 : layout XML, ListView + ArrayAdapter, ressources string/couleur traduites (values / values-en)
 *  - Ch. 3 : cycle de vie journalisé + onSaveInstanceState / onRestoreInstanceState
 *  - Ch. 4 : lit l'extra "title", renvoie le jeton choisi avec setResult(RESULT_OK, data) puis finish()
 *  - Ch. 5 : SQLite (HistoryDbHelper), SharedPreferences (compteur d'ouvertures),
 *            fichier interne (export texte avec openFileOutput en MODE_PRIVATE)
 */
class VerificationHistoryActivity : Activity() {

    companion object {
        private const val TAG = "CertiChain/History"
        const val EXTRA_TITLE = "title"
        const val RESULT_TOKEN = "token"
        const val RESULT_HASH = "hash"
        private const val STATE_POSITION = "first_visible"
        private const val PREFS = "certichain_native"
        private const val KEY_OPENED = "history_opened_count"
        const val EXPORT_FILE = "historique_verifications.txt"
    }

    private lateinit var db: HistoryDbHelper
    private lateinit var list: ListView
    private lateinit var empty: TextView
    private lateinit var counter: TextView
    private var entries: List<HistoryEntry> = emptyList()
    private var restoredPosition = 0

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_history)
        Log.d(TAG, "onCreate")

        // Donnée reçue de l'activité appelante (putExtra côté MainActivity)
        title = intent.getStringExtra(EXTRA_TITLE) ?: getString(R.string.history_title)
        actionBar?.setDisplayHomeAsUpEnabled(true)

        db = HistoryDbHelper(this)
        list = findViewById<ListView>(R.id.history_list)
        empty = findViewById<TextView>(R.id.history_empty)
        counter = findViewById<TextView>(R.id.history_counter)
        list.emptyView = empty

        // SharedPreferences : petite donnée clé/valeur qui survit au redémarrage
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val opened = prefs.getInt(KEY_OPENED, 0) + 1
        prefs.edit().putInt(KEY_OPENED, opened).apply()
        counter.text = getString(R.string.history_opened, opened)

        restoredPosition = savedInstanceState?.getInt(STATE_POSITION, 0) ?: 0

        list.setOnItemClickListener { _, _, position, _ -> returnEntry(entries[position]) }
        list.setOnItemLongClickListener { _, _, position, _ -> confirmDelete(entries[position]); true }
        findViewById<Button>(R.id.btn_export).setOnClickListener { exportToInternalFile() }
        findViewById<Button>(R.id.btn_clear).setOnClickListener { confirmClear() }
    }

    override fun onStart() { super.onStart(); Log.d(TAG, "onStart") }

    override fun onResume() {
        super.onResume()
        Log.d(TAG, "onResume : rechargement depuis SQLite")
        reload()
    }

    override fun onPause() { super.onPause(); Log.d(TAG, "onPause") }
    override fun onStop() { super.onStop(); Log.d(TAG, "onStop") }

    override fun onDestroy() {
        Log.d(TAG, "onDestroy")
        db.close()
        super.onDestroy()
    }

    /** Sauvegarde de l'état de l'interface (rotation de l'écran par exemple). */
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(STATE_POSITION, list.firstVisiblePosition)
    }

    override fun onRestoreInstanceState(savedInstanceState: Bundle) {
        super.onRestoreInstanceState(savedInstanceState)
        restoredPosition = savedInstanceState.getInt(STATE_POSITION, 0)
    }

    override fun onOptionsItemSelected(item: MenuItem): Boolean {
        if (item.itemId == android.R.id.home) {
            setResult(RESULT_CANCELED)
            finish()
            return true
        }
        return super.onOptionsItemSelected(item)
    }

    private fun reload() {
        entries = db.all()
        list.adapter = HistoryAdapter(this, entries)
        if (restoredPosition in entries.indices) list.setSelection(restoredPosition)
    }

    /** Renvoie la ligne choisie à MainActivity, qui la transmet à Flutter. */
    private fun returnEntry(e: HistoryEntry) {
        val data = Intent().apply {
            putExtra(RESULT_TOKEN, e.token)
            putExtra(RESULT_HASH, e.hash)
        }
        setResult(RESULT_OK, data)
        finish()
    }

    private fun confirmDelete(e: HistoryEntry) {
        AlertDialog.Builder(this)
            .setTitle(R.string.history_delete_one)
            .setMessage(e.student)
            .setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(android.R.string.ok) { _, _ -> db.delete(e.id); reload() }
            .show()
    }

    private fun confirmClear() {
        if (entries.isEmpty()) return
        AlertDialog.Builder(this)
            .setTitle(R.string.history_clear)
            .setMessage(R.string.history_clear_confirm)
            .setNegativeButton(android.R.string.cancel, null)
            .setPositiveButton(android.R.string.ok) { _, _ -> db.delete(); reload() }
            .show()
    }

    /** Stockage interne : files/historique_verifications.txt, lisible seulement par l'application. */
    private fun exportToInternalFile() {
        val text = buildString {
            appendLine("CertiChain - ${getString(R.string.history_title)}")
            entries.forEach { e ->
                appendLine("${DateFormat.format("yyyy-MM-dd HH:mm", Date(e.checkedAt))}\t${e.verdict}\t${e.student}\t${e.hash}")
            }
        }
        openFileOutput(EXPORT_FILE, Context.MODE_PRIVATE).use { it.write(text.toByteArray()) }
        val size = openFileInput(EXPORT_FILE).use { it.readBytes().size } // relecture pour vérifier
        Toast.makeText(this, getString(R.string.history_exported, "${filesDir.name}/$EXPORT_FILE", size), Toast.LENGTH_LONG).show()
    }

    /** ArrayAdapter qui remplit res/layout/item_history.xml pour chaque ligne. */
    private class HistoryAdapter(context: Context, items: List<HistoryEntry>) :
        ArrayAdapter<HistoryEntry>(context, R.layout.item_history, items) {

        override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
            val view = convertView ?: View.inflate(context, R.layout.item_history, null)
            val e = getItem(position)!!
            view.findViewById<TextView>(R.id.item_student).text = e.student
            view.findViewById<TextView>(R.id.item_title).text = e.title
            view.findViewById<TextView>(R.id.item_date).text = DateFormat.format("dd/MM/yyyy HH:mm", Date(e.checkedAt))
            val badge = view.findViewById<TextView>(R.id.item_verdict)
            val (label, color) = when (e.verdict) {
                "authentic" -> R.string.verdict_authentic to R.color.mint
                "revoked" -> R.string.verdict_revoked to R.color.crimson
                "tampered" -> R.string.verdict_tampered to R.color.crimson
                "issuer_suspended" -> R.string.verdict_suspended to R.color.amber
                else -> R.string.verdict_not_found to R.color.slate
            }
            badge.setText(label)
            badge.setTextColor(context.getColor(color))
            return view
        }
    }
}
