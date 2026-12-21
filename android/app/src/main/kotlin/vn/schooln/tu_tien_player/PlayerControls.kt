package vn.schooln.tu_tien_player

import android.app.Activity
import android.app.AlertDialog
import android.content.DialogInterface
import android.graphics.Color
import android.os.SystemClock
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.webkit.WebView
import android.widget.Toast
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

internal class PlayerControls(
    private val activity: Activity,
    private val web: WebView,
    private var item: JSONObject,
    private val channel: MethodChannel?,
    private val exitFullscreen: () -> Unit,
    private val showCursor: () -> Unit
) {
    val external = item.has("external")
    var cursor = external
    private val bar by lazy { PlaybackBar(activity) }
    private var pending = 0
    private val commit = Runnable { applySeek() }
    private var started = false
    private var modern = false
    private var dialog: android.app.Dialog? = null
    private var toast: Toast? = null
    private var closed = false
    private var generation = 0
    private val hide = Runnable { dialog?.dismiss() }
    private val origin = "https://streamfree.vip"
    val page: String get() = if(external) item.getString("external") else "https://hhpanda.st/player/player.php?action=dox_ajax_player" +
        "&post_id=" + item.getLong("post") + "&chapter_st=" + android.net.Uri.encode(item.getString("chapter")) +
        "&type=" + android.net.Uri.encode(item.getString("type")) + "&sv=" + item.getInt("sv")

    fun install() {
        if (external) return
        if (WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) {
            // Only handle a small set of media actions from the enclosing HHPanda page.
            WebViewCompat.addDocumentStartJavaScript(web, """
                window.addEventListener('message', e => {
                    if(e.origin !== 'https://hhpanda.st' || e.source !== parent) return;
                    const video = document.querySelector('video');
                    if(!video || !e.data || e.data.app !== 'tutien') return;
                    switch(e.data.action) {
                        case 'toggle': if(video.paused) video.play().catch(()=>{}); else video.pause(); break;
                        case 'mute': video.muted = !video.muted; break;
                        case 'seek':
                            if(!Number.isFinite(e.data.delta)) return;
                            video.currentTime = Math.max(0, Math.min(video.duration || Infinity,video.currentTime + e.data.delta));
                            break;
                        case 'speed': video.playbackRate = e.data.rate; break;
                    }
                });
            """.trimIndent(), setOf(origin))
            modern = true
        }
    }

    private fun signal(action: String, delta: Int = 0, rate: Double = 1.0) {
        web.evaluateJavascript("""
            (function(){
              const frame = document.querySelector('iframe.metaframe');
              if(frame) frame.contentWindow.postMessage({app:'tutien',action:'$action',delta:$delta,rate:$rate},'$origin');
            })()
        """.trimIndent(), null)
    }

    private fun hint(msg: String) {
        toast?.cancel()
        toast = Toast.makeText(activity,msg,Toast.LENGTH_SHORT).also { it.show() }
    }

    private fun key(code: Int) {
        web.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN,code))
        web.dispatchKeyEvent(KeyEvent(KeyEvent.ACTION_UP,code))
    }

    private fun toggle() {
        if (started) {
            if (modern) signal("toggle") else key(KeyEvent.KEYCODE_SPACE)
            return
        }
        started = true
        tapCenter()
    }

    private fun tapCenter() {
        val now = SystemClock.uptimeMillis()
        for (action in listOf(MotionEvent.ACTION_DOWN,MotionEvent.ACTION_UP)) {
            val tap = MotionEvent.obtain(now,SystemClock.uptimeMillis(),action,web.width/2f,web.height/2f,0)
            web.dispatchTouchEvent(tap)
            tap.recycle()
        }
    }

    private fun seek(direction:Int) {
        web.removeCallbacks(commit)
        val limit=if(modern) 3600 else 300
        pending=(pending+direction*10).coerceIn(-limit,limit)
        bar.preview(pending)
        if(pending!=0) web.postDelayed(commit,850)
    }

    fun cancelSeek(){
        web.removeCallbacks(commit)
        if(pending!=0)bar.preview(0)
        pending=0
    }

    private fun applySeek(){
        val delta=pending
        cancelSeek()
        if(delta==0 || closed)return
        // WebView 69 exposes only the player keyboard shortcuts, each worth five seconds.
        if(modern) signal("seek",delta)
        else repeat(kotlin.math.abs(delta)/5){
            key(if(delta<0) KeyEvent.KEYCODE_DPAD_LEFT else KeyEvent.KEYCODE_DPAD_RIGHT)
        }
    }

    private fun mute() {
        if(modern) signal("mute") else key(KeyEvent.KEYCODE_M)
    }

    fun handle(event: KeyEvent): Boolean {
        val code = event.keyCode
        val menuKey = code == KeyEvent.KEYCODE_MENU
        if(cursor && !menuKey) return false
        if(pending!=0){
            if(code==KeyEvent.KEYCODE_BACK || code==KeyEvent.KEYCODE_DPAD_CENTER || code==KeyEvent.KEYCODE_ENTER){
                if(event.action==KeyEvent.ACTION_UP) {
                    if(code==KeyEvent.KEYCODE_BACK || event.isCanceled)cancelSeek() else applySeek()
                }
                return true
            }
            if(event.isCanceled)cancelSeek()
        }
        if(code !in KeyEvent.KEYCODE_DPAD_UP..KeyEvent.KEYCODE_DPAD_CENTER &&
            code !in listOf(KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
                KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, KeyEvent.KEYCODE_MEDIA_REWIND,
                KeyEvent.KEYCODE_MEDIA_NEXT, KeyEvent.KEYCODE_MEDIA_PREVIOUS, KeyEvent.KEYCODE_MENU,
                KeyEvent.KEYCODE_VOLUME_MUTE)) return false
        if (menuKey || code == KeyEvent.KEYCODE_DPAD_UP || code == KeyEvent.KEYCODE_DPAD_DOWN) {
            if (event.action == KeyEvent.ACTION_UP && !event.isCanceled) {
                cancelSeek()
                cursor = false
                menu(if (code == KeyEvent.KEYCODE_DPAD_DOWN) 1 else 0)
            }
            return true
        }
        if(event.action != KeyEvent.ACTION_DOWN) return true
        when(code) {
            KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_MEDIA_REWIND -> if(event.repeatCount%5==0)seek(-1)
            KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> if(event.repeatCount%5==0)seek(1)
            else -> if(event.repeatCount==0) when(code) {
                KeyEvent.KEYCODE_MEDIA_NEXT -> episodes(1)
                KeyEvent.KEYCODE_MEDIA_PREVIOUS -> episodes(-1)
                KeyEvent.KEYCODE_VOLUME_MUTE -> mute()

                else -> toggle()
            }
        }
        return true
    }

    private fun menu(index: Int) {
        generation++
        val actions=linkedMapOf<String,()->Unit>()
        if(!external) {
            actions["Danh sách tập"]={episodes(0)}
            actions["Nguồn phát"]={sources()}
        }
        actions["Phát / Dừng"]={toggle()}
        if(!external){
            actions["Tập trước"]={episodes(-1)}
            actions["Tập sau"]={episodes(1)}
        }
        actions["Âm thanh"]={mute()}
        if(modern) actions["Tốc độ"]={
            val rates=listOf(0.75,1.0,1.25,1.5,2.0)
            picker("Tốc độ phát",rates.map{"$it ×"},1){signal("speed",rate=rates[it])}
        }
        actions["Tải lại"]={started=false;web.reload()}
        actions["Con trỏ"]={cursor=true;showCursor();hint("Back để thoát con trỏ")}
        actions["Thoát"]={activity.finish()}
        val details=if(external)android.net.Uri.parse(page).host.orEmpty() else
            item.optString("label")+"    •    SV"+item.optInt("sv")+"    •    "+item.optString("title")
        dialog=bar.show(item.optString("movie"),details,actions,index)
    }

    private fun picker(title:String,labels:List<String>,index:Int,onPick:(Int)->Unit) {
        if(closed || activity.isFinishing)return
        dialog?.dismiss()
        val builder=AlertDialog.Builder(activity).setTitle(title)
        val click=DialogInterface.OnClickListener { d,i ->
            d.dismiss()
            onPick(i)
        }
        builder.setSingleChoiceItems(labels.toTypedArray(),index,click)
        val panel=builder.create()
        dialog=panel
        panel.setOnDismissListener {
            if(dialog===panel){dialog=null;web.removeCallbacks(hide)}
        }
        fun reset(){
            web.removeCallbacks(hide)
            web.postDelayed(hide,18000L)
        }
        var position = index.coerceAtLeast(0)
        panel.setOnKeyListener { d,code,event ->
            reset()
            if (code == KeyEvent.KEYCODE_DPAD_UP || code == KeyEvent.KEYCODE_DPAD_DOWN) {
                if (event.action == KeyEvent.ACTION_UP || event.repeatCount > 0) {
                    position = (position + if (code == KeyEvent.KEYCODE_DPAD_UP) -1 else 1).coerceIn(labels.indices)
                    panel.listView.setSelection(position)
                }
                true
            } else if (code == KeyEvent.KEYCODE_DPAD_CENTER || code == KeyEvent.KEYCODE_ENTER) {
                if (event.action == KeyEvent.ACTION_UP) click.onClick(d,position)
                true
            } else if(code==KeyEvent.KEYCODE_MENU || code==KeyEvent.KEYCODE_DPAD_LEFT || code==KeyEvent.KEYCODE_DPAD_RIGHT){
                if(event.action==KeyEvent.ACTION_UP)d.dismiss()
                true
            }else false
        }
        panel.show()
        panel.window?.apply {
            setGravity(Gravity.END)
            setDimAmount(.2f)
            setLayout((activity.resources.displayMetrics.widthPixels*.42).toInt(),android.view.ViewGroup.LayoutParams.MATCH_PARENT)
            setBackgroundDrawable(android.graphics.drawable.ColorDrawable(Color.parseColor("#F2071319")))
        }
        panel.listView.apply {
            selector=android.graphics.drawable.ColorDrawable(Color.parseColor("#247165"))
            requestFocus()
            setSelection(index.coerceAtLeast(0))
        }
        reset()
    }

    private fun args(row: JSONObject = item) = listOf("slug","movie","title","label","sv","post","chapter","type")
        .filter { row.has(it) && !row.isNull(it) }.associateWith { row.get(it) }

    private fun load(method:String,ready:(List<JSONObject>)->Unit) {
        if(channel==null){hint("Không kết nối được danh mục");return}
        val id=++generation
        hint("Đang tải…")
        channel.invokeMethod(method,args(),object:MethodChannel.Result{
            override fun success(result:Any?){
                if(closed || generation!=id)return
                toast?.cancel()
                val rows=(result as? List<*>)?.mapNotNull{ (it as? Map<*,*>)?.let{m->JSONObject(m)} }.orEmpty()
                if(rows.isEmpty())hint("Không có lựa chọn khác") else ready(rows)
            }
            override fun error(code:String,message:String?,details:Any?){
                if(!closed && generation==id)hint("Không tải được danh sách. Kiểm tra API.")
            }
            override fun notImplemented()=error("","","")
        })
    }

    private fun sources() = load("variants") { rows ->
        val current=rows.indexOfFirst{ it.optInt("sv")==item.optInt("sv") && it.optString("type")==item.optString("type") }
        picker("Nguồn phát • "+item.optString("label"),rows.map{"SV"+it.optInt("sv")+"   ·   "+it.optString("title")},current){i->
            switch(rows[i])
        }
    }

    private fun episodes(offset:Int) = if(external) Unit else load("episodes") { rows ->
        val current=rows.indexOfFirst{ it.optString("chapter")==item.optString("chapter") }
        if(offset==0)picker(item.optString("movie")+"  ·  "+rows.size+" tập",rows.map{it.optString("title")},current){i->openEpisode(rows[i])}
        else if(current<0 || current+offset !in rows.indices)hint(if(offset>0)"Đã đến tập cuối" else "Đây là tập đầu")
        else openEpisode(rows[current+offset])
    }

    private fun openEpisode(row:JSONObject) {
        channel?.invokeMethod("variants",args(row),object:MethodChannel.Result{
            private val id=++generation
            override fun success(result:Any?) {
                if(closed || id!=generation)return
                val variants=(result as? List<*>)?.mapNotNull{(it as? Map<*,*>)?.let{m->JSONObject(m)}}.orEmpty()
                val chosen=variants.firstOrNull{it.optInt("sv")==row.optInt("sv")&&it.optString("type")==item.optString("type")}
                    ?:variants.firstOrNull{it.optInt("sv")==row.optInt("sv")}?:variants.firstOrNull()
                if(chosen==null){hint("Không tìm được nguồn phát");return}
                switch(chosen.put("label",row.getString("title")).put("slug",row.getString("slug")))
            }
            override fun error(code:String,message:String?,details:Any?){if(!closed && id==generation)hint("Không mở được tập")}
            override fun notImplemented()=error("","","")
        })
    }

    private fun switch(next:JSONObject) {
        cancelSeek()
        started = false
        exitFullscreen()
        for(k in listOf("chapter","post","sv","type","title","label","slug"))if(next.has(k))item.put(k,next.get(k))
        activity.intent.putExtra("item",item.toString())
        channel?.invokeMethod("remember",args())
        web.loadUrl(page)
        hint(item.optString("label")+"  ·  SV"+item.optInt("sv")+"  "+item.optString("title"))
    }

    fun dispose(){
        cancelSeek()
        closed=true
        dialog?.dismiss()
        toast?.cancel()
        web.removeCallbacks(hide)
    }
}
