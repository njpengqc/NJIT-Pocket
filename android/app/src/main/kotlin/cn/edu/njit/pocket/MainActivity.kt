package cn.edu.njit.pocket

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "njit_pocket/native")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "flushCookies" -> {
                        try {
                            // Android WebView 的 Cookie 是异步落盘的，
                            // App 被杀死前不 flush 会丢失登录态。
                            CookieManager.getInstance().flush()
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("flush_failed", error.message, null)
                        }
                    }
                    "isVpnActive" -> result.success(isVpnActive())
                    else -> result.notImplemented()
                }
            }
    }

    private fun isVpnActive(): Boolean {
        val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val network = manager.activeNetwork ?: return false
                val capabilities = manager.getNetworkCapabilities(network) ?: return false
                capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
            } else {
                @Suppress("DEPRECATION")
                manager.activeNetworkInfo?.type == ConnectivityManager.TYPE_VPN
            }
        } catch (error: Exception) {
            false
        }
    }
}
