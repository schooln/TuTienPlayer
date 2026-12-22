package vn.schooln.server;

import android.app.*;
import android.content.*;
import android.net.*;
import android.os.*;
import java.net.*;
import java.nio.ByteBuffer;

public class Host extends Service {
    static { System.loadLibrary("tutien"); }
    private static native int startNative(int ip);
    private static native void stopNative();
    static String url, error;
    private final Handler handler = new Handler(Looper.getMainLooper());

    private InetAddress localAddress() {
        ConnectivityManager cm = getSystemService(ConnectivityManager.class);
        Network n = cm.getActiveNetwork();
        NetworkCapabilities caps = cm.getNetworkCapabilities(n);
        LinkProperties links = cm.getLinkProperties(n);
        if (links == null || caps == null ||
            !(caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
              caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET))) return null;
        for (LinkAddress link : links.getLinkAddresses()) {
            InetAddress a = link.getAddress();
            if (a instanceof Inet4Address && a.isSiteLocalAddress()) return a;
        }
        return null;
    }

    private void monitor(InetAddress address) {
        handler.postDelayed(() -> {
            if (address.equals(localAddress())) monitor(address);
            else {
                error = "Mạng đã thay đổi. Hãy bật lại máy chủ.";
                stopSelf();
            }
        }, 5000);
    }

    @Override public int onStartCommand(Intent intent, int flags, int id) {
        if ("stop".equals(intent.getAction())) {
            stopSelf();
            return START_NOT_STICKY;
        }
        if (url != null) return START_NOT_STICKY;
        error = null;
        Notification.Builder b;
        if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager.class).createNotificationChannel(
                new NotificationChannel("host","Máy chủ",NotificationManager.IMPORTANCE_LOW));
            b = new Notification.Builder(this,"host");
        } else b = new Notification.Builder(this);
        PendingIntent stop = PendingIntent.getService(this,0,
            new Intent(this,Host.class).setAction("stop"),PendingIntent.FLAG_IMMUTABLE);
        b.setSmallIcon(android.R.drawable.stat_sys_upload_done).setContentTitle("Tu Tiên Server")
            .setOngoing(true).addAction(android.R.drawable.ic_delete,"Dừng",stop)
            .setContentIntent(PendingIntent.getActivity(this,0,new Intent(this,Main.class),PendingIntent.FLAG_IMMUTABLE));
        startForeground(1,b.setContentText("Đang mở máy chủ…").build());
        InetAddress ip = localAddress();
        if (ip == null) error = "Hãy kết nối Wi-Fi cùng mạng với TV.";
        else if (startNative(ByteBuffer.wrap(ip.getAddress()).getInt()) != 0)
            error = "Không thể mở máy chủ. Kiểm tra cổng 8787.";
        if (error != null) stopSelf();
        else {
            url = "http://" + ip.getHostAddress() + ":8787";
            startForeground(1,b.setContentText(url).build());
            monitor(ip);
        }
        return START_NOT_STICKY;
    }

    @Override public void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        stopNative();
        url = null;
        stopForeground(true);
        super.onDestroy();
    }
    @Override public IBinder onBind(Intent i) { return null; }
}
