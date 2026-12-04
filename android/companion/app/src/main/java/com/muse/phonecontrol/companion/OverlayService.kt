package com.muse.phonecontrol.companion

import android.animation.ArgbEvaluator
import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.app.NotificationCompat
import kotlin.math.abs

/**
 * Foreground service that draws the floating capsule.
 *
 * Display + callbacks only. It polls the on-device agent's GET /state
 * every 500 ms and renders the result; its only outputs are the three
 * control signals /pause, /resume and /stop. It holds no task-execution
 * capability of its own (see docs/OVERLAY.md).
 */
class OverlayService : Service() {

    private lateinit var windowManager: WindowManager
    private val client = AgentClient()
    private val handler = Handler(Looper.getMainLooper())

    private lateinit var capsuleView: View
    private lateinit var capsuleParams: WindowManager.LayoutParams
    private lateinit var capsuleLine1: TextView
    private lateinit var capsuleLine2: TextView
    private lateinit var capsuleDot: View

    private lateinit var panelView: View
    private lateinit var panelParams: WindowManager.LayoutParams

    private lateinit var needUserView: View
    private lateinit var needUserParams: WindowManager.LayoutParams
    private lateinit var needTitle: TextView
    private lateinit var needBody: TextView
    private lateinit var needPrimary: Button

    // Visual state for smooth transitions (see README "设计说明"):
    // the pill background is a single GradientDrawable whose color is
    // cross-faded between state colors, never swapped abruptly.
    private lateinit var pillDrawable: GradientDrawable
    private var currentPillColor: Int? = null
    private var pillColorAnimator: ValueAnimator? = null
    private var pulseAnimator: ValueAnimator? = null
    private var capsuleHiding = false

    private var lastState: AgentState? = null
    private var pollInFlight = false
    private var consecutiveFailures = 0
    private var doneFirstSeenMs: Long = 0L
    private var wasNeedUser = false
    private var needCardDismissed = false
    private var errorDismissed = false
    private var panelHintOverride: String? = null

