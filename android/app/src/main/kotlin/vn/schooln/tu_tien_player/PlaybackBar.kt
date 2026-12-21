package vn.schooln.tu_tien_player

import android.app.Activity
import android.app.Dialog
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.*
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.HorizontalScrollView

internal class PlaybackBar(private val owner: Activity) {
    private val mint = Color.rgb(105,235,204)
    private fun dp(v:Int)=(v*owner.resources.displayMetrics.density).toInt()
    private fun label(text:String, size:Int, tint:Int=Color.WHITE)=TextView(owner).apply {
        this.text=text
        textSize=size.toFloat()
        setTextColor(tint)
        maxLines=1
        ellipsize=android.text.TextUtils.TruncateAt.END
    }
    private val seekText=label("",22,mint).apply {
        gravity=Gravity.CENTER
        maxLines=2
        visibility=View.GONE
        setPadding(dp(26),dp(12),dp(26),dp(12))
        background=GradientDrawable().apply {
            setColor(Color.argb(235,7,19,25))
            cornerRadius=dp(16).toFloat()
        }
    }
    init {
        owner.addContentView(seekText,FrameLayout.LayoutParams(WRAP_CONTENT,WRAP_CONTENT,Gravity.CENTER))
    }
    fun preview(seconds:Int) {
        if(seconds==0) {seekText.visibility=View.GONE;return}
        val n=kotlin.math.abs(seconds)
        val offset=if(n<60) "$n giây" else "%d:%02d".format(n/60,n%60)
        seekText.text=(if(seconds<0)"◀  −" else "▶  +")+offset+"\nOK áp dụng   ·   Back hủy"
        seekText.bringToFront()
        seekText.visibility=View.VISIBLE
    }
    fun show(title:String, details:String, actions:LinkedHashMap<String,()->Unit>,initial:Int):Dialog{
        val dialog=Dialog(owner,android.R.style.Theme_Material_NoActionBar)
        val box=LinearLayout(owner).apply{
            orientation=LinearLayout.VERTICAL
            background=GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM,intArrayOf(0x00071319,0xe1071319.toInt(),0xff071319.toInt()))
            setPadding(dp(24),dp(36),dp(24),dp(18))
        }
        box.addView(label(title,21))
        box.addView(label(details,14,mint))
        val row=LinearLayout(owner).apply{setPadding(0,dp(14),0,dp(12))}
        val strip=HorizontalScrollView(owner).apply{
            isHorizontalScrollBarEnabled=false
            addView(row)
        }
        box.addView(strip)
        val note=label("◀  ▶   Chọn     •     OK   Mở     •     Back   Đóng",13,Color.LTGRAY)
        box.addView(note)
        var index=initial.coerceIn(actions.keys.indices)
        val buttons=actions.map { (name,action) ->
            label(name,15).apply {
                gravity=Gravity.CENTER
                setPadding(dp(14),0,dp(14),0)
                setOnClickListener { dialog.dismiss();action() }
                row.addView(this,LinearLayout.LayoutParams(WRAP_CONTENT,dp(44)).apply{marginEnd=dp(8)})
            }
        }
        val hide=Runnable{dialog.dismiss()}
        fun select(i:Int){
            index=i.coerceIn(buttons.indices)
            buttons.forEachIndexed { j,v->
                v.setTextColor(if(j==index)Color.BLACK else Color.WHITE)
                v.background=GradientDrawable().apply{
                    setColor(if(j==index)mint else Color.rgb(32,53,63))
                    cornerRadius=dp(12).toFloat()
                }
            }
            strip.post { strip.smoothScrollTo((buttons[index].left-strip.width/3).coerceAtLeast(0),0) }
            box.removeCallbacks(hide)
            box.postDelayed(hide,6500)
        }
        dialog.setContentView(box)
        dialog.window?.apply {
            setGravity(Gravity.BOTTOM)
            setDimAmount(0f)
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setLayout(MATCH_PARENT,WRAP_CONTENT)
            addFlags(android.view.WindowManager.LayoutParams.FLAG_FULLSCREEN)
        }
        dialog.setOnDismissListener {box.removeCallbacks(hide)}
        dialog.setOnKeyListener { _,code,event ->
            if(event.action==KeyEvent.ACTION_UP&&!event.isCanceled)when(code){
                KeyEvent.KEYCODE_DPAD_LEFT -> select(index-1)
                KeyEvent.KEYCODE_DPAD_RIGHT -> select(index+1)
                KeyEvent.KEYCODE_ENTER,KeyEvent.KEYCODE_DPAD_CENTER -> buttons[index].performClick()
                KeyEvent.KEYCODE_DPAD_UP,KeyEvent.KEYCODE_DPAD_DOWN,KeyEvent.KEYCODE_MENU,KeyEvent.KEYCODE_BACK -> dialog.dismiss()
            }
            code in KeyEvent.KEYCODE_DPAD_UP..KeyEvent.KEYCODE_DPAD_CENTER ||
                code==KeyEvent.KEYCODE_ENTER || code==KeyEvent.KEYCODE_MENU || code==KeyEvent.KEYCODE_BACK
        }
        dialog.show()
        select(index)
        return dialog
    }
}
