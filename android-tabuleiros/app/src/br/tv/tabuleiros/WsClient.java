package br.tv.tabuleiros;

import android.util.Base64;
import android.util.Log;

import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.EOFException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.URI;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;

import javax.net.ssl.HttpsURLConnection;
import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;

/** Cliente WebSocket minimo (RFC 6455), sem bibliotecas. */
class WsClient {
    private static final String GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    private static final SecureRandom RND = new SecureRandom();

    final String id;
    private final String url;
    private final String headersJson;
    private final NativeBridge bridge;
    private final ExecutorService writer = Executors.newSingleThreadExecutor();
    private final AtomicBoolean closedEvent = new AtomicBoolean(false);
    private final AtomicBoolean closeSent = new AtomicBoolean(false);
    private volatile Socket socket;
    private volatile OutputStream out;
    private volatile boolean open = false;
    private volatile boolean closeRequested = false;

    WsClient(String id, String url, String headersJson, NativeBridge bridge) {
        this.id = id;
        this.url = url;
        this.headersJson = headersJson;
        this.bridge = bridge;
    }

    void start() {
        Thread t = new Thread(new Runnable() {
            @Override
            public void run() { runReader(); }
        }, "ws-" + id);
        t.setDaemon(true);
        t.start();
    }

    private void runReader() {
        try {
            InputStream in = connect();
            open = true;
            bridge.wsEvent(this, "open", "");
            readLoop(in);
        } catch (Throwable e) {
            if (!closedEvent.get() && !closeRequested) {
                Log.w(MainActivity.TAG, "ws " + id + " erro: " + e);
                bridge.wsEvent(this, "error", e.getMessage() != null ? e.getMessage() : e.toString());
            }
            fireClose(1006, "");
        } finally {
            open = false;
            closeQuietly();
            writer.shutdown();
        }
    }

    private InputStream connect() throws Exception {
        URI u = new URI(url);
        String scheme = u.getScheme() == null ? "ws" : u.getScheme().toLowerCase(Locale.US);
        boolean tls = scheme.equals("wss") || scheme.equals("https");
        String host = u.getHost();
        int port = u.getPort() != -1 ? u.getPort() : (tls ? 443 : 80);
        String path = u.getRawPath() == null || u.getRawPath().isEmpty() ? "/" : u.getRawPath();
        if (u.getRawQuery() != null) path += "?" + u.getRawQuery();

        Socket s = new Socket();
        s.connect(new InetSocketAddress(host, port), 15000);
        if (tls) {
            SSLSocketFactory f = (SSLSocketFactory) SSLSocketFactory.getDefault();
            SSLSocket ss = (SSLSocket) f.createSocket(s, host, port, true);
            ss.startHandshake();
            if (!HttpsURLConnection.getDefaultHostnameVerifier().verify(host, ss.getSession())) {
                ss.close();
                throw new IOException("certificado nao confere com " + host);
            }
            s = ss;
        }
        s.setTcpNoDelay(true);
        s.setSoTimeout(20000); // so durante o handshake
        socket = s;
        out = s.getOutputStream();
        InputStream in = new BufferedInputStream(s.getInputStream(), 16384);

        byte[] keyBytes = new byte[16];
        RND.nextBytes(keyBytes);
        String key = Base64.encodeToString(keyBytes, Base64.NO_WRAP);

        final StringBuilder req = new StringBuilder();
        req.append("GET ").append(path).append(" HTTP/1.1\r\n");
        boolean defPort = (tls && port == 443) || (!tls && port == 80);
        req.append("Host: ").append(host).append(defPort ? "" : ":" + port).append("\r\n");
        req.append("Upgrade: websocket\r\n");
        req.append("Connection: Upgrade\r\n");
        req.append("Sec-WebSocket-Key: ").append(key).append("\r\n");
        req.append("Sec-WebSocket-Version: 13\r\n");
        final boolean[] hasUa = {false};
        NativeBridge.applyHeaders(headersJson, new NativeBridge.HeaderSink() {
            @Override
            public void put(String k, String v) {
                if (k.equalsIgnoreCase("User-Agent")) hasUa[0] = true;
                if (k.indexOf('\r') >= 0 || k.indexOf('\n') >= 0 || v.indexOf('\r') >= 0 || v.indexOf('\n') >= 0) return;
                req.append(k).append(": ").append(v).append("\r\n");
            }
        });
        if (!hasUa[0]) req.append("User-Agent: ").append(NativeBridge.USER_AGENT).append("\r\n");
        req.append("\r\n");
        out.write(req.toString().getBytes("UTF-8"));
        out.flush();

        String status = readLine(in);
        String accept = null;
        String line;
        while ((line = readLine(in)).length() > 0) {
            int c = line.indexOf(':');
            if (c > 0 && line.substring(0, c).trim().equalsIgnoreCase("Sec-WebSocket-Accept")) {
                accept = line.substring(c + 1).trim();
            }
        }
        String[] parts = status.split(" ");
        if (parts.length < 2 || !parts[1].equals("101")) {
            throw new IOException("handshake recusado: " + status);
        }
        MessageDigest sha1 = MessageDigest.getInstance("SHA-1");
        String expected = Base64.encodeToString(sha1.digest((key + GUID).getBytes("UTF-8")), Base64.NO_WRAP);
        if (!expected.equals(accept)) throw new IOException("Sec-WebSocket-Accept invalido");
        s.setSoTimeout(0);
        return in;
    }

