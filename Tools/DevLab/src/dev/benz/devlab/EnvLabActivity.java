package dev.benz.devlab;

import android.Manifest;
import android.app.NotificationManager;
import android.content.Context;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.net.ConnectivityManager;
import android.net.LinkProperties;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.net.ProxyInfo;
import android.os.Build;
import android.provider.Settings;
import android.widget.TextView;

public final class EnvLabActivity extends LabActivity {
    private TextView view;
    private String locationLine = "location: not started";
    private String networkLine = "network: waiting";
    private boolean ticking = true;
    private LocationListener locationListener;
    private ConnectivityManager.NetworkCallback networkCallback;

    @Override String label() {
        return "Location, network and settings";
    }

    @Override void build() {
        view = Ui.mono(this);
        add(view);
        note("This screen reads back what the Quick Toggles change on the phone: mock location, Wi-Fi and mobile data,\nthe Traffic proxy, Do Not Disturb, night mode, Don't keep activities and animation scales.");

        section("Location");
        action("Allow location and start updates", this::startLocation);
        action("Stop location updates", this::stopLocation);

        watchNetwork();
        tick();
    }

    private void startLocation() {
        if (checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION}, 1);
            return;
        }
        LocationManager lm = (LocationManager) getSystemService(Context.LOCATION_SERVICE);
        stopLocation();
        locationListener = location -> locationLine = describe(location);
        try {
            for (String provider : lm.getProviders(true)) lm.requestLocationUpdates(provider, 1000, 0, locationListener);
            locationLine = "location: waiting for a fix from " + lm.getProviders(true);
        } catch (SecurityException e) {
            locationLine = "location: " + e.getMessage();
        }
    }

    private void stopLocation() {
        if (locationListener == null) return;
        ((LocationManager) getSystemService(Context.LOCATION_SERVICE)).removeUpdates(locationListener);
        locationListener = null;
        locationLine = "location: stopped";
    }

    @Override public void onRequestPermissionsResult(int code, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(code, permissions, results);
        startLocation();
    }

    private String describe(Location l) {
        boolean mock = Build.VERSION.SDK_INT >= 31 ? l.isMock() : l.isFromMockProvider();
        return String.format("location: %.6f, %.6f\n          provider %s   accuracy %.0f m   mock %s",
                l.getLatitude(), l.getLongitude(), l.getProvider(), l.getAccuracy(), Ui.bool(mock));
    }

    private void watchNetwork() {
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        networkCallback = new ConnectivityManager.NetworkCallback() {
            @Override public void onCapabilitiesChanged(Network n, NetworkCapabilities c) {
                networkLine = "network: " + (c.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ? "Wi-Fi" : c.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ? "mobile data" : "other")
                        + "\n          internet " + Ui.bool(c.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET))
                        + "   validated " + Ui.bool(c.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED))
                        + "   metered " + Ui.bool(!c.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED))
                        + "\n          down " + c.getLinkDownstreamBandwidthKbps() / 1000 + " Mbit/s   up " + c.getLinkUpstreamBandwidthKbps() / 1000 + " Mbit/s";
            }
            @Override public void onLost(Network n) {
                networkLine = "network: LOST (no connection)";
            }
        };
        cm.registerDefaultNetworkCallback(networkCallback);
    }

    private void tick() {
        main.postDelayed(() -> {
            if (!ticking) return;
            render();
            tick();
        }, 1000);
        render();
    }

    private void render() {
        ConnectivityManager cm = (ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE);
        ProxyInfo proxy = cm.getDefaultProxy();
        NotificationManager nm = (NotificationManager) getSystemService(Context.NOTIFICATION_SERVICE);
        int filter = nm.getCurrentInterruptionFilter();
        int night = getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK;
        LinkProperties props = cm.getLinkProperties(cm.getActiveNetwork());
        view.setText(locationLine + "\n\n" + networkLine
                + "\n\nproxy: " + (proxy == null ? "none" : proxy.getHost() + ":" + proxy.getPort())
                + "\ndns:   " + (props == null ? "?" : props.getDnsServers().toString())
                + "\n\ndo not disturb: " + (filter == NotificationManager.INTERRUPTION_FILTER_ALL ? "off" : filter == NotificationManager.INTERRUPTION_FILTER_NONE ? "total silence" : "on (filter " + filter + ")")
                + "\nnight mode:     " + (night == Configuration.UI_MODE_NIGHT_YES ? "on" : "off")
                + "\ndon't keep activities: " + (setting("always_finish_activities") == 1 ? "on" : "off")
                + "\nanimation scales: window " + scale(Settings.Global.WINDOW_ANIMATION_SCALE) + "  transition " + scale(Settings.Global.TRANSITION_ANIMATION_SCALE) + "  animator " + scale(Settings.Global.ANIMATOR_DURATION_SCALE)
                + "\nshow touches:   " + (Settings.System.getInt(getContentResolver(), "show_touches", 0) == 1 ? "on" : "off")
                + "\npointer location: " + (Settings.System.getInt(getContentResolver(), "pointer_location", 0) == 1 ? "on" : "off")
                + "\ndeveloper options: " + (setting(Settings.Global.DEVELOPMENT_SETTINGS_ENABLED) == 1 ? "on" : "off")
                + "\nactivities created " + DevLab.created.get() + "  destroyed " + DevLab.destroyed.get());
    }

    private int setting(String name) {
        return Settings.Global.getInt(getContentResolver(), name, 0);
    }

    private String scale(String name) {
        return Settings.Global.getString(getContentResolver(), name) == null ? "1" : Settings.Global.getString(getContentResolver(), name);
    }

    @Override protected void onDestroy() {
        ticking = false;
        stopLocation();
        if (networkCallback != null) ((ConnectivityManager) getSystemService(Context.CONNECTIVITY_SERVICE)).unregisterNetworkCallback(networkCallback);
        super.onDestroy();
    }
}