    // ------------------------------------------------------------------
    // Lifecycle
    // ------------------------------------------------------------------

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        startForeground(NOTIFICATION_ID, buildNotification())
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        if (!Settings.canDrawOverlays(this)) {
            // No overlay permission: stay as a foreground service only.
            // MainActivity is responsible for guiding the user to grant it.
            return
        }
        inflateCapsule()
        inflatePanel()
        inflateNeedUserCard()
        handler.post(pollRunnable)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int =
        START_STICKY

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        pillColorAnimator?.cancel()
        pulseAnimator?.cancel()
        if (::capsuleView.isInitialized) runCatching { windowManager.removeView(capsuleView) }
        if (::panelView.isInitialized) runCatching { windowManager.removeView(panelView) }
        if (::needUserView.isInitialized) runCatching { windowManager.removeView(needUserView) }
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        val channelId = "muse_overlay"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java)
            manager.createNotificationChannel(
                NotificationChannel(channelId, "Muse 手机操控状态", NotificationManager.IMPORTANCE_LOW)
            )
        }
        return NotificationCompat.Builder(this, channelId)
            .setContentTitle("Muse 手机操控状态")
            .setContentText("悬浮胶囊运行中")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .build()
    }

    // ------------------------------------------------------------------
    // View inflation
    // ------------------------------------------------------------------

    private fun overlayParams(width: Int, gravity: Int, y: Int): WindowManager.LayoutParams {
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        return WindowManager.LayoutParams(
            width,
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            this.gravity = gravity
            this.y = y
            x = 0
        }
    }

    private fun inflateCapsule() {
        capsuleView = LayoutInflater.from(this).inflate(R.layout.overlay_capsule, null)
        capsuleLine1 = capsuleView.findViewById(R.id.capsule_line1)
        capsuleLine2 = capsuleView.findViewById(R.id.capsule_line2)
        capsuleDot = capsuleView.findViewById(R.id.capsule_dot)
        // Full-pill "frosted glass" look: WindowManager overlays cannot do a
        // real backdrop blur, so it is approximated with a dark translucent
        // fill (state-tinted, animated in showCapsule) plus a 1dp
        // translucent-white stroke. Corner radius = half the 48dp height.
        pillDrawable = GradientDrawable().apply {
            cornerRadius = dp(24).toFloat()
            setStroke(dp(1), STROKE_GLASS)
            setColor(GLASS_DARK)
        }
        capsuleView.findViewById<LinearLayout>(R.id.capsule_root).background = pillDrawable
        capsuleParams = overlayParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.END,
            dp(160) // right edge, upper-middle area
        )
        capsuleView.visibility = View.GONE
        windowManager.addView(capsuleView, capsuleParams)
        attachDragAndTap(capsuleView)
    }

    private fun inflatePanel() {
        panelView = LayoutInflater.from(this).inflate(R.layout.overlay_panel, null)
        panelParams = overlayParams(dp(300), Gravity.TOP or Gravity.END, dp(216))
        panelView.visibility = View.GONE
        windowManager.addView(panelView, panelParams)

        panelView.findViewById<Button>(R.id.btn_resume).setOnClickListener {
            val token = TokenStore.get(this)
            if (token.isEmpty()) {
                setPanelHint(getString(R.string.hint_no_token_resume))
            } else {
                client.post("/resume", token)
            }
        }
        panelView.findViewById<Button>(R.id.btn_stop).setOnClickListener {
            stopTask()
            hidePanel()
        }
        panelView.findViewById<Button>(R.id.btn_collapse).setOnClickListener { hidePanel() }
    }

    private fun inflateNeedUserCard() {
        needUserView = LayoutInflater.from(this).inflate(R.layout.overlay_need_user, null)
        needTitle = needUserView.findViewById(R.id.need_title)
        needBody = needUserView.findViewById(R.id.need_body)
        needPrimary = needUserView.findViewById(R.id.btn_need_primary)
        needUserParams = overlayParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
            0
        )
        needUserView.visibility = View.GONE
        windowManager.addView(needUserView, needUserParams)
        needUserView.findViewById<Button>(R.id.btn_need_cancel).setOnClickListener {
            stopTask()
            hideNeedUserCard()
        }
    }

    // ------------------------------------------------------------------
    // Polling (500 ms, off the main thread via AgentClient)
    // ------------------------------------------------------------------

    private val pollRunnable = object : Runnable {
        override fun run() {
            pollOnce()
            handler.postDelayed(this, POLL_INTERVAL_MS)
        }
    }

    private fun pollOnce() {
        if (pollInFlight || !::capsuleView.isInitialized) return
        val token = TokenStore.get(this)
        if (token.isEmpty()) {
            renderNoToken()
            return
        }
        pollInFlight = true
        client.getState(token) { state ->
            pollInFlight = false
            if (state == null) {
                consecutiveFailures++
                if (consecutiveFailures >= 3) renderAgentUnreachable()
            } else {
                consecutiveFailures = 0
                render(state)
            }
        }
    }

    // ------------------------------------------------------------------
    // Rendering
    // ------------------------------------------------------------------

    private fun render(state: AgentState) {
        lastState = state
        if (state.state != "ERROR") errorDismissed = false
        if (state.state != "NEED_USER") {
            wasNeedUser = false
            needCardDismissed = false
            if (::needUserView.isInitialized) animateViewOut(needUserView, 24)
        }
        if (state.state != "DONE") doneFirstSeenMs = 0L

        when (state.state) {
            "IDLE" -> {
                hideCapsule()
                hidePanel()
            }
            "OPERATING" -> {
                showCapsule(color = COLOR_OPERATING, pulseDot = true)
                val line1 = listOf(state.targetApp, state.actionText)
                    .filter { it.isNotEmpty() }.joinToString(" · ")
                    .ifEmpty { getString(R.string.state_operating) }
                capsuleLine1.text = line1
                capsuleLine2.text = progressText(state)
                capsuleLine2.visibility = View.VISIBLE
            }
            "PAUSED" -> {
                showCapsule(color = COLOR_PAUSED, pulseDot = false)
                capsuleLine1.text = if (state.pauseReason == "user_touch" || state.pauseReason == "fg_change") {
                    getString(R.string.paused_user_touch)
                } else {
                    getString(R.string.state_paused)
                }
                capsuleLine2.visibility = View.GONE
                if (panelView.visibility == View.VISIBLE) fillPanel(state)
            }
            "NEED_USER" -> {
                showCapsule(color = COLOR_NEED_USER, pulseDot = true)
                capsuleLine1.text = state.actionText.ifEmpty { getString(R.string.state_need_user) }
                capsuleLine2.visibility = View.GONE
                if (!wasNeedUser) {
                    wasNeedUser = true
                    vibrateOnce()
                }
                if (!needCardDismissed) showNeedUserCard(state)
            }
            "DONE" -> {
                if (doneFirstSeenMs == 0L) doneFirstSeenMs = System.currentTimeMillis()
                if (System.currentTimeMillis() - doneFirstSeenMs >= DONE_VISIBLE_MS) {
                    hideCapsule()
                } else {
                    showCapsule(color = COLOR_DONE, pulseDot = false)
                    capsuleLine1.text = getString(R.string.state_done)
                    capsuleLine2.visibility = View.GONE
                }
                hidePanel()
            }
            "ERROR" -> {
                if (!errorDismissed) {
                    showCapsule(color = COLOR_ERROR, pulseDot = false)
                    capsuleLine1.text = getString(R.string.state_error)
                    capsuleLine2.visibility = View.GONE
                }
            }
            else -> hideCapsule()
        }
    }

    private fun renderNoToken() {
        showCapsule(color = COLOR_NEUTRAL, pulseDot = false)
        capsuleLine1.text = getString(R.string.state_no_token)
        capsuleLine2.visibility = View.GONE
    }

    private fun renderAgentUnreachable() {
        showCapsule(color = COLOR_ERROR, pulseDot = false)
        capsuleLine1.text = getString(R.string.state_agent_unreachable)
        capsuleLine2.visibility = View.GONE
    }

    /**
     * Show (or re-tint) the capsule.
     *
     * Visual hierarchy (li's standard): squinting, only one focal point
     * survives — the state dot + the bold primary line. The secondary
     * line (steps / elapsed) is small and light-gray in the layout.
     * The only icon is the state dot; nothing else is drawn.
     *
     * Transitions are animated, never jump cuts: the pill's glass tint
     * cross-fades to the new state color over 250 ms, and a capsule that
     * appears fades/slides in over 220 ms.
     */
    private fun showCapsule(color: Int, pulseDot: Boolean) {
        val wasHidden = capsuleView.visibility != View.VISIBLE
        capsuleHiding = false
        capsuleView.visibility = View.VISIBLE
        if (wasHidden) {
            capsuleView.alpha = 0f
            capsuleView.translationX = dp(16).toFloat()
            capsuleView.animate().alpha(1f).translationX(0f)
                .setDuration(ANIM_IN_MS).start()
        }
        // Dot carries the pure state color; the pill itself is the same
        // hue mixed into dark glass, so state changes read as a tint
        // shift, not a full-bleed color swap.
        capsuleDot.background = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(color)
        }
        animatePillColor(glassTint(color))
        if (pulseDot) startPulse() else stopPulse()
    }

    /** State color blended into the dark glass base (alpha kept high for legibility). */
    private fun glassTint(stateColor: Int): Int {
        fun blend(state: Int, dark: Int) = (state * 0.55f + dark * 0.45f).toInt()
        return Color.argb(
            0xE6,
            blend(Color.red(stateColor), Color.red(GLASS_DARK)),
            blend(Color.green(stateColor), Color.green(GLASS_DARK)),
            blend(Color.blue(stateColor), Color.blue(GLASS_DARK))
        )
    }

    private fun animatePillColor(target: Int) {
        val from = currentPillColor
        currentPillColor = target
        if (from == null || from == target) {
            pillDrawable.setColor(target)
            return
        }
        pillColorAnimator?.cancel()
        pillColorAnimator = ValueAnimator.ofObject(ArgbEvaluator(), from, target).apply {
            duration = ANIM_COLOR_MS
            addUpdateListener { pillDrawable.setColor(it.animatedValue as Int) }
            start()
        }
    }

    /** Breathing pulse on the state dot: alpha + scale, ~0.9 s cycle. */
    private fun startPulse() {
        if (pulseAnimator?.isRunning == true) return
        pulseAnimator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 900
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            addUpdateListener {
                val t = it.animatedValue as Float
                capsuleDot.alpha = 1f - 0.45f * t
                val scale = 1f + 0.3f * t
                capsuleDot.scaleX = scale
                capsuleDot.scaleY = scale
            }
            start()
        }
    }

    private fun stopPulse() {
        pulseAnimator?.cancel()
        pulseAnimator = null
        capsuleDot.alpha = 1f
        capsuleDot.scaleX = 1f
        capsuleDot.scaleY = 1f
    }

    /** Fade/slide the capsule out (used for IDLE and the DONE timeout). */
    private fun hideCapsule() {
        if (!::capsuleView.isInitialized) return
        if (capsuleView.visibility != View.VISIBLE || capsuleHiding) return
        capsuleHiding = true
        stopPulse()
        capsuleView.animate().alpha(0f).translationX(dp(16).toFloat())
            .setDuration(ANIM_OUT_MS)
            .withEndAction {
                capsuleView.visibility = View.GONE
                capsuleView.alpha = 1f
                capsuleView.translationX = 0f
                capsuleHiding = false
            }
            .start()
    }

    /** Slide/fade helper for the panel and the NEED_USER bottom card. */
    private fun animateViewIn(view: View, fromTranslationYDp: Int) {
        if (view.visibility == View.VISIBLE) return
        view.visibility = View.VISIBLE
        view.alpha = 0f
        view.translationY = dp(fromTranslationYDp).toFloat()
        view.animate().alpha(1f).translationY(0f).setDuration(ANIM_IN_MS + 30).start()
    }

    private fun animateViewOut(view: View, toTranslationYDp: Int) {
        if (view.visibility != View.VISIBLE) return
        view.animate().alpha(0f).translationY(dp(toTranslationYDp).toFloat())
            .setDuration(ANIM_OUT_MS)
            .withEndAction {
                view.visibility = View.GONE
                view.alpha = 1f
                view.translationY = 0f
            }
            .start()
    }

    private fun progressText(state: AgentState): String {
        val elapsed = formatElapsed(state.startedAtSec)
        return if (state.totalSteps > 0) {
            "${state.step}/${state.totalSteps} 步 · $elapsed"
        } else {
            "已 ${state.step} 步 · $elapsed"
        }
    }

    private fun formatElapsed(startedAtSec: Long): String {
        if (startedAtSec <= 0) return "0:00"
        val totalSec = maxOf(0L, System.currentTimeMillis() / 1000 - startedAtSec)
        val minutes = totalSec / 60
        val seconds = totalSec % 60
        return "%d:%02d".format(minutes, seconds)
    }

    private fun vibrateOnce() {
        val vibrator = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createOneShot(200, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(200)
        }
    }

    // ------------------------------------------------------------------
    // NEED_USER card (three stop points; see docs/OVERLAY.md)
    // ------------------------------------------------------------------

    private fun showNeedUserCard(state: AgentState) {
        when (state.needUserType) {
            "payment" -> {
                needTitle.text = getString(R.string.need_payment_title)
                needBody.text = getString(R.string.need_payment_body)
                // "我来付款" only pauses the agent and leaves the state PAUSED;
                // the user pays in the target app themselves. This app never
                // launches, confirms or completes a payment, and no
                // "confirm payment" button exists anywhere in this UI.
                needPrimary.text = getString(R.string.need_payment_primary)
                needPrimary.setOnClickListener {
                    client.post("/pause", null) // loopback, token-free by design
                    hideNeedUserCard()
                }
            }
            "captcha" -> {
                needTitle.text = getString(R.string.need_captcha_title)
                needBody.text = getString(R.string.need_captcha_body)
                // The capsule never reads, shows or fills in the code.
                needPrimary.text = getString(R.string.need_captcha_primary)
                needPrimary.setOnClickListener {
                    val token = TokenStore.get(this)
                    if (token.isNotEmpty()) client.post("/resume", token)
                    hideNeedUserCard()
                }
            }
            "choice" -> {
                needTitle.text = getString(R.string.need_choice_title)
                needBody.text = state.actionText
                needPrimary.text = getString(R.string.need_choice_primary)
                needPrimary.setOnClickListener {
                    // Options live in the Muse conversation, not on the
                    // capsule: just collapse the card. State stays NEED_USER
                    // until the server resumes the task.
                    needCardDismissed = true
                    hideNeedUserCard()
                }
            }
            else -> {
                needTitle.text = getString(R.string.state_need_user)
                needBody.text = state.actionText
                needPrimary.text = getString(R.string.need_choice_primary)
                needPrimary.setOnClickListener { hideNeedUserCard() }
            }
        }
        animateViewIn(needUserView, 24)
    }

    private fun hideNeedUserCard() = animateViewOut(needUserView, 24)

    // ------------------------------------------------------------------
    // Panel (expanded view after pause)
    // ------------------------------------------------------------------

    private fun fillPanel(state: AgentState) {
        panelView.findViewById<TextView>(R.id.panel_title).text =
            state.taskTitle.ifEmpty { getString(R.string.panel_title_fallback) }
        val stepsText = if (state.recentSteps.isEmpty()) {
            getString(R.string.panel_no_steps)
        } else {
            state.recentSteps.joinToString("\n") { "• ${it.text} — ${it.result}" }
        }
        panelView.findViewById<TextView>(R.id.panel_steps).text = stepsText
        val hint = panelHintOverride
            ?: if (state.pauseReason == "user_touch" || state.pauseReason == "fg_change") {
                getString(R.string.paused_user_touch)
            } else {
                ""
            }
        panelView.findViewById<TextView>(R.id.panel_hint).text = hint
    }

    private fun setPanelHint(text: String) {
        panelHintOverride = text
        lastState?.let { fillPanel(it) }
    }

    private fun showPanel() {
        lastState?.let { fillPanel(it) }
        // Expand: fade + slight drop-in, 250 ms, no jump cut.
        animateViewIn(panelView, -10)
    }

    private fun hidePanel() {
        if (::panelView.isInitialized) animateViewOut(panelView, -10)
        panelHintOverride = null
    }

    // ------------------------------------------------------------------
    // Gestures: tap = pause + expand, drag = move, long-press = stop
    // ------------------------------------------------------------------

    private fun attachDragAndTap(view: View) {
        var downRawX = 0f
        var downRawY = 0f
        var startX = 0
        var startY = 0
        var moved = false
        var longPressed = false

        val longPressRunnable = Runnable {
            longPressed = true
            stopTask()
        }

        view.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    downRawX = event.rawX
                    downRawY = event.rawY
                    startX = capsuleParams.x
                    startY = capsuleParams.y
                    moved = false
                    longPressed = false
                    handler.postDelayed(longPressRunnable, LONG_PRESS_MS)
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downRawX
                    val dy = event.rawY - downRawY
                    if (abs(dx) > DRAG_THRESHOLD_PX || abs(dy) > DRAG_THRESHOLD_PX) {
                        moved = true
                        handler.removeCallbacks(longPressRunnable)
                    }
                    if (moved) {
                        // Gravity is TOP|END: x grows towards the left edge.
                        capsuleParams.x = maxOf(0, startX - dx.toInt())
                        capsuleParams.y = maxOf(0, startY + dy.toInt())
                        runCatching { windowManager.updateViewLayout(capsuleView, capsuleParams) }
                    }
                    true
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    handler.removeCallbacks(longPressRunnable)
                    if (!moved && !longPressed && event.action == MotionEvent.ACTION_UP) {
                        onCapsuleTap()
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun onCapsuleTap() {
        val state = lastState
        when {
            state?.state == "ERROR" -> {
                errorDismissed = true
                hideCapsule()
            }
            panelView.visibility == View.VISIBLE -> hidePanel()
            state?.state == "PAUSED" -> showPanel()
            else -> {
                // Emergency stop first: /pause is loopback and token-free,
                // so tapping always stops the agent even without a token.
                client.post("/pause", null) { showPanel() }
                // Also show the panel immediately with the last known state;
                // the next poll (<=500 ms) refreshes it as PAUSED.
                showPanel()
            }
        }
    }

    /** Long-press / stop buttons. Degrades to /pause when no token is set. */
    private fun stopTask() {
        val token = TokenStore.get(this)
        if (token.isEmpty()) {
            client.post("/pause", null)
            setPanelHint(getString(R.string.hint_no_token_stop))
            showPanel()
        } else {
            client.post("/stop", token)
            if (::needUserView.isInitialized) animateViewOut(needUserView, 24)
        }
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    companion object {
        private const val NOTIFICATION_ID = 1
        private const val POLL_INTERVAL_MS = 500L
        private const val DONE_VISIBLE_MS = 3000L
        private const val LONG_PRESS_MS = 600L
        private const val DRAG_THRESHOLD_PX = 24

        private const val COLOR_OPERATING = 0xFF5B8DEF.toInt() // brand blue
        private const val COLOR_PAUSED = 0xFFF0A020.toInt()    // amber
        private const val COLOR_NEED_USER = 0xFFE64C2E.toInt() // orange-red
        private const val COLOR_DONE = 0xFF34A853.toInt()      // green
        private const val COLOR_ERROR = 0xFF9E5A5A.toInt()     // gray-red
        private const val COLOR_NEUTRAL = 0xFF757575.toInt()   // gray

        // Frosted-glass pill: dark translucent base + translucent white stroke.
        // WindowManager cannot backdrop-blur; this is the documented approximation.
        private const val GLASS_DARK = 0xFF1B2230.toInt()
        private const val STROKE_GLASS = 0x59FFFFFF

        private const val ANIM_IN_MS = 220L
        private const val ANIM_OUT_MS = 200L
        private const val ANIM_COLOR_MS = 250L
    }
}
