package com.hayuya.browser;
import android.app.*;
import android.content.*;
import android.database.Cursor;
import android.net.Uri;
import android.os.*;
import android.provider.MediaStore;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.util.Locale;

public class MainActivity extends Activity {
    private static final String HOME="https://studio.tripo3d.ai/";
    private WebView web; private TextView status; private EditText address; private Button download;
    private Uri pending; private String pendingName; private long job=-1; private boolean validating=false;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final Runnable poll=new Runnable(){ public void run(){ checkJob(); handler.postDelayed(this,1500); }};
    private boolean https(Uri u){ return u!=null && "https".equalsIgnoreCase(u.getScheme()) && u.getHost()!=null && u.getUserInfo()==null; }
    private void state(String s){status.setText(s); download.setEnabled(pending!=null && job<0 && !validating);}
    private Button button(String label, View.OnClickListener listener){Button b=new Button(this); b.setText(label); b.setOnClickListener(listener); return b;}
    @Override public void onCreate(Bundle saved){super.onCreate(saved);
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);
        LinearLayout bar=new LinearLayout(this); address=new EditText(this);address.setSingleLine();address.setText(HOME);
        bar.addView(button("←",v->{if(web.canGoBack())web.goBack();}));bar.addView(address,new LinearLayout.LayoutParams(0,-2,1));
        bar.addView(button("Go",v->{Uri u=Uri.parse(address.getText().toString().trim());if(https(u))web.loadUrl(u.toString());else state("Enter an HTTPS address.");}));root.addView(bar);
        web=new WebView(this);root.addView(web,new LinearLayout.LayoutParams(-1,0,1));
        web.getSettings().setJavaScriptEnabled(true);web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setAllowFileAccess(false);web.getSettings().setAllowContentAccess(false);
        web.getSettings().setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.getSettings().setSafeBrowsingEnabled(true);
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){return !https(r.getUrl());}
            @Override public void onPageStarted(WebView w,String url,android.graphics.Bitmap icon){address.setText(url);pending=null;pendingName=null;if(job<0)state("Use the website's official GLB export.");}
        });
        // Only standard download events emitted by the web page. No resource interception, JS hooks, cookie copying, or private API calls.
        web.setDownloadListener((url,ua,disposition,mime,length)->{
            Uri u=Uri.parse(url);String name=URLUtil.guessFileName(url,disposition,mime);
            boolean glb=name.toLowerCase(Locale.ROOT).endsWith(".glb")||"model/gltf-binary".equalsIgnoreCase(mime);
            if(!https(u)||!glb||length>GlbValidator.MAX_BYTES){state("Unsupported download. Use the site's official export in your browser.");return;}
            pending=u;pendingName=safeName(name);state("GLB download offered: "+pendingName);
        });
        status=new TextView(this);status.setPadding(16,8,16,8);root.addView(status);
        download=button("DOWNLOAD GLB",v->confirm());root.addView(download);
        root.addView(button("Open in system browser",v->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(web.getUrl()==null?HOME:web.getUrl())));}catch(Exception e){state("No external browser available.");}}));
        setContentView(root); job=getPreferences(0).getLong("job",-1);state(job<0?"Use the website's official GLB export.":"Checking download…");
        if(saved==null || web.restoreState(saved)==null)web.loadUrl(HOME);
    }
    private static String safeName(String n){String s=n.replaceAll("[^A-Za-z0-9._-]","_");if(s.length()>100)s=s.substring(0,100);if(!s.toLowerCase(Locale.ROOT).endsWith(".glb"))s+=".glb";return "hayuya-"+s;}
    private void confirm(){if(pending==null||job>=0)return;final Uri uri=pending;final String name=pendingName;
        new AlertDialog.Builder(this).setTitle("Download GLB").setMessage("Save this offered export from "+uri.getHost()+"?\n"+name).setNegativeButton("Cancel",null).setPositiveButton("Download",(d,w)->{
            try{DownloadManager.Request r=new DownloadManager.Request(uri).setTitle(name).setMimeType("model/gltf-binary").setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE).setDestinationInExternalFilesDir(this,Environment.DIRECTORY_DOWNLOADS,"stage-"+System.currentTimeMillis()+".glb");
                job=((DownloadManager)getSystemService(DOWNLOAD_SERVICE)).enqueue(r);getPreferences(0).edit().putLong("job",job).putString("name",name).apply();pending=null;state("Downloading…");
            }catch(Exception e){state("Unable to start download.");}
        }).show();}
    private void checkJob(){if(job<0||validating)return;DownloadManager dm=(DownloadManager)getSystemService(DOWNLOAD_SERVICE);long id=job;
        try(Cursor c=dm.query(new DownloadManager.Query().setFilterById(id))){if(c==null||!c.moveToFirst()){finishJob("Download not found.");return;}
            int s=c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS));
            if(s==DownloadManager.STATUS_FAILED){dm.remove(id);finishJob("Download failed. Try official export in system browser.");}
            else if(s==DownloadManager.STATUS_SUCCESSFUL){validating=true;state("Checking GLB…");String name=getPreferences(0).getString("name","hayuya-model.glb");new Thread(()->publish(dm,id,name)).start();}
        }catch(Exception e){state("Unable to check download.");}}
    private void publish(DownloadManager dm,long id,String name){Uri out=null;String result;
        try{Uri source=dm.getUriForDownloadedFile(id);if(source==null)throw new IOException("No downloaded file");
            try(InputStream in=getContentResolver().openInputStream(source)){if(in==null)throw new IOException();GlbValidator.validate(in);}
            ContentValues values=new ContentValues();values.put(MediaStore.Downloads.DISPLAY_NAME,name);values.put(MediaStore.Downloads.MIME_TYPE,"model/gltf-binary");values.put(MediaStore.Downloads.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS+"/HAYUYA");values.put(MediaStore.Downloads.IS_PENDING,1);
            out=getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,values);if(out==null)throw new IOException();
            try(InputStream in=getContentResolver().openInputStream(source);OutputStream dest=getContentResolver().openOutputStream(out)){if(in==null||dest==null)throw new IOException();byte[] buf=new byte[65536];int n;while((n=in.read(buf))!=-1)dest.write(buf,0,n);}
            ContentValues done=new ContentValues();done.put(MediaStore.Downloads.IS_PENDING,0);if(getContentResolver().update(out,done,null,null)!=1)throw new IOException();result="Saved to Downloads/HAYUYA";
        }catch(Exception e){if(out!=null)getContentResolver().delete(out,null,null);result="Export failed or is not a structurally valid GLB.";}
        dm.remove(id);final String message=result;runOnUiThread(()->finishJob(message));}
    private void finishJob(String text){job=-1;validating=false;getPreferences(0).edit().remove("job").remove("name").apply();state(text);}
    @Override protected void onResume(){super.onResume();handler.post(poll);}
    @Override protected void onPause(){handler.removeCallbacks(poll);super.onPause();}
    @Override protected void onSaveInstanceState(Bundle b){web.saveState(b);super.onSaveInstanceState(b);}
    @Override public void onBackPressed(){if(web.canGoBack())web.goBack();else super.onBackPressed();}
}
