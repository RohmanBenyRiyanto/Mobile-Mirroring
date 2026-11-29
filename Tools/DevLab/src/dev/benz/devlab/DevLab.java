package dev.benz.devlab;

import android.app.Activity;
import android.app.Application;
import android.os.Bundle;
import android.os.Process;
import android.util.Log;
import java.util.concurrent.atomic.AtomicInteger;

public final class DevLab extends Application {
    static final String TAG = "DevLab";
    static final AtomicInteger created = new AtomicInteger();
    static final AtomicInteger destroyed = new AtomicInteger();

    @Override public void onCreate() {
        super.onCreate();
        registerActivityLifecycleCallbacks(new ActivityLifecycleCallbacks() {
            @Override public void onActivityCreated(Activity a, Bundle state) {
                created.incrementAndGet();
                Log.d(TAG + "/Lifecycle", a.getClass().getSimpleName() + " created, restored=" + (state != null));
            }
            @Override public void onActivityStarted(Activity a) {}
            @Override public void onActivityResumed(Activity a) {}
            @Override public void onActivityPaused(Activity a) {}
            @Override public void onActivityStopped(Activity a) {}
            @Override public void onActivitySaveInstanceState(Activity a, Bundle state) {}
            @Override public void onActivityDestroyed(Activity a) {
                destroyed.incrementAndGet();
                Log.d(TAG + "/Lifecycle", a.getClass().getSimpleName() + " destroyed, finishing=" + a.isFinishing());
            }
        });
        Log.i(TAG, "Application created, pid=" + Process.myPid() + ", package=" + getPackageName());
    }
}
