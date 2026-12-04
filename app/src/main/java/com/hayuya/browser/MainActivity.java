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
    private static final String TEST_URL="https://hayuya.invalid/execute-test";
    private boolean localTestRequested=false;
    private static final String HOME="https://studio.tripo3d.ai/";
    private WebView web; private TextView status; private EditText address; private Button download;
    private Button execute,capture;
    private boolean pageReady=false, executing=false, consoleActive=false;
    private String developerScript="({title:document.title, url:location.href, ready:document.readyState})";
    private String developerResult="No execution yet.";
    private final java.util.ArrayDeque<String> developerLogs=new java.util.ArrayDeque<>();
    private TextView jsIndicator; private String lastDiagnostic="Waiting for page"; private int pageGeneration=0;
    private Uri pending; private String pendingName; private long job=-1; private boolean validating=false;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final Runnable poll=new Runnable(){ public void run(){ checkJob(); inspectPage(); handler.postDelayed(this,1500); }};
    private boolean https(Uri u){ return u!=null && "https".equalsIgnoreCase(u.getScheme()) && u.getHost()!=null && u.getUserInfo()==null; }
    private void state(String s){status.setText(s); download.setEnabled(job<0 && !validating && (!localTestRequested || (pageReady&&!executing)));download.setText("DOWNLOAD");}
    private Button button(String label, View.OnClickListener listener){Button b=new Button(this); b.setText(label); b.setOnClickListener(listener); return b;}
    private int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
    private Button toolbarButton(String label,String description,View.OnClickListener listener){Button b=button(label,listener);b.setContentDescription(description);b.setTextSize(18);b.setMinWidth(0);b.setMinimumWidth(0);b.setMinHeight(0);b.setMinimumHeight(0);b.setPadding(0,0,0,0);b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff363941));b.setLayoutParams(new LinearLayout.LayoutParams(dp(44),dp(48)));return b;}
    private void navigate(){Uri u=Uri.parse(address.getText().toString().trim());if(https(u)){localTestRequested=false;web.loadUrl(u.toString());address.clearFocus();((android.view.inputmethod.InputMethodManager)getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(address.getWindowToken(),0);}else state("Enter an HTTPS address.");}
    private boolean studio(){Uri u=Uri.parse(web.getUrl()==null?"":web.getUrl());return https(u)&&"studio.tripo3d.ai".equalsIgnoreCase(u.getHost());}
    private String exportScript;
    private String loadExportScript(){
        try(InputStream in=getAssets().open("hayuya-export.js");ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] buf=new byte[4096];int n;while((n=in.read(buf))!=-1)out.write(buf,0,n);
            return out.toString("UTF-8");
        }catch(IOException e){return null;}
    }
    private String scriptCall(String expression){return "(()=>{const helper="+exportScript+";return "+expression+";})()";}
    private void inspectPage(){
        if(web==null||jsIndicator==null)return;
        if(!studio()){jsIndicator.setText(pageReady?"JS: ON":"JS: waiting");return;}
        if(exportScript==null){jsIndicator.setText("JS: module missing");return;}
        final int generation=pageGeneration;
        web.evaluateJavascript(scriptCall("JSON.stringify(helper.inspect())"),value->{
            if(generation!=pageGeneration||!studio())return;
            try{Object parsed=new org.json.JSONTokener(value).nextValue();org.json.JSONObject info=new org.json.JSONObject(String.valueOf(parsed));
                lastDiagnostic="Page: "+info.optString("ready")+"\nCanvas: "+info.optInt("canvas")+"\nVisible export controls: "+info.optInt("exportControls");
                jsIndicator.setText("JS: ON · "+info.optInt("exportControls")+" export");
            }catch(Exception e){jsIndicator.setText("JS: waiting");}
        });
    }
    private void refreshExecute(){if(execute!=null)execute.setEnabled(pageReady&&!executing);if(capture!=null)capture.setEnabled(pageReady&&!executing);if(download!=null)download.setEnabled(job<0&&!validating&&(!localTestRequested||(pageReady&&!executing)));}
    private void editDeveloperScript(){
        EditText editor=new EditText(this);editor.setTypeface(android.graphics.Typeface.MONOSPACE);editor.setTextSize(13);
        editor.setGravity(Gravity.TOP|Gravity.LEFT);editor.setMinLines(7);editor.setMaxLines(14);
        editor.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE|android.text.InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        editor.setText(developerScript);
        new AlertDialog.Builder(this).setTitle("Developer JavaScript").setMessage("Session script. Runs in the active HTTPS page only when you press EXECUTE. Use code you trust on pages you are authorized to test.")
            .setView(editor).setNegativeButton("Cancel",null).setPositiveButton("Save script",(d,w)->{
                String next=editor.getText().toString();if(next.trim().isEmpty()||next.length()>262144){state("Script must contain 1–262144 characters.");return;}
                developerScript=next;state("Script saved for this browser session.");
            }).show();
    }
    private void showDeveloperOutput(){
        StringBuilder b=new StringBuilder(developerResult);
        for(String line:developerLogs)b.append("\n").append(line);
        TextView output=new TextView(this);output.setTextIsSelectable(true);output.setTypeface(android.graphics.Typeface.MONOSPACE);output.setTextSize(12);output.setPadding(dp(12),dp(8),dp(12),dp(8));output.setText(b.toString());
        ScrollView scroll=new ScrollView(this);scroll.addView(output);
        new AlertDialog.Builder(this).setTitle("Developer output").setView(scroll).setPositiveButton("Close",null).show();
    }
    private void requestExecution(){
        if(!pageReady||executing||web==null)return;
        String url=web.getUrl();if(url==null||!https(Uri.parse(url)))return;
        final int generation=pageGeneration;final String script=developerScript;
        new AlertDialog.Builder(this).setTitle("Execute JavaScript").setMessage("Run your session script in the active page?\n"+Uri.parse(url).getHost()+"\nScripts may modify the page. Only run trusted code.")
            .setNegativeButton("Cancel",null).setPositiveButton("Execute",(d,w)->{
                if(!pageReady||executing||generation!=pageGeneration||!url.equals(web.getUrl())){state("Page changed. Execute again.");return;}
                executing=true;consoleActive=true;developerLogs.clear();developerResult="Executing…";refreshExecute();
                // Evaluate source directly in the current main frame, without eval or a new WebView.
                web.evaluateJavascript(script,result->{
                    if(isFinishing()||isDestroyed()||generation!=pageGeneration)return;
                    executing=false;refreshExecute();
                    String value=result==null?"null":result;
                    developerResult="Evaluation callback: "+(value.length()>8192?value.substring(0,8192)+"…":value);
                    state("JavaScript callback received. Open Developer output for details.");
                });
            }).show();
    }
    private void captureStatus(){
        if(!pageReady||executing||web==null)return;
        final int generation=pageGeneration;
        final String url=web.getUrl();
        if(url==null||!https(Uri.parse(url)))return;
        executing=true;consoleActive=true;refreshExecute();
        try(InputStream in=getAssets().open("models-status.js");ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] bytes=new byte[4096];int n;while((n=in.read(bytes))!=-1)out.write(bytes,0,n);
            web.evaluateJavascript(out.toString("UTF-8"),result->{
                if(isDestroyed()||isFinishing()||generation!=pageGeneration)return;
                executing=false;refreshExecute();
                if(!url.equals(web.getUrl()))return;
                try{
                    org.json.JSONObject info=new org.json.JSONObject(result);
                    String code=info.optString("status");
                    int count=info.optInt("count");
                    developerResult="models3DH(): "+code+" · "+count+" model(s)";
                    state("ok".equals(code)?count+" model(s) already registered":"not-installed".equals(code)?"models3DH() not installed in this page":"Model query failed. See Developer output.");
                }catch(Exception e){developerResult="models3DH(): invalid callback";state("Model query failed.");}
            });
        }catch(IOException e){executing=false;refreshExecute();state("Model status module missing.");}
    }
    private void showMenu(View anchor){
        PopupMenu menu=new PopupMenu(this,anchor);
        menu.getMenu().add("Active page JS test");menu.getMenu().add("Edit JavaScript");menu.getMenu().add("Developer output");menu.getMenu().add("Offline GLB Capture Lab");menu.getMenu().add("Refresh");menu.getMenu().add("JavaScript diagnostics");menu.getMenu().add("Open in system browser");
        menu.setOnMenuItemClickListener(item->{String label=item.getTitle().toString();
            if(label.equals("Active page JS test"))openExecutionTest();
            else if(label.equals("Edit JavaScript"))editDeveloperScript();
            else if(label.equals("Developer output"))showDeveloperOutput();
            else if(label.equals("Offline GLB Capture Lab"))startActivity(new Intent(this,LabActivity.class));
            else if(label.equals("Refresh")){if(localTestRequested&&TEST_URL.equals(web.getUrl()))openExecutionTest();else web.reload();}
            else if(label.equals("JavaScript diagnostics"))new AlertDialog.Builder(this).setTitle("Page diagnostics").setMessage(lastDiagnostic+"\n\nRead-only. Runs while browser is open.").setPositiveButton("OK",null).show();
            else try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(web.getUrl()==null?HOME:web.getUrl())));}catch(Exception e){state("No external browser available.");}
            return true;});menu.show();
    }
    private void openExecutionTest(){
        try(InputStream in=getAssets().open("execution-test.html");ByteArrayOutputStream out=new ByteArrayOutputStream()){
            byte[] bytes=new byte[4096];int n;while((n=in.read(bytes))!=-1)out.write(bytes,0,n);
            localTestRequested=true;
            web.loadDataWithBaseURL(TEST_URL,out.toString("UTF-8"),"text/html","UTF-8",null);
        }catch(IOException e){localTestRequested=false;state("Test page missing.");}
    }
    private void runDownloadTest(){
        if(!pageReady||executing||!localTestRequested||!TEST_URL.equals(web.getUrl()))return;
        final int generation=pageGeneration;
        executing=true;consoleActive=true;refreshExecute();
        web.evaluateJavascript("download3DH()",result->{
            if(isDestroyed()||isFinishing()||generation!=pageGeneration)return;
            executing=false;refreshExecute();
            if(!localTestRequested||!TEST_URL.equals(web.getUrl()))return;
            developerResult="download3DH() callback: "+result;
            state(result!=null&&result.matches("[1-9][0-9]*")?"Test function executed · "+result+" call(s). No file saved.":"Test function did not return the expected count.");
        });
    }
    private void downloadAction(){
        if(localTestRequested&&TEST_URL.equals(web.getUrl())){runDownloadTest();return;}
        if(job>=0||validating)return;
        if(pending!=null){confirm();return;}
        state("No offered GLB. For download3DH(), open the offline GLB lab.");
    }
    @Override public void onCreate(Bundle saved){super.onCreate(saved);exportScript=loadExportScript();
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);
        root.setOnApplyWindowInsetsListener((view,insets)->{
            if(Build.VERSION.SDK_INT>=30){android.graphics.Insets p=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());view.setPadding(p.left,p.top,p.right,p.bottom);}
            else view.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            return insets;
        });
        LinearLayout bar=new LinearLayout(this);bar.setGravity(Gravity.CENTER_VERTICAL); address=new EditText(this);address.setSingleLine();address.setTextSize(14);address.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);address.setText(HOME);
        bar.setPadding(dp(4),0,dp(4),0);
        address.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_GO);
        address.setOnEditorActionListener((v,action,event)->{if(action==android.view.inputmethod.EditorInfo.IME_ACTION_GO){navigate();return true;}return false;});
        bar.addView(toolbarButton("‹","Back",v->{if(web.canGoBack()){localTestRequested=false;web.goBack();}}));bar.addView(address,new LinearLayout.LayoutParams(0,dp(48),1));
        bar.addView(toolbarButton("→","Go to address",v->navigate()));bar.addView(toolbarButton("⋮","Browser menu",v->showMenu(v)));root.addView(bar);
        web=new WebView(this);root.addView(web,new LinearLayout.LayoutParams(-1,0,1));
        web.getSettings().setJavaScriptEnabled(true);web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setAllowFileAccess(false);web.getSettings().setAllowContentAccess(false);
        web.getSettings().setMixedContentMode(WebSettings.MIXED_CONTENT_NEVER_ALLOW);
        web.getSettings().setSafeBrowsingEnabled(true);
        web.setWebChromeClient(new WebChromeClient(){
            @Override public boolean onConsoleMessage(ConsoleMessage message){
                if(consoleActive){
                    String line=message.messageLevel()+": "+message.message();
                    if(line.length()>2048)line=line.substring(0,2048)+"…";
                    if(developerLogs.size()>=100)developerLogs.removeFirst();
                    developerLogs.addLast(line);
                }
                return true;
            }
        });
        web.setWebViewClient(new WebViewClient(){
            @Override public boolean shouldOverrideUrlLoading(WebView w,WebResourceRequest r){return !https(r.getUrl());}
            @Override public void onPageStarted(WebView w,String url,android.graphics.Bitmap icon){if(!TEST_URL.equals(url))localTestRequested=false;pageGeneration++;pageReady=false;executing=false;consoleActive=false;developerLogs.clear();developerResult="Page changed; previous JavaScript context was discarded.";refreshExecute();address.setText(url);pending=null;pendingName=null;if(job<0)state("Use the website's official GLB export.");}
            @Override public void onPageFinished(WebView w,String url){if(url.equals(w.getUrl())){pageReady=https(Uri.parse(url));refreshExecute();}inspectPage();}
        });
        // Only standard download events emitted by the web page. No resource interception, JS hooks, cookie copying, or private API calls.
        web.setDownloadListener((url,ua,disposition,mime,length)->{
            Uri u=Uri.parse(url);String name=URLUtil.guessFileName(url,disposition,mime);
            boolean glb=name.toLowerCase(Locale.ROOT).endsWith(".glb")||"model/gltf-binary".equalsIgnoreCase(mime);
            if(!https(u)||!glb||length>GlbValidator.MAX_BYTES){state("Unsupported download. Use the site's official export in your browser.");return;}
            pending=u;pendingName=safeName(name);state("GLB download offered: "+pendingName);
        });
        LinearLayout footer=new LinearLayout(this);footer.setGravity(Gravity.CENTER_VERTICAL);footer.setPadding(8,0,8,0);
        LinearLayout labels=new LinearLayout(this);labels.setOrientation(LinearLayout.VERTICAL);status=new TextView(this);status.setTextSize(12);status.setMaxLines(2);labels.addView(status);
        jsIndicator=new TextView(this);jsIndicator.setTextSize(11);jsIndicator.setText("JS: waiting");labels.addView(jsIndicator);footer.addView(labels,new LinearLayout.LayoutParams(0,-2,1));
        execute=button("EXECUTE",v->requestExecution());execute.setEnabled(false);
        execute.setTextSize(11);
        capture=button("CAPTURE",v->captureStatus());capture.setEnabled(false);capture.setTextSize(11);
        LinearLayout developerBar=new LinearLayout(this);
        developerBar.addView(execute,new LinearLayout.LayoutParams(0,-2,1));
        developerBar.addView(capture,new LinearLayout.LayoutParams(0,-2,1));
        root.addView(developerBar);
        download=button("DOWNLOAD",v->downloadAction());download.setTextSize(12);download.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff4656bd));footer.addView(download);root.addView(footer);
        setContentView(root);root.requestApplyInsets(); job=getPreferences(0).getLong("job",-1);state(job<0?"Use the website's official GLB export.":"Checking download…");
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
