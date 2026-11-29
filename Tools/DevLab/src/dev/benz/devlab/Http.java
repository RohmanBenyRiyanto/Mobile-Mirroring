package dev.benz.devlab;

import android.util.Log;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

final class Http {
    private Http() {}

    static String call(String method, String url, String body, int connectMs, int readMs) {
        long start = System.nanoTime();
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod(method);
            c.setConnectTimeout(connectMs);
            c.setReadTimeout(readMs);
            c.setRequestProperty("User-Agent", "BenzDevLab/1.0");
            c.setRequestProperty("Accept", "application/json, text/plain, */*");
            c.setRequestProperty("X-DevLab-Request", Long.toString(System.currentTimeMillis()));
            if (body != null) {
                byte[] bytes = body.getBytes("UTF-8");
                c.setDoOutput(true);
                c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                c.setFixedLengthStreamingMode(bytes.length);
                try (OutputStream out = c.getOutputStream()) {
                    out.write(bytes);
                }
            }
            int code = c.getResponseCode();
            InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            long total = 0;
            StringBuilder head = new StringBuilder();
            if (in != null) {
                byte[] buffer = new byte[8192];
                int n;
                while ((n = in.read(buffer)) > 0) {
                    total += n;
                    if (head.length() < 90) head.append(new String(buffer, 0, Math.min(n, 90), "UTF-8"));
                }
                in.close();
            }
            long ms = (System.nanoTime() - start) / 1_000_000;
            Log.d("DevLab/Net", method + " " + url + " -> " + code + " in " + ms + " ms, " + total + " B");
            return method + " " + url + "\n   " + code + "   " + ms + " ms   " + total + " B   " + shorten(head.toString());
        } catch (Exception e) {
            long ms = (System.nanoTime() - start) / 1_000_000;
            Log.w("DevLab/Net", method + " " + url + " failed after " + ms + " ms", e);
            return method + " " + url + "\n   FAILED after " + ms + " ms   " + e.getClass().getSimpleName() + ": " + e.getMessage();
        } finally {
            if (c != null) c.disconnect();
        }
    }

    private static String shorten(String s) {
        String flat = s.replaceAll("\\s+", " ").trim();
        return flat.length() > 80 ? flat.substring(0, 80) + "..." : flat;
    }
}
