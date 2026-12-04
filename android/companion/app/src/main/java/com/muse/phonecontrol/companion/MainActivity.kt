package com.muse.phonecontrol.companion

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.EditText
import android.widget.TextView
import android.widget.Toast
import androidx.core.content.ContextCompat

/**
 * Setup guide only: overlay-permission status + grant shortcut,
 * agent-token entry, and a button to start the overlay service.
 * This activity renders nothing during a task and executes nothing.
 */
class MainActivity : Activity() {

    private lateinit var permissionStatus: TextView
    private lateinit var tokenInput: EditText

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        permissionStatus = findViewById(R.id.permission_status)
        tokenInput = findViewById(R.id.token_input)
        tokenInput.setText(TokenStore.get(this))

        findViewById<Button>(R.id.btn_grant_overlay).setOnClickListener {
            // Standard system page for the draw-overlays grant.
            val intent = Intent(
                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                Uri.parse("package:$packageName")
            )
            startActivity(intent)
        }

        findViewById<Button>(R.id.btn_save_token).setOnClickListener {
            TokenStore.set(this, tokenInput.text.toString())
            Toast.makeText(this, R.string.token_saved, Toast.LENGTH_SHORT).show()
        }

        findViewById<Button>(R.id.btn_start_overlay).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, R.string.need_overlay_permission, Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            val intent = Intent(this, OverlayService::class.java)
            ContextCompat.startForegroundService(this, intent)
            Toast.makeText(this, R.string.overlay_started, Toast.LENGTH_SHORT).show()
        }
    }

    override fun onResume() {
        super.onResume()
        val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
        permissionStatus.text = getString(
            if (granted) R.string.permission_granted else R.string.permission_not_granted
        )
    }
}
