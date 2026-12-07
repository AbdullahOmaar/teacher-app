package app.mister.twa;

import android.net.Uri;

import com.google.androidbrowserhelper.trusted.LauncherActivity;

/**
 * Mister TWA entry point — the official android-browser-helper pattern.
 *
 * The whole app is the live PWA at the origin below, so the APK contains
 * everything the web app contains, by construction. The matching Digital
 * Asset Links file lives on that origin at /.well-known/assetlinks.json
 * (see public/.well-known/assetlinks.json in this repository).
 */
public class MainActivity extends LauncherActivity {

    @Override
    protected Uri getLaunchingUrl() {
        return Uri.parse("https://mister-demo.pages.dev/");
    }
}
