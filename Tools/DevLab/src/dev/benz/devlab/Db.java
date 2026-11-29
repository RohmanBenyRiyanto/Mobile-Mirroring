package dev.benz.devlab;

import android.content.ContentValues;
import android.content.Context;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import java.util.Random;

final class Db extends SQLiteOpenHelper {
    static final String MAIN = "devlab.db";
    static final String CACHE = "cache.db";
    private static final String[] NAMES = {"Beny", "Siti", "Budi", "Ayu", "Dewi", "Rizky", "李雷", "さくら", "Müller", "Zoë", "O'Brien", "Нина"};
    private static final String[] STATUS = {"new", "paid", "shipped", "delivered", "cancelled", "refunded"};
    private final String name;

    Db(Context c, String name) {
        super(c, name, null, 1);
        this.name = name;
    }

    @Override public void onCreate(SQLiteDatabase db) {
        if (MAIN.equals(name)) {
            db.execSQL("CREATE TABLE users (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, email TEXT UNIQUE, age INTEGER, score REAL, active INTEGER NOT NULL DEFAULT 1, bio TEXT, created INTEGER, avatar BLOB)");
            db.execSQL("CREATE TABLE orders (id INTEGER PRIMARY KEY AUTOINCREMENT, user_id INTEGER NOT NULL REFERENCES users(id), total REAL, status TEXT, note TEXT, placed_at TEXT)");
            db.execSQL("CREATE TABLE events (id INTEGER PRIMARY KEY AUTOINCREMENT, kind TEXT, payload TEXT, ts INTEGER)");
            db.execSQL("CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT)");
            db.execSQL("CREATE INDEX idx_orders_user ON orders(user_id)");
            db.execSQL("CREATE INDEX idx_events_kind ON events(kind)");
            db.execSQL("CREATE VIEW paid_orders AS SELECT o.id, u.name, o.total FROM orders o JOIN users u ON u.id = o.user_id WHERE o.status = 'paid'");
        } else {
            db.execSQL("CREATE TABLE http_cache (url TEXT PRIMARY KEY, body TEXT, etag TEXT, fetched_at INTEGER)");
            db.execSQL("CREATE TABLE recent_searches (id INTEGER PRIMARY KEY AUTOINCREMENT, term TEXT, ts INTEGER)");
        }
    }

    @Override public void onUpgrade(SQLiteDatabase db, int from, int to) {}

    static void seed(Context c) {
        SQLiteDatabase db = new Db(c, MAIN).getWritableDatabase();
        if (count(db, "users") > 0) return;
        Random r = new Random(7);
        long now = System.currentTimeMillis();
        db.beginTransaction();
        try {
            for (int i = 0; i < 1500; i++) {
                ContentValues v = new ContentValues();
                v.put("name", NAMES[i % NAMES.length] + " " + i);
                v.put("email", "user" + i + "@example.com");
                v.put("age", 18 + r.nextInt(63));
                v.put("score", Math.round(r.nextDouble() * 10000) / 100.0);
                v.put("active", i % 3 == 0 ? 0 : 1);
                v.put("bio", i % 50 == 0 ? longText(i) : (i % 7 == 0 ? null : "Short bio of user " + i));
                v.put("created", now - i * 3_600_000L);
                if (i % 100 == 0) {
                    byte[] blob = new byte[2048];
                    r.nextBytes(blob);
                    v.put("avatar", blob);
                }
                db.insert("users", null, v);
            }
            for (int i = 0; i < 4000; i++) {
                ContentValues v = new ContentValues();
                v.put("user_id", 1 + r.nextInt(1500));
                v.put("total", Math.round(r.nextDouble() * 500000) / 100.0);
                v.put("status", STATUS[r.nextInt(STATUS.length)]);
                if (r.nextInt(10) < 3) v.put("note", "Leave at the door, ring twice " + i);
                v.put("placed_at", "2026-" + String.format("%02d", 1 + r.nextInt(11)) + "-" + String.format("%02d", 1 + r.nextInt(28)) + "T10:00:00Z");
                db.insert("orders", null, v);
            }
            for (int i = 0; i < 300; i++) insertEvent(db, i);
            for (int i = 0; i < 20; i++) {
                ContentValues v = new ContentValues();
                v.put("key", "setting." + i);
                v.put("value", i % 4 == 0 ? "true" : "value " + i);
                db.insert("kv", null, v);
            }
            db.setTransactionSuccessful();
        } finally {
            db.endTransaction();
        }
        SQLiteDatabase cache = new Db(c, CACHE).getWritableDatabase();
        cache.enableWriteAheadLogging();
        for (int i = 0; i < 40; i++) {
            ContentValues v = new ContentValues();
            v.put("url", "https://api.example.com/items/" + i);
            v.put("body", "{\"id\":" + i + "}");
            v.put("etag", "W/\"" + Integer.toHexString(i * 7919) + "\"");
            v.put("fetched_at", now - i * 60_000L);
            cache.insert("http_cache", null, v);
        }
    }

    static void insertEvent(SQLiteDatabase db, int i) {
        ContentValues v = new ContentValues();
        v.put("kind", i % 3 == 0 ? "click" : (i % 3 == 1 ? "view" : "purchase"));
        v.put("payload", "{\"screen\":\"home\",\"index\":" + i + ",\"tags\":[\"a\",\"b\"]}");
        v.put("ts", System.currentTimeMillis());
        db.insert("events", null, v);
    }

    static int count(SQLiteDatabase db, String table) {
        try (android.database.Cursor cur = db.rawQuery("SELECT COUNT(*) FROM " + table, null)) {
            return cur.moveToFirst() ? cur.getInt(0) : 0;
        }
    }

    private static String longText(int seed) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < 120; i++) sb.append("Paragraph ").append(seed).append('.').append(i).append(" lorem ipsum dolor sit amet.\n");
        return sb.toString();
    }
}