    private static String readLine(InputStream in) throws IOException {
        StringBuilder sb = new StringBuilder();
        int b;
        while ((b = in.read()) != -1) {
            if (b == '\n') break;
            if (b != '\r') sb.append((char) b);
            if (sb.length() > 8192) throw new IOException("cabecalho longo demais");
        }
        if (b == -1 && sb.length() == 0) throw new EOFException("conexao fechada no handshake");
        return sb.toString();
    }

    private static void readFully(InputStream in, byte[] buf) throws IOException {
        int off = 0;
        while (off < buf.length) {
            int n = in.read(buf, off, buf.length - off);
            if (n < 0) throw new EOFException("conexao fechada");
            off += n;
        }
    }

    private void readLoop(InputStream in) throws IOException {
        ByteArrayOutputStream frag = new ByteArrayOutputStream();
        int fragOpcode = -1;
        byte[] h = new byte[2];
        while (true) {
            readFully(in, h);
            boolean fin = (h[0] & 0x80) != 0;
            int opcode = h[0] & 0x0F;
            boolean masked = (h[1] & 0x80) != 0;
            long len = h[1] & 0x7F;
            if (len == 126) {
                byte[] e = new byte[2];
                readFully(in, e);
                len = ((e[0] & 0xFF) << 8) | (e[1] & 0xFF);
            } else if (len == 127) {
                byte[] e = new byte[8];
                readFully(in, e);
                len = 0;
                for (int i = 0; i < 8; i++) len = (len << 8) | (e[i] & 0xFF);
            }
            if (len > 64L * 1024 * 1024) throw new IOException("frame grande demais: " + len);
            byte[] mask = null;
            if (masked) {
                mask = new byte[4];
                readFully(in, mask);
            }
            byte[] payload = new byte[(int) len];
            readFully(in, payload);
            if (masked) for (int i = 0; i < payload.length; i++) payload[i] ^= mask[i & 3];

            switch (opcode) {
                case 0x0: // continuacao
                    frag.write(payload, 0, payload.length);
                    if (fin && fragOpcode != -1) {
                        deliver(frag.toByteArray());
                        frag.reset();
                        fragOpcode = -1;
                    }
                    break;
                case 0x1: // texto
                case 0x2: // binario (entregue como UTF-8)
                    if (fin) deliver(payload);
                    else {
                        frag.reset();
                        frag.write(payload, 0, payload.length);
                        fragOpcode = opcode;
                    }
                    break;
                case 0x8: { // close
                    int code = 1005;
                    String reason = "";
                    if (payload.length >= 2) {
                        code = ((payload[0] & 0xFF) << 8) | (payload[1] & 0xFF);
                        reason = new String(payload, 2, payload.length - 2, "UTF-8");
                    }
                    if (closeSent.compareAndSet(false, true)) {
                        try { writeFrame(0x8, payload.length >= 2 ? new byte[]{payload[0], payload[1]} : new byte[0]); }
                        catch (IOException ignored) { }
                    }
                    fireClose(code, reason);
                    return;
                }
                case 0x9: { // ping -> pong
                    final byte[] p = payload;
                    submit(new Runnable() {
                        @Override
                        public void run() {
                            try { writeFrame(0xA, p); } catch (IOException e) { closeQuietly(); }
                        }
                    });
                    break;
                }
                case 0xA: // pong
                default:
                    break;
            }
        }
    }

