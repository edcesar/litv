package br.tv.tabuleiros;

import android.util.Log;
import android.webkit.JavascriptInterface;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.Iterator;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.zip.GZIPInputStream;
import java.util.zip.InflaterInputStream;

/** Objeto exposto ao JS como window.Native. */
public class NativeBridge {
    static final String USER_AGENT = "LidraughtsLichessTV/1.0 (Android TV)";
    private final MainActivity act;
    private final ExecutorService pool = Executors.newFixedThreadPool(6);
    private final Map<String, WsClient> sockets = new ConcurrentHashMap<String, WsClient>();

    NativeBridge(MainActivity act) { this.act = act; }

    /** Cita uma string como literal JS seguro. */
    static String q(String s) {
        if (s == null) return "null";
        return JSONObject.quote(s).replace("\u2028", "\\u2028").replace("\u2029", "\\u2029");
    }

    static void applyHeaders(String headersJson, HeaderSink sink) {
        if (headersJson == null || headersJson.trim().isEmpty()) return;
        try {
            JSONObject h = new JSONObject(headersJson);
            Iterator<String> it = h.keys();
            while (it.hasNext()) {
                String k = it.next();
                sink.put(k, h.optString(k, ""));
            }
        } catch (Exception e) {
            Log.w(MainActivity.TAG, "headersJson invalido: " + headersJson);
        }
    }

    interface HeaderSink { void put(String k, String v); }

    // ------------------------------------------------------------------ HTTP

    @JavascriptInterface
    public void fetch(final String requestId, final String url, final String headersJson) {
        pool.execute(new Runnable() {
            @Override
            public void run() {
                int status = 0;
                String body;
                try {
                    String[] res = httpGet(url, headersJson);
                    status = Integer.parseInt(res[0]);
                    body = res[1];
                } catch (Throwable e) {
                    status = 0;
                    body = String.valueOf(e.getMessage() != null ? e.getMessage() : e.toString());
                    Log.w(MainActivity.TAG, "fetch " + url + " falhou: " + e);
                }
                act.evalJs("window.nativeFetchDone && window.nativeFetchDone(" + q(requestId) + "," + status + "," + q(body) + ")");
            }
        });
    }

    private static String[] httpGet(String url, String headersJson) throws IOException {
        URL u = new URL(url);
        for (int redirects = 0; ; redirects++) {
            final HttpURLConnection c = (HttpURLConnection) u.openConnection();
            c.setInstanceFollowRedirects(false); // seguimos manualmente (inclusive http<->https)
            c.setConnectTimeout(15000);
            c.setReadTimeout(90000);
            c.setRequestMethod("GET");
            c.setRequestProperty("User-Agent", USER_AGENT);
            applyHeaders(headersJson, new HeaderSink() {
                @Override
                public void put(String k, String v) { c.setRequestProperty(k, v); }
            });
            try {
                int code = c.getResponseCode();
                if (code >= 300 && code < 400 && redirects < 8) {
                    String loc = c.getHeaderField("Location");
                    if (loc != null) {
                        u = new URL(u, loc);
                        c.disconnect();
                        continue;
                    }
                }
                InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
                String body = "";
                if (in != null) {
                    String enc = c.getContentEncoding();
                    if (enc != null && enc.toLowerCase().contains("gzip")) in = new GZIPInputStream(in);
                    else if (enc != null && enc.toLowerCase().contains("deflate")) in = new InflaterInputStream(in);
                    body = readAll(in);
                }
                return new String[]{String.valueOf(code), body};
            } finally {
                c.disconnect();
            }
        }
    }

    static String readAll(InputStream in) throws IOException {
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream(16384);
            byte[] buf = new byte[16384];
            int n;
            while ((n = in.read(buf)) != -1) out.write(buf, 0, n);
            return new String(out.toByteArray(), "UTF-8");
        } finally {
            try { in.close(); } catch (IOException ignored) { }
        }
    }

    // ------------------------------------------------------------------ App

    @JavascriptInterface
    public void exit() {
        act.runOnUi(new Runnable() {
            @Override
            public void run() { act.finish(); }
        });
    }

    // ------------------------------------------------------------- WebSocket

    @JavascriptInterface
    public void wsOpen(String socketId, String url, String headersJson) {
        WsClient old = sockets.remove(socketId);
        if (old != null) old.close(1000, "reaberto");
        WsClient ws = new WsClient(socketId, url, headersJson, this);
        sockets.put(socketId, ws);
        ws.start();
    }

    @JavascriptInterface
    public void wsSend(String socketId, String text) {
        WsClient ws = sockets.get(socketId);
        if (ws != null) ws.sendText(text);
        else Log.w(MainActivity.TAG, "wsSend: socket desconhecido " + socketId);
    }

    @JavascriptInterface
    public void wsClose(String socketId) {
        WsClient ws = sockets.get(socketId);
        if (ws != null) ws.close(1000, "");
    }

    /** Chamado pelos WsClient (qualquer thread). */
    void wsEvent(WsClient ws, String type, String data) {
        if ("close".equals(type)) sockets.remove(ws.id, ws);
        act.evalJs("window.nativeWs && window.nativeWs(" + q(ws.id) + "," + q(type) + "," + q(data == null ? "" : data) + ")");
    }

    void shutdown() {
        for (WsClient ws : sockets.values()) ws.close(1001, "app encerrado");
        sockets.clear();
        pool.shutdownNow();
    }
}
