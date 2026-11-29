package dev.benz.devlab;

import android.content.Context;
import android.content.SharedPreferences;
import android.database.sqlite.SQLiteDatabase;
import android.os.SystemClock;
import java.io.File;
import java.io.FileOutputStream;
import java.util.Arrays;
import java.util.HashSet;
import java.util.Random;

public final class DataLabActivity extends LabActivity {
    private volatile boolean writing;
    private Out out;

    @Override String label() {
        return "Local data";
    }

    @Override void build() {
        out = output();
        out.set("Open the Database Inspector in Benz Mirror and pick this app.\nFiles live under /data/data/" + getPackageName() + "/");
        new Thread(() -> {
            Db.seed(this);
            writeFiles();
            writePrefs();
            report();
        }, "devlab-seed").start();

        section("SQLite databases");
        note("devlab.db: users (1500 rows, above the 1000-row view limit), orders (4000), events, kv, a view and two indexes.\ncache.db: write-ahead log on, so it has -wal and -shm files.");
        action("Show row counts", this::report);
        action("Add 100 users", () -> work(db -> {
            Random r = new Random();
            db.beginTransaction();
            try {
                for (int i = 0; i < 100; i++) db.execSQL("INSERT INTO users (name, email, age, score) VALUES (?, ?, ?, ?)",
                        new Object[]{"New user " + r.nextInt(100000), "new" + System.nanoTime() + "@example.com", 20 + r.nextInt(40), r.nextDouble() * 100});
                db.setTransactionSuccessful();
            } finally {
                db.endTransaction();
            }
        }));
        action("Update 200 random users", () -> work(db -> db.execSQL("UPDATE users SET score = score + 1, active = 1 - active WHERE id IN (SELECT id FROM users ORDER BY RANDOM() LIMIT 200)")));
        action("Delete 50 events", () -> work(db -> db.execSQL("DELETE FROM events WHERE id IN (SELECT id FROM events ORDER BY id LIMIT 50)")));
        toggle("Live writes: 10 events per second", on -> {
            writing = on;
            if (!on) return;
            new Thread(() -> {
                SQLiteDatabase db = new Db(this, Db.MAIN).getWritableDatabase();
                int i = 0;
                while (writing) {
                    Db.insertEvent(db, i++);
                    SystemClock.sleep(100);
                }
                out.add("live writes stopped after " + i + " rows");
            }, "devlab-live").start();
        });
        action("Add a row to cache.db", () -> new Thread(() -> {
            SQLiteDatabase db = new Db(this, Db.CACHE).getWritableDatabase();
            db.execSQL("INSERT OR REPLACE INTO http_cache VALUES (?, ?, ?, ?)", new Object[]{"https://api.example.com/live/" + System.nanoTime(), "{}", "etag", System.currentTimeMillis()});
            report();
        }).start());

        section("Shared preferences and files");
        action("Change a preference value", () -> {
            getSharedPreferences("devlab_prefs", MODE_PRIVATE).edit().putInt("launches", (int) (System.currentTimeMillis() % 1000)).putString("last_change", new java.util.Date().toString()).apply();
            report();
        });
        action("Rewrite the files", () -> new Thread(() -> {
            writeFiles();
            report();
        }).start());
    }

    private interface Job {
        void run(SQLiteDatabase db);
    }

    private void work(Job job) {
        new Thread(() -> {
            job.run(new Db(this, Db.MAIN).getWritableDatabase());
            report();
        }, "devlab-work").start();
    }

    private void writePrefs() {
        SharedPreferences.Editor e = getSharedPreferences("devlab_prefs", Context.MODE_PRIVATE).edit();
        e.putString("user_name", "Beny").putInt("launches", 12).putLong("first_seen", 1_700_000_000_000L).putFloat("volume", 0.75f)
                .putBoolean("dark_mode", true).putStringSet("tags", new HashSet<>(Arrays.asList("alpha", "beta", "gamma")));
        e.apply();
        getSharedPreferences("devlab_session", Context.MODE_PRIVATE).edit().putString("token", "tok_" + Long.toHexString(System.nanoTime())).apply();
    }

    private void writeFiles() {
        try {
            write(new File(getFilesDir(), "notes.txt"), ("Notes written at " + new java.util.Date() + "\nsecond line\n").getBytes("UTF-8"));
            write(new File(getFilesDir(), "config.json"), "{\"env\":\"debug\",\"features\":{\"newUi\":true,\"retries\":3}}".getBytes("UTF-8"));
            byte[] blob = new byte[64 * 1024];
            new Random(3).nextBytes(blob);
            write(new File(getCacheDir(), "blob.bin"), blob);
            File external = getExternalFilesDir(null);
            if (external != null) write(new File(external, "export.csv"), "id,name,score\n1,Beny,10\n2,Siti,12\n".getBytes("UTF-8"));
        } catch (Exception e) {
            out.add("could not write files: " + e);
        }
    }

    private void write(File file, byte[] data) throws Exception {
        try (FileOutputStream stream = new FileOutputStream(file)) {
            stream.write(data);
        }
    }

    private void report() {
        SQLiteDatabase main = new Db(this, Db.MAIN).getReadableDatabase();
        SQLiteDatabase cache = new Db(this, Db.CACHE).getReadableDatabase();
        StringBuilder sb = new StringBuilder();
        for (String t : new String[]{"users", "orders", "events", "kv"}) sb.append(String.format("devlab.db  %-8s %6d rows\n", t, Db.count(main, t)));
        sb.append(String.format("cache.db   %-8s %6d rows\n", "http_cache", Db.count(cache, "http_cache")));
        sb.append("\nfiles dir     ").append(getFilesDir()).append(" (").append(String.valueOf(getFilesDir().list() == null ? 0 : getFilesDir().list().length)).append(" entries)");
        sb.append("\ncache dir     ").append(getCacheDir());
        sb.append("\ndatabases     ").append(Arrays.toString(databaseList()));
        File external = getExternalFilesDir(null);
        sb.append("\nexternal      ").append(external == null ? "none" : external.getPath());
        out.set(sb.toString());
    }
}
