package com.example.dhikr_app;

import android.app.*;
import android.content.*;
import android.os.*;
import java.io.*;
import java.net.*;
import java.util.*;
import java.util.concurrent.*;

/** Persistent, user-controlled APK transfer. A single executor orders all file mutations. */
public class UpdateDownloadService extends Service {
    private static final ExecutorService IO = Executors.newSingleThreadExecutor();
    private static volatile boolean stopped;
    private static volatile HttpURLConnection connection;
    private static volatile boolean running;
    private static android.content.SharedPreferences prefs(Context c) { return c.getSharedPreferences("qoout_transfer", 0); }
    public static File file(Context c) { return new File(c.getFilesDir(), "qoout_updates/controlled.apk"); }
    public static Map<String,Object> snapshot(Context c) {
        android.content.SharedPreferences p=prefs(c);
        String status=p.getString("status","NOT_FOUND");
        if (!running && (status.equals("RUNNING") || status.equals("PENDING"))) status="USER_PAUSED";
        Map<String,Object> m=new HashMap<>();
        m.put("status",status); m.put("filePath",file(c).getAbsolutePath());
        m.put("bytesDownloaded",file(c).length());m.put("totalBytes",p.getLong("total",0));
        return m;
    }
    public static void control(Context c,String action,String url) {
        if (!action.equals("resume") && !action.equals("start")) {
            stopped=true;
            HttpURLConnection current=connection; if(current!=null) current.disconnect();
        }
        Intent i=new Intent(c,UpdateDownloadService.class).setAction(action);
        if(url!=null)i.putExtra("url",url);
        if(Build.VERSION.SDK_INT>=26)c.startForegroundService(i);else c.startService(i);
    }
    public static void stopTransfer(Context c, boolean cancel, Runnable done) {
        stopped=true; HttpURLConnection current=connection;if(current!=null)current.disconnect();
        IO.execute(()->{
            if(cancel){QooutDailyUpdateScheduler.clearDownloadedNotice(c);file(c).delete();prefs(c).edit().clear().commit();}
            else prefs(c).edit().putString("status","USER_PAUSED").commit();
            new Handler(Looper.getMainLooper()).post(done);
        });
    }
    @Override public IBinder onBind(Intent i){return null;}
    @Override public int onStartCommand(Intent intent,int flags,int startId) {
        NotificationManager nm=(NotificationManager)getSystemService(NOTIFICATION_SERVICE);
        if(Build.VERSION.SDK_INT>=26)nm.createNotificationChannel(new NotificationChannel("qoout_transfer_v1","تنزيل التحديث",NotificationManager.IMPORTANCE_LOW));
        Notification.Builder b=Build.VERSION.SDK_INT>=26?new Notification.Builder(this,"qoout_transfer_v1"):new Notification.Builder(this);
        Intent open=getPackageManager().getLaunchIntentForPackage(getPackageName());
        b.setSmallIcon(R.drawable.ic_stat_qoout).setContentTitle("تنزيل تحديث قُوت").setOngoing(true);
        if(open!=null)b.setContentIntent(PendingIntent.getActivity(this,84,open,PendingIntent.FLAG_UPDATE_CURRENT|PendingIntent.FLAG_IMMUTABLE));
        startForeground(184084,b.build());
        final String action=intent==null?"pause":intent.getAction();
        final String url=intent==null?null:intent.getStringExtra("url");
        IO.execute(()->{
            try {
                if("cancel".equals(action)) {
                    if(file(this).exists() && !file(this).delete())throw new IOException("Cannot delete partial APK");
                    prefs(this).edit().clear().commit();return;
                }
                if("pause".equals(action)){prefs(this).edit().putString("status","USER_PAUSED").commit();return;}
                if("start".equals(action)) {
                    QooutDailyUpdateScheduler.clearDownloadedNotice(this);
                    if(file(this).exists()&&!file(this).delete())throw new IOException("Cannot replace APK");
                    prefs(this).edit().clear().putString("url",url).putString("status","PENDING").commit();
                }
                stopped=false;running=true;
                download();
            } catch(Exception e) { prefs(this).edit().putString("status",stopped?"USER_PAUSED":"FAILED").commit(); }
            finally {HttpURLConnection current=connection;if(current!=null)current.disconnect();running=false;connection=null; stopForeground(true);stopSelf(startId);}
        });
        return START_NOT_STICKY;
    }
    private void download() throws Exception {
        File f=file(this);f.getParentFile().mkdirs();
        android.content.SharedPreferences p=prefs(this);
        long offset=f.length();
        String source=p.getString("url","");
        String savedValidator=p.getString("validator","");
        if(offset>0 && savedValidator.isEmpty()) offset=0;
        HttpURLConnection c=open(source,offset,savedValidator);connection=c;
        int code=c.getResponseCode();
        if(offset>0 && code==200) offset=0;
        else if(offset>0 && code!=206) {c.disconnect();offset=0;c=open(source,0,"");connection=c;code=c.getResponseCode();}
        long total=UpdateTransferPolicy.total(offset,code,c.getHeaderField("Content-Range"),c.getContentLengthLong());
        if(total>1024L*1024*1024)throw new IOException("APK too large");
        String validator=c.getHeaderField("ETag");
        if(validator==null || validator.startsWith("W/"))validator=c.getHeaderField("Last-Modified");
        p.edit().putString("validator",validator==null?"":validator).putLong("total",total).putString("status","RUNNING").commit();
        long received=offset;
        try(InputStream in=c.getInputStream();FileOutputStream out=new FileOutputStream(f,offset>0)) {
            byte[] buf=new byte[65536];int n;
            while(!stopped && (n=in.read(buf))!=-1) {out.write(buf,0,n);received+=n;if(received>1024L*1024*1024)throw new IOException("APK too large");}
            out.flush();out.getFD().sync();
        } finally {c.disconnect();}
        if(stopped){p.edit().putString("status","USER_PAUSED").commit();return;}
        if(total>0 && f.length()!=total)throw new EOFException("Incomplete APK");
        String expectedHash = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                .getString("flutter.qoout_download_expected_sha256", "");
        if (expectedHash == null || !QooutDailyUpdateScheduler.matchesHash(f, expectedHash)) {
            if (!f.delete()) throw new IOException("Cannot discard invalid APK");
            throw new IOException("APK SHA-256 mismatch");
        }
        p.edit().putString("status","SUCCESSFUL").putLong("total",f.length()).commit();
        QooutDailyUpdateScheduler.downloadCompleted(this, f);
    }
    private HttpURLConnection open(String source,long offset,String validator)throws Exception {
        // Follow HTTPS redirects explicitly so an update never downgrades to HTTP.
        for(int redirects=0;redirects<10;redirects++) {
            URL u=new URL(source);if(!"https".equals(u.getProtocol()))throw new IOException("HTTPS required");
            HttpURLConnection c=(HttpURLConnection)u.openConnection();connection=c;
            c.setInstanceFollowRedirects(false);c.setConnectTimeout(20000);c.setReadTimeout(20000);
            c.setRequestProperty("Accept-Encoding","identity");
            if(offset>0 && !validator.isEmpty()){c.setRequestProperty("Range","bytes="+offset+"-");c.setRequestProperty("If-Range",validator);}

            int code=c.getResponseCode();
            if(code>=300 && code<400){String loc=c.getHeaderField("Location");c.disconnect();source=new URL(u,loc).toString();continue;}
            return c;
        }
        throw new IOException("Too many redirects");
    }
    @Override public void onTimeout(int startId, int fgsType) {
        stopped=true; HttpURLConnection c=connection; if(c!=null)c.disconnect();
        prefs(this).edit().putString("status","USER_PAUSED").commit();
        stopForeground(true);stopSelf();
    }
    @Override public void onDestroy(){super.onDestroy();}
}
