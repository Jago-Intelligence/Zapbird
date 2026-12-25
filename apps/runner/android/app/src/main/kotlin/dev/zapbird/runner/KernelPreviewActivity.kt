package dev.zapbird.runner

import android.os.Bundle
import android.graphics.Color
import android.view.Gravity
import android.widget.Button
import android.widget.LinearLayout
import android.widget.FrameLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.android.FlutterActivity

class KernelPreviewActivity : FlutterActivity() {
    private var owner: KernelHost? = null
    private var errors: FrameLayout? = null

    override fun getCachedEngineId(): String? =
        if (FlutterEngineCache.getInstance().get(KernelHost.ENGINE_ID) != null) {
            KernelHost.ENGINE_ID
        } else null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (KernelHost.active == null) {
            finish()
            super.onCreate(savedInstanceState)
            return
        }
        super.onCreate(savedInstanceState)
        owner = KernelHost.active
        owner?.attached(this)
        val controls = LinearLayout(this).apply {
            setPadding(12, 12, 12, 12)
            addView(Button(context).apply {
                text = "Home"
                setOnClickListener { finish() }
            })
            addView(Button(context).apply {
                text = "Restart"
                setOnClickListener { owner?.restart() }
            })
        }
        controls.setOnApplyWindowInsetsListener { view, insets ->
            view.setPadding(12 + insets.systemWindowInsetLeft,
                12 + insets.systemWindowInsetTop, 12, 12)
            insets
        }
        addContentView(controls, FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START))
        errors = FrameLayout(this)
        addContentView(errors, FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM))
        renderError()
    }

    internal fun renderError() {
        errors?.removeAllViews()
        val message = owner?.error ?: return
        val text = TextView(this).apply {
            this.text = "Build failed\n\n$message\n\nFix it and save. The preview keeps running."
            setTextColor(Color.WHITE)
            setBackgroundColor(Color.rgb(55, 15, 15))
            setPadding(24, 24, 24, 24)
        }
        val scroll = ScrollView(this).apply { addView(text) }
        errors?.addView(scroll, FrameLayout.LayoutParams(-1, resources.displayMetrics.heightPixels / 3))
    }

    internal fun notify(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_SHORT).show()
    }

    override fun shouldRestoreAndSaveState() = false
    override fun shouldHandleDeeplinking() = false

    override fun onDestroy() {
        val previous = owner
        super.onDestroy()
        previous?.hidden(this)
        owner = null
    }
}