    private void deliver(byte[] data) throws IOException {
        bridge.wsEvent(this, "message", new String(data, "UTF-8"));
    }

    private void fireClose(int code, String reason) {
        if (closedEvent.compareAndSet(false, true)) {
            bridge.wsEvent(this, "close", reason == null || reason.isEmpty() ? String.valueOf(code) : code + " " + reason);
        }
    }

    private void submit(Runnable r) {
        try { writer.execute(r); } catch (Exception ignored) { }
    }

    /** Frame do cliente: sempre mascarado. */
    private synchronized void writeFrame(int opcode, byte[] payload) throws IOException {
        OutputStream o = out;
        if (o == null) throw new IOException("nao conectado");
        int len = payload.length;
        ByteArrayOutputStream f = new ByteArrayOutputStream(len + 14);
        f.write(0x80 | opcode);
        if (len < 126) {
            f.write(0x80 | len);
        } else if (len < 65536) {
            f.write(0x80 | 126);
            f.write((len >>> 8) & 0xFF);
            f.write(len & 0xFF);
        } else {
            f.write(0x80 | 127);
            for (int i = 7; i >= 0; i--) f.write((int) (((long) len >>> (8 * i)) & 0xFF));
        }
        byte[] mask = new byte[4];
        RND.nextBytes(mask);
        f.write(mask, 0, 4);
        for (int i = 0; i < len; i++) f.write(payload[i] ^ mask[i & 3]);
        o.write(f.toByteArray());
        o.flush();
    }

    void sendText(final String text) {
        submit(new Runnable() {
            @Override
            public void run() {
                if (!open || closeSent.get()) return;
                try {
                    writeFrame(0x1, text.getBytes("UTF-8"));
                } catch (IOException e) {
                    bridge.wsEvent(WsClient.this, "error", "envio falhou: " + e.getMessage());
                    closeQuietly();
                }
            }
        });
    }

    void close(final int code, final String reason) {
        closeRequested = true;
        submit(new Runnable() {
            @Override
            public void run() {
                if (open && closeSent.compareAndSet(false, true)) {
                    try {
                        byte[] r = reason.getBytes("UTF-8");
                        byte[] p = new byte[2 + r.length];
                        p[0] = (byte) (code >> 8);
                        p[1] = (byte) code;
                        System.arraycopy(r, 0, p, 2, r.length);
                        writeFrame(0x8, p);
                        Socket s = socket;
                        if (s != null) s.setSoTimeout(3000); // espera o close do servidor por ate 3 s
                    } catch (IOException e) {
                        closeQuietly();
                    }
                } else {
                    closeQuietly();
                }
            }
        });
        // se ainda estiver conectando, ou o executor ja parou
        if (!open) closeQuietly();
    }

    private void closeQuietly() {
        Socket s = socket;
        if (s != null) {
            try { s.close(); } catch (IOException ignored) { }
        }
    }
}
