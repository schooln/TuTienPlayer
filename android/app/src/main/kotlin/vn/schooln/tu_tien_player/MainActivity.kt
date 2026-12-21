package vn.schooln.tu_tien_player

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock
import android.view.KeyEvent
import android.view.MotionEvent
import android.graphics.drawable.GradientDrawable
import android.view.View
import android.view.ViewGroup
import android.webkit.*
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

import org.json.JSONObject
import java.lang.ref.WeakReference

private var channel = WeakReference<MethodChannel>(null)

class MainActivity : FlutterActivity() {
    private var opening = false
    override fun onResume() {
        super.onResume()
        opening = false
    }
    private lateinit var playerChannel: MethodChannel
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        playerChannel = MethodChannel(engine.dartExecutor.binaryMessenger, "tutien/player")
        channel = WeakReference(playerChannel)
        playerChannel.setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    if (opening || isFinishing || isDestroyed) {
                        result.error("busy","Trình phát đang mở",null)
                        return@setMethodCallHandler
                    }
                    val args = call.arguments as? Map<*, *>
                    val external = args?.get("external") as? String
                    if (external != null) {
                        val uri = android.net.Uri.parse(external)
                        if (uri.scheme != "https" || uri.host.isNullOrBlank() || uri.userInfo != null) {
                            result.error("url","Liên kết không hợp lệ",null)
                            return@setMethodCallHandler
                        }
                        opening = true
                        startActivity(Intent(this,PlayerActivity::class.java).putExtra("item",JSONObject(args).toString()))
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val post = args?.get("post").toString().toLongOrNull()
                    val sv = args?.get("sv").toString().toIntOrNull()
                    val chapter = args?.get("chapter") as? String
                    val type = args?.get("type") as? String
                    val key = Regex("[a-zA-Z0-9_-]{1,159}")
                    if (post == null || sv == null || chapter == null || type == null ||
                        !key.matches(chapter) || !key.matches(type)) {
                        result.error("invalid", "Thông tin tập không hợp lệ", null)
                        return@setMethodCallHandler
                    }
                    val item = JSONObject(args)
                    opening = true
                    startActivity(Intent(this, PlayerActivity::class.java).putExtra("item", item.toString()))
                    result.success(null)
                } else result.notImplemented()
            }
    }
}

