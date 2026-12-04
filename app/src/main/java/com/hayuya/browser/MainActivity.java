package com.hayuya.browser;
import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import android.view.*;
import android.webkit.*;
import android.widget.*;
import java.io.*;

public class MainActivity extends Activity {
    private static final String TEST_URL="https://hayuya.invalid/execute-test";
    private boolean localTestRequested=false;
    private static final String HOME="https://hayuya.invalid/home";
    private WebView web; private TextView status; private EditText address;
    private Button execute,capture;
    private boolean pageReady=false, executing=false, consoleActive=false;
    private String developerScript="({title:document.title, url:location.href, ready:document.readyState})";
    private String developerResult="No execution yet.";
    private final java.util.ArrayDeque<String> developerLogs=new java.util.ArrayDeque<>();
    private TextView jsIndicator; private String lastDiagnostic="Waiting for page"; private int pageGeneration=0;
    private final Handler handler=new Handler(Looper.getMainLooper());
    private final Runnable poll=new Runnable(){ public void run(){ inspectPage(); handler.postDelayed(this,1500); }};
    private boolean https(Uri u){ return u!=null && "https".equalsIgnoreCase(u.getScheme()) && u.getHost()!=null && u.getUserInfo()==null; }
    private void state(String s){status.setText(s);}
    private Button button(String label, View.OnClickListener listener){Button b=new Button(this); b.setText(label); b.setOnClickListener(listener); return b;}
    private int dp(int n){return Math.round(n*getResources().getDisplayMetrics().density);}
    private Button toolbarButton(String label,String description,View.OnClickListener listener){Button b=button(label,listener);b.setContentDescription(description);b.setTextSize(18);b.setMinWidth(0);b.setMinimumWidth(0);b.setMinHeight(0);b.setMinimumHeight(0);b.setPadding(0,0,0,0);b.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff363941));b.setLayoutParams(new LinearLayout.LayoutParams(dp(44),dp(48)));return b;}
    private void navigate(){Uri u=Uri.parse(address.getText().toString().trim());if(https(u)){localTestRequested=false;if(HOME.equals(u.toString()))openHome();else web.loadUrl(u.toString());address.clearFocus();((android.view.inputmethod.InputMethodManager)getSystemService(INPUT_METHOD_SERVICE)).hideSoftInputFromWindow(address.getWindowToken(),0);}else state("Enter an HTTPS address.");}
    private void inspectPage(){
        if(web==null||jsIndicator==null)return;
        if(!pageReady){jsIndicator.setText("JS: waiting");return;}
        final int generation=pageGeneration;
        web.evaluateJavascript("JSON.stringify({ready:document.readyState,canvas:document.querySelectorAll('canvas').length})",value->{
            if(generation!=pageGeneration||!pageReady||isDestroyed())return;
            try{Object parsed=new org.json.JSONTokener(value).nextValue();org.json.JSONObject info=new org.json.JSONObject(String.valueOf(parsed));
                lastDiagnostic="Page: "+info.optString("ready")+"\nCanvas: "+info.optInt("canvas");
                jsIndicator.setText("JS: ON");
            }catch(Exception e){jsIndicator.setText("JS: waiting");}
        });
    }
    private void refreshExecute(){if(execute!=null)execute.setEnabled(pageReady&&!executing);if(capture!=null)capture.setEnabled(pageReady&&!executing);}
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
        menu.getMenu().add("Home");menu.getMenu().add("Active page JS test");menu.getMenu().add("Edit JavaScript");menu.getMenu().add("Developer output");menu.getMenu().add("Offline GLB Capture Lab");menu.getMenu().add("Refresh");menu.getMenu().add("JavaScript diagnostics");menu.getMenu().add("Open in system browser");
        menu.setOnMenuItemClickListener(item->{String label=item.getTitle().toString();
            if(label.equals("Home"))openHome();
            else if(label.equals("Active page JS test"))openExecutionTest();
            else if(label.equals("Edit JavaScript"))editDeveloperScript();
            else if(label.equals("Developer output"))showDeveloperOutput();
            else if(label.equals("Offline GLB Capture Lab"))startActivity(new Intent(this,LabActivity.class));
            else if(label.equals("Refresh")){if(HOME.equals(web.getUrl()))openHome();else if(localTestRequested&&TEST_URL.equals(web.getUrl()))openExecutionTest();else web.reload();}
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
    private void openHome(){
        localTestRequested=false;
        String html="<!doctype html><meta name='viewport' content='width=device-width,initial-scale=1'><meta http-equiv='Content-Security-Policy' content=\"default-src 'none'; style-src 'unsafe-inline'\"><title>HAYUYA Browser</title><style>body{background:#171b24;color:#eee;font:16px sans-serif;padding:24px}h1{color:#b4c1ff}</style><h1>HAYUYA</h1><p>Your browser. Your workspace.</p><p>Enter an HTTPS address above to begin.</p>";
        web.loadDataWithBaseURL(HOME,html,"text/html","UTF-8",null);
    }
    @Override public void onCreate(Bundle saved){super.onCreate(saved);
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);
        root.setOnApplyWindowInsetsListener((view,insets)->{
            if(Build.VERSION.SDK_INT>=30){android.graphics.Insets p=insets.getInsets(WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout()|WindowInsets.Type.ime());view.setPadding(p.left,p.top,p.right,p.bottom);}
            else view.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            return insets;
        });
        LinearLayout bar=new LinearLayout(this);bar.setGravity(Gravity.CENTER_VERTICAL); address=new EditText(this);address.setSingleLine();address.setTextSize(14);address.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);address.setHint("Enter HTTPS address");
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
            @Override public void onPageStarted(WebView w,String url,android.graphics.Bitmap icon){if(!TEST_URL.equals(url))localTestRequested=false;pageGeneration++;pageReady=false;executing=false;consoleActive=false;developerLogs.clear();developerResult="Page changed; previous JavaScript context was discarded.";refreshExecute();address.setText(HOME.equals(url)?"":url);state("Page loading…");}
            @Override public void onPageFinished(WebView w,String url){if(url.equals(w.getUrl())){pageReady=https(Uri.parse(url));refreshExecute();state("Ready · Developer JavaScript");}inspectPage();}
        });
        web.setDownloadListener((url,ua,disposition,mime,length)->state("File saving is not available in this version."));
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
        root.addView(footer);
        setContentView(root);root.requestApplyInsets();state("Enter an HTTPS address.");
        if(saved==null || web.restoreState(saved)==null)openHome();
    }
    @Override protected void onResume(){super.onResume();handler.post(poll);}
    @Override protected void onPause(){handler.removeCallbacks(poll);super.onPause();}
    @Override protected void onSaveInstanceState(Bundle b){web.saveState(b);super.onSaveInstanceState(b);}
    @Override public void onBackPressed(){if(web.canGoBack())web.goBack();else super.onBackPressed();}
}
