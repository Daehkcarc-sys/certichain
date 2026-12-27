package tn.ensi.certichain

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Point d'entrée Android (Chapitre 3 : une Activity et son cycle de vie).
 *
 * L'interface est dessinée par Flutter, mais tout ce qui touche au système passe par ici,
 * via un MethodChannel :
 *  - intents implicites (Chapitre 4) : partage ACTION_SEND, e-mail ACTION_SENDTO, navigateur ACTION_VIEW ;
 *  - intent explicite avec résultat (Chapitre 4) : VerificationHistoryActivity via startActivityForResult ;
 *  - persistance SQLite (Chapitre 5) : HistoryDbHelper (SQLiteOpenHelper + ContentValues).
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val TAG = "CertiChain/Main"
        private const val CHANNEL = "tn.ensi.certichain/native"
        const val REQUEST_HISTORY = 42
    }

    private lateinit var historyDb: HistoryDbHelper

    /** Réponse Flutter mise de côté pendant que l'activité d'historique est ouverte. */
    private var pendingHistoryResult: MethodChannel.Result? = null

    // ---------------------------------------------------------------- cycle de vie (Ch. 3)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        historyDb = HistoryDbHelper(this)
        Log.d(TAG, "onCreate (état restauré : ${savedInstanceState != null})")
    }

    override fun onStart() { super.onStart(); Log.d(TAG, "onStart : l'activité devient visible") }
    override fun onResume() { super.onResume(); Log.d(TAG, "onResume : au premier plan, interactive") }
    override fun onPause() { super.onPause(); Log.d(TAG, "onPause : une autre activité passe devant") }
    override fun onStop() { super.onStop(); Log.d(TAG, "onStop : plus visible") }
    override fun onRestart() { super.onRestart(); Log.d(TAG, "onRestart") }

    override fun onDestroy() {
        Log.d(TAG, "onDestroy : libération des ressources")
        historyDb.close()
        super.onDestroy()
    }

    // ---------------------------------------------------------------- pont Flutter

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareText" -> result.success(shareText(call.argument<String>("text") ?: "", call.argument<String>("subject") ?: "CertiChain"))
            "sendEmail" -> result.success(sendEmail(call.argument<String>("to") ?: "", call.argument<String>("subject") ?: "", call.argument<String>("body") ?: ""))
            "openUrl" -> result.success(openUrl(call.argument<String>("url") ?: ""))
            "logVerification" -> {
                val id = historyDb.insert(
                    student = call.argument<String>("student") ?: "—",
                    title = call.argument<String>("title") ?: "",
                    verdict = call.argument<String>("verdict") ?: "unknown",
                    token = call.argument<String>("token") ?: "",
                    hash = call.argument<String>("hash") ?: "",
                )
                result.success(id != -1L)
            }
            "openHistory" -> openHistory(call.argument<String>("title") ?: getString(R.string.history_title), result)
            "openAbout" -> {
                val intent = Intent(this, AboutActivity::class.java)
                    .putExtra(AboutActivity.EXTRA_SERVER, call.argument<String>("server"))
                result.success(start(intent))
            }
            else -> result.notImplemented()
        }
    }

    // ---------------------------------------------------------------- intents implicites (Ch. 4)

    /** ACTION_SEND : Android propose toutes les applis capables de recevoir du texte. */
    private fun shareText(text: String, subject: String): Boolean {
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, text)
        }
        return start(Intent.createChooser(send, getString(R.string.share_with)))
    }

    /** ACTION_SENDTO + URI mailto: seules les applis de messagerie répondent. */
    private fun sendEmail(to: String, subject: String, body: String): Boolean {
        val mail = Intent(Intent.ACTION_SENDTO).apply {
            data = Uri.parse("mailto:")
            putExtra(Intent.EXTRA_EMAIL, arrayOf(to))
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, body)
        }
        return start(mail)
    }

    /** ACTION_VIEW sur une URL http(s) : ouvre le navigateur par défaut. */
    private fun openUrl(url: String): Boolean {
        if (!url.startsWith("http")) return false
        return start(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }

    private fun start(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        Log.w(TAG, "Aucune application pour ${intent.action}", e)
        false
    }

    // ---------------------------------------------------------------- intent explicite + résultat (Ch. 4)

    private fun openHistory(title: String, result: MethodChannel.Result) {
        pendingHistoryResult?.success(null)
        pendingHistoryResult = result
        // Intent explicite : on nomme la classe de l'activité cible et on lui passe une donnée.
        val intent = Intent(this, VerificationHistoryActivity::class.java).apply {
            putExtra(VerificationHistoryActivity.EXTRA_TITLE, title)
        }
        @Suppress("DEPRECATION") // la méthode vue en cours ; registerForActivityResult est l'alternative moderne
        startActivityForResult(intent, REQUEST_HISTORY)
    }

    @Deprecated("Utilisée pour illustrer startActivityForResult du cours")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_HISTORY) return
        val reply = pendingHistoryResult ?: return
        pendingHistoryResult = null
        if (resultCode == Activity.RESULT_OK && data != null) {
            reply.success(
                mapOf(
                    "token" to (data.getStringExtra(VerificationHistoryActivity.RESULT_TOKEN) ?: ""),
                    "hash" to (data.getStringExtra(VerificationHistoryActivity.RESULT_HASH) ?: ""),
                )
            )
        } else {
            reply.success(null) // RESULT_CANCELED : l'utilisateur est revenu en arrière
        }
    }
}
