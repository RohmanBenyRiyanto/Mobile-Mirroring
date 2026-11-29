package dev.benz.devlab;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;

public final class NetworkLabActivity extends LabActivity {
    private static final String GITHUB = "https://api.github.com";
    private static final String DUMMY = "https://dummyjson.com";
    private static final String BIN = "https://httpbingo.org";
    private static final String HOLDER = "https://jsonplaceholder.typicode.com";

    private final ExecutorService pool = Executors.newFixedThreadPool(8);
    private final List<Entry> everything = new ArrayList<>();
    private volatile boolean looping;
    private volatile boolean running;
    private Out out;

    private static final class Entry {
        final String label, method, url, body;
        final int connectMs, readMs;

        Entry(String label, String method, String url, String body, int connectMs, int readMs) {
            this.label = label;
            this.method = method;
            this.url = url;
            this.body = body;
            this.connectMs = connectMs;
            this.readMs = readMs;
        }
    }

    @Override String label() {
        return "Network and API hits";
    }

    @Override void build() {
        out = output();
        out.set("Every button calls a real public API. Turn on Traffic in Benz Mirror Quick Toggles to see the calls go\nthrough the Mac, or open App Inspection on the debug flavor to see them inside the app.");

        section("Real APIs: small JSON");
        get("GitHub zen  (text)", GITHUB + "/zen");
        get("GitHub repo torvalds/linux  (rate-limit headers)", GITHUB + "/repos/torvalds/linux");
        get("GitHub user octocat", GITHUB + "/users/octocat");
        get("GitHub rate limit", GITHUB + "/rate_limit");
        get("Open-Meteo weather for Jakarta", "https://api.open-meteo.com/v1/forecast?latitude=-6.2&longitude=106.8&current_weather=true");
        get("REST Countries: Indonesia", "https://restcountries.com/v3.1/name/indonesia");
        get("Wikipedia summary: Indonesia", "https://en.wikipedia.org/api/rest_v1/page/summary/Indonesia");
        get("Hacker News item 1", "https://hacker-news.firebaseio.com/v0/item/1.json");
        get("Dog CEO random image", "https://dog.ceo/api/breeds/image/random");
        get("Cat facts", "https://catfact.ninja/fact");
        get("ipify: my public IP", "https://api.ipify.org?format=json");
        get("agify: guess age from a name", "https://api.agify.io?name=beny");
        get("CoinGecko bitcoin price", "https://api.coingecko.com/api/v3/simple/price?ids=bitcoin&vs_currencies=usd");

        section("Real APIs: large responses");
        get("PokeAPI pikachu  (about 350 KB)", "https://pokeapi.co/api/v2/pokemon/pikachu");
        get("DummyJSON 100 products  (about 150 KB)", DUMMY + "/products?limit=100");
        get("JSONPlaceholder 100 posts  (about 27 KB)", HOLDER + "/posts");
        get("Hacker News top stories  (500 ids)", "https://hacker-news.firebaseio.com/v0/topstories.json");

        section("Methods with a body");
        call("POST DummyJSON login  (returns tokens)", "POST", DUMMY + "/auth/login", "{\"username\":\"emilys\",\"password\":\"emilyspass\",\"expiresInMins\":30}");
        call("POST DummyJSON add product  (201)", "POST", DUMMY + "/products/add", "{\"title\":\"Dev Lab item\",\"price\":9.99}");
        call("PUT DummyJSON product 1", "PUT", DUMMY + "/products/1", "{\"title\":\"edited from Dev Lab\"}");
        call("DELETE DummyJSON product 1", "DELETE", DUMMY + "/products/1", null);
        call("POST JSONPlaceholder post  (201)", "POST", HOLDER + "/posts", "{\"title\":\"hello\",\"body\":\"from Benz Dev Lab\",\"userId\":1}");
        call("POST httpbingo echo", "POST", BIN + "/post", "{\"name\":\"Beny\",\"level\":7,\"items\":[1,2,3]}");
        get("GET httpbingo headers  (what the server saw)", BIN + "/headers");

        section("Status codes");
        get("401 Unauthorized  (GitHub, no token)", GITHUB + "/user");
        get("403 Forbidden", DUMMY + "/http/403");
        get("404 Not Found  (GitHub repo that does not exist)", GITHUB + "/repos/torvalds/no-such-repo-xyz");
        get("404 Not Found  (PokeAPI)", "https://pokeapi.co/api/v2/pokemon/999999");
        get("418 I'm a teapot", DUMMY + "/http/418");
        get("429 Too Many Requests", DUMMY + "/http/429");
        get("500 Internal Server Error", DUMMY + "/http/500");
        get("503 Service Unavailable", BIN + "/status/503");

        section("Timing and encoding");
        get("Slow: server waits 2 s", BIN + "/delay/2");
        get("Trickle: 20 bytes over 2 s", BIN + "/drip?duration=2&numbytes=20");
        get("Streamed lines (3)", BIN + "/stream/3");
        get("Compressed (gzip)", BIN + "/gzip");
        get("Redirects twice", BIN + "/redirect/2");
        get("Plain HTTP (not HTTPS)  example.com", "http://example.com/");

        section("Failures");
        call("DNS failure", "GET", "https://no-such-host.invalid/", null, 4000, 4000);
        call("Connect timeout (3 s)", "GET", "http://10.255.255.1:81/", null, 3000, 3000);
        call("Read timeout (server waits 5 s, client 1 s)", "GET", BIN + "/delay/5", null, 5000, 1000);
        call("Connection refused", "GET", "http://127.0.0.1:9/", null, 2000, 2000);
        call("Expired certificate", "GET", "https://expired.badssl.com/", null, 6000, 6000);
        call("Wrong host in certificate", "GET", "https://wrong.host.badssl.com/", null, 6000, 6000);

        section("Load");
        action("Run everything above, one after another", this::runAll);
        action("20 requests at once", () -> {
            AtomicInteger done = new AtomicInteger();
            String[] urls = {GITHUB + "/zen", "https://dog.ceo/api/breeds/image/random", "https://catfact.ninja/fact", DUMMY + "/test", "https://api.ipify.org?format=json"};
            for (int i = 0; i < 20; i++) {
                final int n = i;
                pool.execute(() -> {
                    String result = Http.call("GET", urls[n % urls.length], null, 5000, 10000);
                    out.add("#" + n + " " + result.substring(result.indexOf('\n') + 1).trim() + "  (" + done.incrementAndGet() + "/20)");
                });
            }
        });
        toggle("One request per second", on -> {
            looping = on;
            if (!on) return;
            pool.execute(() -> {
                String[] urls = {GITHUB + "/zen", DUMMY + "/test", "https://catfact.ninja/fact"};
                int n = 0;
                while (looping) {
                    out.add(Http.call("GET", urls[n++ % urls.length], null, 5000, 10000));
                    try {
                        Thread.sleep(1000);
                    } catch (InterruptedException e) {
                        return;
                    }
                }
            });
        });
        action("Clear results", () -> out.set(""));
        if (getIntent().getBooleanExtra("autorun", false)) runAll();
        String single = getIntent().getStringExtra("url");
        if (single != null) pool.execute(() -> out.add(Http.call("GET", single, null, 4000, 4000)));
    }

    private void get(String label, String url) {
        call(label, "GET", url, null, 8000, 15000);
    }

    private void call(String label, String method, String url, String body) {
        call(label, method, url, body, 8000, 15000);
    }

    private void call(String label, String method, String url, String body, int connectMs, int readMs) {
        Entry e = new Entry(label, method, url, body, connectMs, readMs);
        everything.add(e);
        action(label, () -> pool.execute(() -> out.add(Http.call(e.method, e.url, e.body, e.connectMs, e.readMs))));
    }

    private void runAll() {
        if (running) return;
        running = true;
        pool.execute(() -> {
            int n = 0;
            for (Entry e : new ArrayList<>(everything)) {
                if (!running) break;
                out.add("[" + (++n) + "/" + everything.size() + "] " + Http.call(e.method, e.url, e.body, e.connectMs, e.readMs));
            }
            out.add("finished the whole list");
            running = false;
        });
    }

    @Override protected void onDestroy() {
        looping = false;
        running = false;
        pool.shutdownNow();
        super.onDestroy();
    }
}