class PlayerActivity : Activity() {
    private lateinit var controls: PlayerControls
    private val playerPage get() = controls.page
    private var showingError = false
    private lateinit var web: WebView
    private lateinit var pointer: View
    private val hidePointer = Runnable { pointer.visibility = View.INVISIBLE }
    private var fullscreen: View? = null
    private var callback: WebChromeClient.CustomViewCallback? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        WebView.setWebContentsDebuggingEnabled(false)
        web = WebView(this)
        controls = PlayerControls(this, web, JSONObject(intent.getStringExtra("item")!!),
            channel.get(), { closeFullscreen() }, { centerPointer() })
        setContentView(web)
        val size = (18 * resources.displayMetrics.density).toInt()
        pointer = View(this).apply {
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0x99009080.toInt())
                setStroke(3, android.graphics.Color.WHITE)
            }
            visibility = View.INVISIBLE
        }
        addContentView(pointer, ViewGroup.LayoutParams(size, size))
        controls.install()
        if (controls.external) web.post { centerPointer() }
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mediaPlaybackRequiresUserGesture = false
        }
        web.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView, url: String) {
                if (controls.external || url != playerPage) return
                view.evaluateJavascript("""
                    (function() {
                        const frame = document.querySelector('iframe.metaframe');
                        if (!frame) return;
                        document.body.style.cssText = 'margin:0;background:black;overflow:hidden';
                        frame.style.cssText = 'position:fixed;top:0;left:0;width:100%;height:100%;border:0';
                    })()
                """.trimIndent(), null)
            }

            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val uri = request.url
                if (controls.external) return uri.scheme != "https" ||
                    (request.isForMainFrame && uri.host != android.net.Uri.parse(playerPage).host)
                return uri.scheme != "https" || (request.isForMainFrame &&
                    uri.host !in setOf("streamfree.vip", "hhpanda.st"))
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) warn(request, error.description.toString())
            }

            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                if (request.isForMainFrame) warn(request, "HTTP " + response.statusCode)
            }
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View, cb: CustomViewCallback) {
                if (fullscreen != null) return cb.onCustomViewHidden()
                fullscreen = view
                callback = cb
                addContentView(view, ViewGroup.LayoutParams(-1, -1))
                pointer.bringToFront()
                if (controls.cursor) centerPointer()
                view.requestFocus()
            }

            override fun onHideCustomView() = closeFullscreen()
        }
        web.requestFocus()
        web.post { if (!isFinishing && !isDestroyed) web.loadUrl(playerPage) }
    }

    private fun centerPointer() {
        pointer.x = (web.width - pointer.width) / 2f
        pointer.y = (web.height - pointer.height) / 2f
        revealPointer()
    }

    private fun revealPointer() {
        pointer.visibility = View.VISIBLE
        pointer.removeCallbacks(hidePointer)
        pointer.postDelayed(hidePointer, 3000)
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (::controls.isInitialized && controls.handle(event)) {
            if (!controls.cursor) pointer.visibility = View.INVISIBLE
            return true
        }
        val key = event.keyCode
        val step = resources.displayMetrics.density * (if (event.repeatCount > 4) 22 else 8)
        if (!::pointer.isInitialized || web.width == 0 ||
            key !in KeyEvent.KEYCODE_DPAD_UP..KeyEvent.KEYCODE_DPAD_CENTER && key != KeyEvent.KEYCODE_ENTER)
            return super.dispatchKeyEvent(event)
        if (event.action != KeyEvent.ACTION_DOWN) return true
        when (key) {
            KeyEvent.KEYCODE_DPAD_LEFT -> pointer.x -= step
            KeyEvent.KEYCODE_DPAD_RIGHT -> pointer.x += step
            KeyEvent.KEYCODE_DPAD_UP -> pointer.y -= step
            KeyEvent.KEYCODE_DPAD_DOWN -> pointer.y += step
            else -> if (event.repeatCount == 0) {
                val now = SystemClock.uptimeMillis()
                val target = fullscreen ?: web
                for (action in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) {
                    val tap = MotionEvent.obtain(now, SystemClock.uptimeMillis(), action,
                        pointer.x + pointer.width / 2f, pointer.y + pointer.height / 2f, 0)
                    target.dispatchTouchEvent(tap)
                    tap.recycle()
                }
            }
        }
        if (controls.external && (pointer.y < 0 || pointer.y > web.height - pointer.height)) {
            web.scrollBy(0, if (pointer.y < 0) -web.height / 4 else web.height / 4)
        }
        pointer.x = pointer.x.coerceIn(0f, (web.width - pointer.width).coerceAtLeast(0).toFloat())
        pointer.y = pointer.y.coerceIn(0f, (web.height - pointer.height).coerceAtLeast(0).toFloat())
        revealPointer()
        return true
    }

    private fun warn(request: WebResourceRequest, message: String) {
        if (isFinishing || isDestroyed || showingError) return
        showingError = true
        AlertDialog.Builder(this)
            .setTitle("Không mở được " + request.url.host)
            .setMessage(message)
            .setPositiveButton("Thử lại") { _, _ ->
                showingError = false
                web.loadUrl(playerPage)
            }
            .setNegativeButton("Quay lại") { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun closeFullscreen() {
        val view = fullscreen ?: return
        fullscreen = null
        (view.parent as? ViewGroup)?.removeView(view)
        val cb = callback
        callback = null
        cb?.onCustomViewHidden()
        web.requestFocus()
    }

    override fun onBackPressed() {
        if (controls.cursor) { controls.cursor = false; pointer.visibility = View.INVISIBLE }
        else if (fullscreen != null) closeFullscreen() else finish()
    }

    override fun onPause() {
        controls.cancelSeek()
        web.onPause()
        super.onPause()
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations) finish()
    }

    override fun onResume() {
        super.onResume()
        web.onResume()
    }

    override fun onDestroy() {
        controls.dispose()
        pointer.removeCallbacks(hidePointer)
        closeFullscreen()
        (web.parent as? ViewGroup)?.removeView(web)
        web.destroy()
        super.onDestroy()
    }
}
