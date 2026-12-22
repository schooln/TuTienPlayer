package vn.schooln.server;

import android.app.Activity;
import android.content.Intent;
import android.os.*;
import android.view.Gravity;
import android.widget.*;

public class Main extends Activity {
    private LinearLayout box;
    private TextView state;
    private Button toggle;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable refresh = new Runnable() {
        public void run() {
            boolean on = Host.url != null;
            state.setText(on ? Host.url : Host.error == null ? "Máy chủ đang tắt" : Host.error);
            toggle.setText(on ? "Dừng máy chủ" : "Bật máy chủ");
            toggle.setBackgroundColor(on ? 0xffffbb94 : 0xff75efd3);
            handler.postDelayed(this, 500);
        }
    };

    private TextView label(String title, int size, int color) {
        TextView t = new TextView(this);
        t.setText(title);
        t.setTextSize(size);
        t.setTextColor(color);
        t.setGravity(Gravity.CENTER);
        t.setPadding(0,18,0,18);
        box.addView(t);
        return t;
    }

    @Override public void onCreate(Bundle saved) {
        super.onCreate(saved);
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setBackgroundColor(0xff07191e);
        box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        box.setGravity(Gravity.CENTER);
        box.setPadding(48,90,48,90);
        scroll.addView(box);
        setContentView(scroll);
        label("TU TIÊN   /   SERVER",16,0xff75efd3);
        label("Máy chủ danh mục",28,0xffffffff);
        state = label("",21,0xfff4cf82);
        toggle = new Button(this);
        toggle.setTextColor(0xff07191e);
        toggle.setOnClickListener(v -> {
            Intent i = new Intent(this, Host.class);
            if (Host.url != null) stopService(i);
            else if (Build.VERSION.SDK_INT >= 26) startForegroundService(i);
            else startService(i);
        });
        box.addView(toggle);
        label("Trên TV, vào Cài đặt → Máy chủ danh mục và nhập địa chỉ hiển thị ở trên.",16,0xffc4dada);
        label("Chỉ bật trên mạng riêng tin cậy. Mọi thiết bị cùng mạng đều có thể truy cập API.",14,0xff92aaac);
        if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != 0)
            requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"},1);
    }
    @Override public void onResume() { super.onResume(); refresh.run(); }
    @Override public void onPause() { handler.removeCallbacks(refresh); super.onPause(); }
}
