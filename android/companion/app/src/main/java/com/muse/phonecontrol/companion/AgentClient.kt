package com.muse.phonecontrol.companion

import android.content.Context
import android.os.Handler
import android.os.Looper
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/**
 * Token storage. The agent token lives only in this app's private
 * SharedPreferences. It is never logged and never sent anywhere except
 * 127.0.0.1:18080 as a Bearer header.
 */
object TokenStore {
    private const val PREFS = "companion_prefs"
    private const val KEY_TOKEN = "agent_token"

    fun get(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_TOKEN, "")
            ?.trim()
            .orEmpty()

    fun set(context: Context, token: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_TOKEN, token.trim())
            .apply()
    }
}

/** One entry of `recent_steps` in the agent state. */
data class RecentStep(val text: String, val result: String)

/** Parsed copy of GET /state. Mirrors docs/OVERLAY.md's state schema. */
data class AgentState(
    val state: String,
    val needUserType: String?,
    val taskTitle: String,
    val targetApp: String,
    val actionText: String,
    val step: Int,
    val totalSteps: Int,
    val startedAtSec: Long,
    val pauseReason: String?,
    val recentSteps: List<RecentStep>
) {
    companion object {
        fun fromJson(json: JSONObject): AgentState {
            val steps = mutableListOf<RecentStep>()
            val arr = json.optJSONArray("recent_steps")
            if (arr != null) {
                // Agent keeps at most the last 5; cap defensively anyway.
                val from = maxOf(0, arr.length() - 5)
                for (i in from until arr.length()) {
                    val item = arr.optJSONObject(i) ?: continue
                    steps.add(
                        RecentStep(
                            text = item.optString("text", ""),
                            result = item.optString("result", "")
                        )
                    )
                }
            }
            return AgentState(
                state = json.optString("state", "IDLE"),
                needUserType = json.optString("need_user_type").takeIf { it.isNotEmpty() && it != "null" },
                taskTitle = json.optString("task_title", ""),
                targetApp = json.optString("target_app", ""),
                actionText = json.optString("action_text", ""),
                step = json.optInt("step", 0),
                totalSteps = json.optInt("total_steps", 0),
                startedAtSec = json.optLong("started_at", 0L),
                pauseReason = json.optString("pause_reason").takeIf { it.isNotEmpty() && it != "null" },
                recentSteps = steps
            )
        }
    }
}

/**
 * Minimal HTTP client for the on-device agent at 127.0.0.1:18080.
 *
 * Display + callbacks only: this class can read state and send the
 * pause / resume / stop control signals defined in docs/OVERLAY.md.
 * It contains no task-execution logic of any kind.
 *
 * All calls run on a single background thread; results are delivered
 * on the main thread. Nothing here ever blocks the UI thread.
 */
class AgentClient {

    private val executor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "agent-client").apply { isDaemon = true }
    }
    private val mainHandler = Handler(Looper.getMainLooper())

    fun getState(token: String, callback: (AgentState?) -> Unit) {
        executor.execute {
            val result = runCatching {
                val conn = open("GET", "/state", token)
                try {
                    if (conn.responseCode !in 200..299) null
                    else AgentState.fromJson(JSONObject(conn.inputStream.bufferedReader().readText()))
                } finally {
                    conn.disconnect()
                }
            }.getOrNull()
            mainHandler.post { callback(result) }
        }
    }

    /**
     * POST a control signal. Pass token = null only for /pause, the single
     * loopback endpoint the agent accepts without authentication
     * (emergency stop outranks auth, see docs/OVERLAY.md).
     */
    fun post(path: String, token: String?, callback: ((Boolean) -> Unit)? = null) {
        executor.execute {
            val ok = runCatching {
                val conn = open("POST", path, token)
                try {
                    conn.outputStream.use { it.write(ByteArray(0)) }
                    conn.responseCode in 200..299
                } finally {
                    conn.disconnect()
                }
            }.getOrDefault(false)
            if (callback != null) mainHandler.post { callback(ok) }
        }
    }

    private fun open(method: String, path: String, token: String?): HttpURLConnection {
        val conn = URL("$BASE_URL$path").openConnection() as HttpURLConnection
        conn.requestMethod = method
        conn.connectTimeout = TIMEOUT_MS
        conn.readTimeout = TIMEOUT_MS
        conn.setRequestProperty("Content-Type", "application/json")
        if (!token.isNullOrEmpty()) {
            conn.setRequestProperty("Authorization", "Bearer $token")
        }
        if (method == "POST") conn.doOutput = true
        return conn
    }

    companion object {
        const val BASE_URL = "http://127.0.0.1:18080"
        private const val TIMEOUT_MS = 1500
    }
}
