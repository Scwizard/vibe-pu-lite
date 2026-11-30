package com.pulite.pu_lite;

import android.graphics.Bitmap;
import android.webkit.WebResourceError;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebView;
import android.webkit.WebViewClient;

/**
 * System-WebView client implemented in Java: the Kotlin K2 compiler cannot
 * see WebViewClient#shouldInterceptRequest in the platform android-35/36
 * stubs (reports "overrides nothing"), while javac handles the same override
 * without issue. The heavy logic (image fetch/downscale pipeline, load log,
 * navigation) stays in PuWebActivity; this class only routes events.
 */
public class SysWebClient extends WebViewClient {
    private final PuWebActivity act;

    public SysWebClient(PuWebActivity act) {
        this.act = act;
    }

    @Override
    public void onPageStarted(WebView view, String url, Bitmap favicon) {
        act.onSysPageStarted(url);
    }

    @Override
    public void onPageFinished(WebView view, String url) {
        act.onSysPageFinished();
    }

    @Override
    public void onReceivedError(WebView view, WebResourceRequest request, WebResourceError error) {
        String u = (request.getUrl() != null) ? request.getUrl().toString() : "";
        CharSequence d = (error != null) ? error.getDescription() : "";
        act.onSysReceivedError(request.isForMainFrame(), u, d);
    }

    @Deprecated
    @Override
    public WebResourceResponse shouldInterceptRequest(WebView view, String url) {
        return act.sysInterceptImage(url, new java.util.HashMap<String, String>(), "GET");
    }

    @Override
    public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
        String u = (request.getUrl() != null) ? request.getUrl().toString() : "";
        java.util.Map<String, String> h = request.getRequestHeaders();
        String m = request.getMethod() == null ? "GET" : request.getMethod();
        return act.sysInterceptImage(u, h == null ? new java.util.HashMap<String, String>() : new java.util.HashMap<String, String>(h), m);
    }

    @Override
    public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
        String u = (request.getUrl() != null) ? request.getUrl().toString() : "";
        return act.sysNav(u);
    }
}
