package vn.schooln.tu_tien_player

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.*
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "tutien/player")
            .setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    startActivity(Intent(this, PlayerActivity::class.java)
                        .putExtra("direct", call.arguments == true))
                    result.success(null)
                } else result.notImplemented()
            }
    }
}

class PlayerActivity : Activity() {
    private lateinit var web: WebView
    private var fullscreen: View? = null
    private var callback: WebChromeClient.CustomViewCallback? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        web = WebView(this)
        setContentView(web)
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = false
            allowContentAccess = false
            mediaPlaybackRequiresUserGesture = false
        }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
                val uri = request.url
                return uri.scheme != "https" || (request.isForMainFrame &&
                    uri.host !in setOf("streamfree.vip", "hhpanda.st"))
            }

            override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
                if (request.isForMainFrame) warn(error.description.toString())
            }

            override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
                if (request.isForMainFrame) warn("HTTP " + response.statusCode)
            }
        }
        web.webChromeClient = object : WebChromeClient() {
            override fun onShowCustomView(view: View, cb: CustomViewCallback) {
                if (fullscreen != null) return cb.onCustomViewHidden()
                fullscreen = view
                callback = cb
                addContentView(view, ViewGroup.LayoutParams(-1, -1))
                view.requestFocus()
            }

            override fun onHideCustomView() = closeFullscreen()
        }
        web.requestFocus()
        web.loadUrl(if (intent.getBooleanExtra("direct", true))
            "https://streamfree.vip/embed/vt/1t3e5mQp"
        else "https://hhpanda.st/watch-tien-nghich/tap-172-sv1.html")
    }

    private fun warn(message: String) {
        Toast.makeText(this, "$message · Back để chọn lại", Toast.LENGTH_LONG).show()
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
        if (fullscreen != null) closeFullscreen() else finish()
    }

    override fun onPause() {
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
        closeFullscreen()
        (web.parent as? ViewGroup)?.removeView(web)
        web.destroy()
        super.onDestroy()
    }
}
