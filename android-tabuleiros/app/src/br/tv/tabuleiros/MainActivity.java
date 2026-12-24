package br.tv.tabuleiros;

import android.app.Activity;
import android.graphics.Color;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.webkit.ConsoleMessage;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

/**
 * Casca nativa: WebView em tela cheia carregando assets/www/index.html,
 * com ponte JS (window.Native) para HTTP e WebSocket.
 */
public class MainActivity extends Activity {
    static final String TAG = "Tabuleiros";
    static final String START_URL = "file:///android_asset/www/index.html";

    private WebView webView;
    private NativeBridge bridge;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private volatile boolean destroyed = false;

    @SuppressWarnings("deprecation")
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Window w = getWindow();
        w.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                | WindowManager.LayoutParams.FLAG_FULLSCREEN
                | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED);
        w.getDecorView().setBackgroundColor(Color.BLACK);

        WebView.setWebContentsDebuggingEnabled(true);
        webView = new WebView(this);
        webView.setBackgroundColor(Color.BLACK);
        webView.setLayerType(View.LAYER_TYPE_HARDWARE, null);
        webView.setFocusable(true);
        webView.setFocusableInTouchMode(true);
        webView.setVerticalScrollBarEnabled(false);
        webView.setHorizontalScrollBarEnabled(false);

        WebSettings s = webView.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setDatabaseEnabled(true);
        s.setAllowFileAccess(true);
        s.setAllowContentAccess(true);
        s.setAllowFileAccessFromFileURLs(true);
        s.setAllowUniversalAccessFromFileURLs(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
        s.setUseWideViewPort(true);
        s.setLoadWithOverviewMode(true);
        s.setSupportZoom(false);
        s.setBuiltInZoomControls(false);
        s.setDisplayZoomControls(false);
        s.setTextZoom(100);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);

        webView.setWebViewClient(new WebViewClient() {
            @Override
            public boolean shouldOverrideUrlLoading(WebView view, String url) {
                return false; // tudo fica dentro do WebView
            }
        });
        webView.setWebChromeClient(new WebChromeClient() {
            @Override
            public boolean onConsoleMessage(ConsoleMessage m) {
                String src = m.sourceId();
                if (src != null) {
                    int i = src.lastIndexOf('/');
                    if (i >= 0) src = src.substring(i + 1);
                }
                String line = "[" + m.messageLevel() + "] " + m.message() + " (" + src + ":" + m.lineNumber() + ")";
                if (m.messageLevel() == ConsoleMessage.MessageLevel.ERROR) Log.e(TAG, line);
                else if (m.messageLevel() == ConsoleMessage.MessageLevel.WARNING) Log.w(TAG, line);
                else Log.i(TAG, line);
                return true;
            }
        });

        bridge = new NativeBridge(this);
        webView.addJavascriptInterface(bridge, "Native");

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        root.addView(webView, new FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        setContentView(root);

        // Para testes: am start ... --es url file:///android_asset/www/bridge-test.html
        String url = START_URL;
        String extra = getIntent() != null ? getIntent().getStringExtra("url") : null;
        if (extra != null && extra.startsWith("file:///android_asset/")) url = extra;
        webView.loadUrl(url);
        webView.requestFocus();
        hideSystemUi();
    }

    @SuppressWarnings("deprecation")
    private void hideSystemUi() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            hideSystemUi();
            if (webView != null && !webView.hasFocus()) webView.requestFocus();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (webView != null) {
            webView.onResume();
            webView.resumeTimers();
        }
        hideSystemUi();
    }

    @Override
    protected void onPause() {
        // Nao pausamos os timers: jogos ao vivo seguem atualizando em segundo plano curto.
        if (webView != null) webView.onPause();
        super.onPause();
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        if (bridge != null) bridge.shutdown();
        if (webView != null) {
            webView.removeJavascriptInterface("Native");
            webView.destroy();
            webView = null;
        }
        super.onDestroy();
    }

    /** Teclas de midia/menu viram window.onNativeKey(nome); BACK vira window.onNativeBack(). */
    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        String name = null;
        switch (event.getKeyCode()) {
            case KeyEvent.KEYCODE_MENU: name = "menu"; break;
            case KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE:
            case KeyEvent.KEYCODE_MEDIA_PLAY:
            case KeyEvent.KEYCODE_MEDIA_PAUSE: name = "play"; break;
            case KeyEvent.KEYCODE_MEDIA_FAST_FORWARD: name = "fastforward"; break;
            case KeyEvent.KEYCODE_MEDIA_REWIND: name = "rewind"; break;
            case KeyEvent.KEYCODE_BACK:
                if (event.getAction() == KeyEvent.ACTION_DOWN && event.getRepeatCount() == 0) {
                    handleBack();
                }
                return true;
            default: break;
        }
        if (name != null) {
            if (event.getAction() == KeyEvent.ACTION_DOWN) {
                evalJs("window.onNativeKey && window.onNativeKey(" + NativeBridge.q(name) + ")");
            }
            return true;
        }
        return super.dispatchKeyEvent(event);
    }

    @Override
    public void onBackPressed() {
        handleBack();
    }

    private void handleBack() {
        if (webView == null) { finish(); return; }
        webView.evaluateJavascript(
                "(function(){if(typeof window.onNativeBack!=='function')return null;"
                        + "try{window.onNativeBack();}catch(e){console.error('onNativeBack: '+e);}return true;})()",
                new ValueCallback<String>() {
                    @Override
                    public void onReceiveValue(String v) {
                        if (v == null || "null".equals(v) || "undefined".equals(v)) finish();
                    }
                });
    }

    /** Executa JS na thread de UI (pode ser chamado de qualquer thread). */
    void evalJs(final String js) {
        if (destroyed) return;
        if (Looper.myLooper() == Looper.getMainLooper()) {
            if (webView != null) webView.evaluateJavascript(js, null);
        } else {
            ui.post(new Runnable() {
                @Override
                public void run() {
                    if (!destroyed && webView != null) webView.evaluateJavascript(js, null);
                }
            });
        }
    }

    void runOnUi(Runnable r) { ui.post(r); }
}
