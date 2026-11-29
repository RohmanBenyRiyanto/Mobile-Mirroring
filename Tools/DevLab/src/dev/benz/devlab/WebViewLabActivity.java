package dev.benz.devlab;

import android.content.pm.ApplicationInfo;
import android.os.Bundle;
import android.util.Log;
import android.webkit.ConsoleMessage;
import android.webkit.WebChromeClient;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.LinearLayout;

public final class WebViewLabActivity extends LabActivity {
    private static final String PAGE = "<!doctype html><html><head><meta name='viewport' content='width=device-width,initial-scale=1'>"
            + "<style>body{font-family:sans-serif;margin:16px}button{font-size:16px;padding:10px;margin:4px 0;display:block;width:100%}"
            + ".swatch{display:inline-block;width:72px;height:40px;background:#0a62d6;margin-right:8px}</style></head><body>"
            + "<h1 id='title'>Web page inside a WebView</h1>"
            + "<p id='intro'>This text is HTML. An inspector that reads the Android view tree sees it only through the accessibility tree.</p>"
            + "<div><span class='swatch' id='blue' title='#0A62D6'></span><span>#0A62D6</span></div>"
            + "<input id='email' type='email' placeholder='Email address' aria-label='email field'>"
            + "<button id='log' onclick=\"console.log('hello from the page', {n: 1})\">console.log</button>"
            + "<button id='warn' onclick=\"console.warn('careful: warning from the page')\">console.warn</button>"
            + "<button id='err' onclick=\"console.error('failure: error from the page')\">console.error</button>"
            + "<button id='throw' onclick=\"setTimeout(function(){ throw new Error('uncaught error from the page') }, 10)\">Throw an uncaught error</button>"
            + "<button id='fetch' onclick=\"fetch('https://jsonplaceholder.typicode.com/todos/1').then(r=>r.json()).then(j=>{document.getElementById('out').textContent=JSON.stringify(j);console.log('fetched', j.id)}).catch(e=>console.error('fetch failed', e))\">fetch() a public API</button>"
            + "<button id='store' onclick=\"localStorage.setItem('devlab', new Date().toISOString());document.cookie='devlab=1; path=/';document.getElementById('out').textContent='stored '+localStorage.getItem('devlab')\">Write localStorage and a cookie</button>"
            + "<pre id='out'>result appears here</pre>"
            + "<a id='link' href='https://example.com/'>A link to example.com</a>"
            + "</body></html>";

    @Override String label() {
        return "WebView";
    }

    @Override void build() {
        boolean debuggable = (getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0;
        WebView.setWebContentsDebuggingEnabled(debuggable);
        note("A real WebView. Console messages go to Logcat, fetch() goes through the phone's network and proxy, and on the debug flavor the page can be opened in Chrome DevTools (chrome://inspect).");
        WebView web = new WebView(this);
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setCacheMode(WebSettings.LOAD_DEFAULT);
        web.setWebViewClient(new WebViewClient());
        web.setWebChromeClient(new WebChromeClient() {
            @Override public boolean onConsoleMessage(ConsoleMessage m) {
                Log.i("DevLab/WebConsole", m.messageLevel() + " " + m.message() + " (" + m.sourceId() + ":" + m.lineNumber() + ")");
                return true;
            }
        });
        web.loadDataWithBaseURL("https://devlab.local/", PAGE, "text/html", "UTF-8", null);
        web.setContentDescription("embedded web page");
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, Ui.dp(this, 560));
        lp.topMargin = Ui.dp(this, 8);
        body.addView(web, lp);
    }

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
    }
}
