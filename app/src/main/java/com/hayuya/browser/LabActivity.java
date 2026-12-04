package com.hayuya.browser;

import android.app.Activity;
import android.content.ContentValues;
import android.net.Uri;
import android.os.Bundle;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.Gravity;
import android.view.WindowInsets;
import android.webkit.*;
import android.widget.*;
import java.io.*;

public final class LabActivity extends Activity {
    private WebView web;
    private TextView status;
    private Button execute,capture,save;
    private boolean ready=false, installed=false;
    private boolean busy=false;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private String readAsset(String name)throws IOException{
        try(InputStream in=getAssets().open(name);ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] b=new byte[4096];int n;while((n=in.read(b))!=-1)out.write(b,0,n);return out.toString("UTF-8");
        }
    }
    private void setBusy(boolean value){busy=value;execute.setEnabled(ready&&!value);capture.setEnabled(installed&&!value);save.setEnabled(installed&&!value);}
    @Override public void onCreate(Bundle saved){super.onCreate(saved);
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);
        root.setOnApplyWindowInsetsListener((v,i)->{
            if(android.os.Build.VERSION.SDK_INT>=30){android.graphics.Insets x=i.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());v.setPadding(x.left,x.top,x.right,x.bottom);}
            else v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());
            return i;
        });
        Button back=new Button(this);back.setText("BACK TO BROWSER");back.setOnClickListener(v->finish());root.addView(back);
        web=new WebView(this);root.addView(web,new LinearLayout.LayoutParams(-1,0,1));
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setBlockNetworkLoads(true);
        web.getSettings().setAllowFileAccess(false);web.getSettings().setAllowContentAccess(false);
        web.getSettings().setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){return true;}
            @Override public WebResourceResponse shouldInterceptRequest(WebView w,WebResourceRequest r){return new WebResourceResponse("text/plain","UTF-8",new ByteArrayInputStream(new byte[0]));}
            @Override public void onPageFinished(WebView w,String url){
                if(!"https://hayuya.invalid/lab".equals(url))return;
                ready=true;installed=false;status.setText("JavaScript ready · press EXECUTE");setBusy(false);
                if(getIntent().getBooleanExtra("execute",false))executeHook();
            }
        });
        // Original download3DH creates a blob anchor. Ignore that event in the lab;
        // the explicit native adapter validates and saves the exact same captured bytes.
        web.setDownloadListener((url,ua,d,m,l)->{});
        status=new TextView(this);status.setPadding(16,12,16,12);status.setText("Initializing offline developer engine…");root.addView(status);
        LinearLayout controls=new LinearLayout(this);controls.setGravity(Gravity.CENTER);
        execute=new Button(this);execute.setText("EXECUTE");execute.setOnClickListener(v->executeHook());root.addView(execute);
        capture=new Button(this);capture.setText("CAPTURE MODEL");capture.setOnClickListener(v->captureModel());
        save=new Button(this);save.setText("DOWNLOAD GLB");save.setOnClickListener(v->downloadModel());
        controls.addView(capture,new LinearLayout.LayoutParams(0,-2,1));controls.addView(save,new LinearLayout.LayoutParams(0,-2,1));root.addView(controls);
        setContentView(root);root.requestApplyInsets();setBusy(true);
        try{
            String html="<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'none'; base-uri 'none'; form-action 'none'\"><style>body{background:#151922;color:white;font:16px sans-serif;padding:20px}svg{width:100%;max-height:230px}small{color:#aab1bf}</style><h2>HAYUYA · Offline GLB Lab</h2><small>Original hook test on a bundled, app-owned triangle. Network blocked.</small><svg viewBox='0 0 260 200'><path d='M130 25L225 175H35Z' fill='#576cda' stroke='#b4c1ff' stroke-width='3'/></svg><p>Press EXECUTE to install the hook, capture the sample, then download the validated GLB to Downloads/HAYUYA.</p><script>"+readAsset("glb-lab.js")+"</script>";
            web.loadDataWithBaseURL("https://hayuya.invalid/lab",html,"text/html","UTF-8",null);
        }catch(IOException e){status.setText("Lab assets missing");}
    }
    private void executeHook(){
        if(busy||!ready||!"https://hayuya.invalid/lab".equals(web.getUrl()))return;
        setBusy(true);status.setText("Executing GLB Hook V2…");
        try{
            String script=readAsset("glb-hook-v2.js");
            web.evaluateJavascript(script+"\n;Boolean(window.__GLB_HOOK_V2__ && typeof window.models3DH==='function' && typeof window.download3DH==='function' && typeof window.scan3DHResources==='function')",result->{
                if(isDestroyed()||isFinishing())return;
                installed="true".equals(result);status.setText(installed?"[3DH] GLB Capture V2 READY":"Hook execution failed");setBusy(false);
            });
        }catch(IOException e){status.setText("Hook asset missing");setBusy(false);}
    }
    private void captureModel(){if(busy||!installed)return;setBusy(true);status.setText("Capturing bundled sample…");
        web.evaluateJavascript("loadLabModel(); setTimeout(()=>labCaptureModel(),100); true",r->pollCapture(0));
    }
    private void pollCapture(int n){
        if(isFinishing()||isDestroyed())return;
        web.evaluateJavascript("JSON.stringify(window.labCapture)",r->{
            try{String value=String.valueOf(new org.json.JSONTokener(r).nextValue());
                if(!"null".equals(value)){org.json.JSONArray a=new org.json.JSONArray(value);status.setText(a.length()+" model(s) captured · "+(a.length()>0?a.getJSONObject(a.length()-1).optLong("size"):0)+" bytes");setBusy(false);return;}
            }catch(Exception ignored){}
            if(n>=30){status.setText("Capture timed out");setBusy(false);}else handler.postDelayed(()->pollCapture(n+1),200);
        });
    }
    private void downloadModel(){if(busy||!installed)return;setBusy(true);status.setText("Preparing native GLB download…");web.evaluateJavascript("labPrepareDownload();true",r->pollDownload(0));}
    private void pollDownload(int n){
        if(isFinishing()||isDestroyed())return;
        web.evaluateJavascript("window.labDownload",r->{
            if(r==null||"null".equals(r)){if(n>=30){status.setText("Download timed out");setBusy(false);}else handler.postDelayed(()->pollDownload(n+1),200);return;}
            try{
                String encoded=String.valueOf(new org.json.JSONTokener(r).nextValue());
                if("ERROR".equals(encoded)||encoded.length()>6*1024*1024)throw new IOException();
                byte[] bytes=Base64.decode(encoded,Base64.DEFAULT);
                web.evaluateJavascript("window.labDownload=null",null);
                new Thread(()->saveBytes(bytes)).start();
            }catch(Exception e){status.setText("No valid capture. Capture Model first.");setBusy(false);}
        });
    }
    private void saveBytes(byte[] bytes){
        Uri out=null;String result;
        try{
            GlbValidator.validate(new ByteArrayInputStream(bytes));
            ContentValues v=new ContentValues();v.put(MediaStore.Downloads.DISPLAY_NAME,"hayuya-lab-"+System.currentTimeMillis()+".glb");v.put(MediaStore.Downloads.MIME_TYPE,"model/gltf-binary");v.put(MediaStore.Downloads.RELATIVE_PATH,Environment.DIRECTORY_DOWNLOADS+"/HAYUYA");v.put(MediaStore.Downloads.IS_PENDING,1);
            out=getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI,v);
            if(out==null)throw new IOException();
            try(OutputStream stream=getContentResolver().openOutputStream(out)){if(stream==null)throw new IOException();stream.write(bytes);}
            ContentValues done=new ContentValues();done.put(MediaStore.Downloads.IS_PENDING,0);
            if(getContentResolver().update(out,done,null,null)!=1)throw new IOException();
            result="Saved validated GLB · Downloads/HAYUYA";
        }catch(Exception e){if(out!=null)getContentResolver().delete(out,null,null);result="GLB validation or save failed";}
        final String message=result;runOnUiThread(()->{if(!isDestroyed()){status.setText(message);setBusy(false);}});
    }
    @Override protected void onDestroy(){handler.removeCallbacksAndMessages(null);if(web!=null){web.stopLoading();web.destroy();}super.onDestroy();}
}
