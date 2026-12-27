package tn.ensi.certichain

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.widget.Button
import android.widget.TextView
import android.widget.Toast

/**
 * Tâche L2 (Lina) : écran natif "À propos".
 *  - Ch. 2 : layout XML + ressources traduites
 *  - Ch. 3 : cycle de vie journalisé
 *  - Ch. 4 : reçoit un extra (intent explicite), lance deux intents implicites (e-mail, navigateur)
 */
class AboutActivity : Activity() {

    companion object {
        private const val TAG = "CertiChain/About"
        const val EXTRA_SERVER = "server"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_about)
        Log.d(TAG, "onCreate")
        actionBar?.setDisplayHomeAsUpEnabled(true)

        val version = packageManager.getPackageInfo(packageName, 0).versionName ?: "?"
        findViewById<TextView>(R.id.about_version).text = getString(R.string.about_version, version, Build.VERSION.RELEASE)
        findViewById<TextView>(R.id.about_server).text =
            getString(R.string.about_server, intent.getStringExtra(EXTRA_SERVER) ?: "—")

        findViewById<Button>(R.id.btn_contact_team).setOnClickListener {
            val mail = Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")).apply {
                putExtra(Intent.EXTRA_SUBJECT, getString(R.string.about_mail_subject))
            }
            start(mail)
        }
        findViewById<Button>(R.id.btn_course_page).setOnClickListener {
            start(Intent(Intent.ACTION_VIEW, Uri.parse(getString(R.string.about_course_url))))
        }
    }

    override fun onStart() { super.onStart(); Log.d(TAG, "onStart") }
    override fun onResume() { super.onResume(); Log.d(TAG, "onResume") }
    override fun onPause() { super.onPause(); Log.d(TAG, "onPause") }
    override fun onStop() { super.onStop(); Log.d(TAG, "onStop") }
    override fun onRestart() { super.onRestart(); Log.d(TAG, "onRestart") }
    override fun onDestroy() { Log.d(TAG, "onDestroy"); super.onDestroy() }

    override fun onNavigateUp(): Boolean { finish(); return true }

    private fun start(intent: Intent) {
        try {
            startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            Toast.makeText(this, R.string.about_no_app, Toast.LENGTH_SHORT).show()
        }
    }
}
