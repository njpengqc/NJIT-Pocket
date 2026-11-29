package cn.edu.njit.pocket

import android.Manifest
import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.media.MediaScannerConnection
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.wifi.WifiManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.webkit.CookieManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private var pendingSave: Pair<ByteArray, String>? = null
    private var pendingResult: MethodChannel.Result? = null
    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingJsonResult: MethodChannel.Result? = null

    private val securePrefs by lazy {
        getSharedPreferences("njit_pocket_secrets", Context.MODE_PRIVATE)
    }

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
                    "wifiSsid" -> result.success(wifiSsid())
                    "requestLocationPermission" -> requestLocationPermission(result)
                    "getLocation" -> result.success(currentLocation())
                    "pickJsonFile" -> pickJsonFile(result)
                    "installApk" -> result.success(
                        installApk(call.argument<String>("path").orEmpty()),
                    )
                    "openPackage" -> {
                        val pkg = call.argument<String>("package").orEmpty()
                        val intent = packageManager.getLaunchIntentForPackage(pkg)
                        if (intent == null) {
                            result.success(false)
                        } else {
                            try {
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } catch (error: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    "saveImageToGallery" -> saveImage(call, result)
                    "shareToWeChat" -> result.success(
                        shareToWeChat(call.argument<String>("text").orEmpty()),
                    )
                    "shareText" -> {
                        shareText(call.argument<String>("text").orEmpty())
                        result.success(true)
                    }
                    "openWeChat" -> result.success(openWeChat())
                    "saveSecret" -> saveSecret(call, result)
                    "readSecret" -> readSecret(call, result)
                    "deleteSecret" -> {
                        call.argument<String>("key")?.let {
                            securePrefs.edit().remove(it).apply()
                        }
                        result.success(true)
                    }
                    "clearSecrets" -> {
                        securePrefs.edit().clear().apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // ---------------------------------------------------------------- 安装更新

    private fun installApk(path: String): String {
        val file = File(path)
        if (!file.exists()) return "missing"

        return try {
            val installer = packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(
                PackageInstaller.SessionParams.MODE_FULL_INSTALL,
            )
            params.setAppPackageName(packageName)
            params.setSize(file.length())
            val sessionId = installer.createSession(params)
            val session = installer.openSession(sessionId)
            session.openWrite("base.apk", 0, file.length()).use { output ->
                file.inputStream().use { input ->
                    input.copyTo(output)
                }
            }
            val intent = Intent(this, InstallResultReceiver::class.java)
                .setAction(ACTION_INSTALL_RESULT)
            val pendingIntent = PendingIntent.getBroadcast(
                this,
                sessionId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            )
            session.commit(pendingIntent.intentSender)
            session.close()
            "ok"
        } catch (error: Exception) {
            // 部分设备上 PackageInstaller 会静默失败，回退到系统安装 Intent。
            installWithIntent(file)
        }
    }

    private fun installWithIntent(file: File): String {
        return try {
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                file,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(
                    uri,
                    "application/vnd.android.package-archive",
                )
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            "ok"
        } catch (error: Exception) {
            "failed:${error.message.orEmpty()}"
        }
    }

    // ---------------------------------------------------------------- 文件选择

    private fun pickJsonFile(result: MethodChannel.Result) {
        pendingJsonResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(intent, REQUEST_PICK_JSON)
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_PICK_JSON) return
        val pending = pendingJsonResult
        pendingJsonResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            pending?.success(null)
            return
        }
        try {
            val text = contentResolver.openInputStream(data.data!!)
                ?.bufferedReader(Charsets.UTF_8)
                ?.use { it.readText() }
            pending?.success(text)
        } catch (error: Exception) {
            pending?.error("read_failed", error.message, null)
        }
    }

    // ---------------------------------------------------------------- 定位

    private fun hasLocationPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED ||
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ) == PackageManager.PERMISSION_GRANTED
    }

    private fun requestLocationPermission(result: MethodChannel.Result) {
        if (hasLocationPermission()) {
            result.success(true)
            return
        }
        pendingLocationResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
                Manifest.permission.ACCESS_COARSE_LOCATION,
            ),
            REQUEST_LOCATION,
        )
    }

    @SuppressLint("MissingPermission")
    private fun currentLocation(): Map<String, Double>? {
        if (!hasLocationPermission()) return null
        return try {
            val manager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
            var best: Location? = null
            for (provider in listOf(
                LocationManager.NETWORK_PROVIDER,
                LocationManager.GPS_PROVIDER,
                LocationManager.PASSIVE_PROVIDER,
            )) {
                val location = try {
                    manager.getLastKnownLocation(provider)
                } catch (error: Exception) {
                    null
                }
                val currentBest = best
                if (location != null &&
                    (currentBest == null || location.time > currentBest.time)
                ) {
                    best = location
                }
            }
            best?.let {
                mapOf("lat" to it.latitude, "lon" to it.longitude)
            }
        } catch (error: Exception) {
            null
        }
    }

    // ---------------------------------------------------------------- VPN / WiFi

    /**
     * 当前连接的 WiFi 名称（SSID）。没有连 WiFi、或系统因权限/定位关闭
     * 而隐藏 SSID 时返回空串。
     */
    @SuppressLint("MissingPermission")
    private fun wifiSsid(): String {
        return try {
            val manager =
                getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = manager.activeNetwork ?: return ""
            val capabilities = manager.getNetworkCapabilities(network) ?: return ""
            if (!capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) return ""

            var raw = ""
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val info = capabilities.transportInfo as? android.net.wifi.WifiInfo
                raw = info?.ssid.orEmpty()
            }
            if (raw.isEmpty() || raw == "<unknown ssid>") {
                val wifi =
                    applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                @Suppress("DEPRECATION")
                raw = wifi.connectionInfo?.ssid.orEmpty()
            }
            val ssid = raw.trim().removeSurrounding("\"")
            if (ssid == "<unknown ssid>" || ssid == "0x" || ssid.isEmpty()) "" else ssid
        } catch (error: Exception) {
            ""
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
                manager.activeNetworkInfo?.type == ConnectivityManager.TYPE_VPN
            }
        } catch (error: Exception) {
            false
        }
    }

    // ---------------------------------------------------------------- 微信

    private fun shareToWeChat(text: String): Boolean {
        if (text.isEmpty()) return false
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            setPackage("com.tencent.mm")
        }
        return try {
            startActivity(intent)
            true
        } catch (error: Exception) {
            false
        }
    }

    private fun shareText(text: String) {
        if (text.isEmpty()) return
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        startActivity(Intent.createChooser(send, "分享到"))
    }

    private fun openWeChat(): Boolean {
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("weixin://")))
            true
        } catch (error: Exception) {
            false
        }
    }

    // ---------------------------------------------------------------- 相册

    private fun saveImage(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("bytes")
        val name = call.argument<String>("name") ?: "njit-pocket-calendar"
        val mime = call.argument<String>("mime") ?: "image/png"
        if (bytes == null) {
            result.error("bad_args", "缺少图片数据", null)
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                saveWithMediaStore(bytes, name, mime)
                result.success(true)
            } catch (error: Exception) {
                result.error("save_failed", error.message, null)
            }
            return
        }

        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.WRITE_EXTERNAL_STORAGE,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            try {
                saveLegacy(bytes, name, mime)
                result.success(true)
            } catch (error: Exception) {
                result.error("save_failed", error.message, null)
            }
            return
        }

        pendingSave = Pair(bytes, name)
        pendingResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE),
            REQUEST_WRITE_STORAGE,
        )
    }

    private fun saveWithMediaStore(bytes: ByteArray, name: String, mime: String) {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "$name.png")
            put(MediaStore.Images.Media.MIME_TYPE, mime)
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                Environment.DIRECTORY_PICTURES + "/NJIT Pocket",
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("无法创建相册条目")
        resolver.openOutputStream(uri)?.use { output -> output.write(bytes) }
            ?: throw IllegalStateException("无法写入图片")
        values.clear()
        values.put(MediaStore.Images.Media.IS_PENDING, 0)
        resolver.update(uri, values, null, null)
    }

    @Suppress("DEPRECATION")
    private fun saveLegacy(bytes: ByteArray, name: String, mime: String) {
        val directory = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES),
            "NJIT Pocket",
        )
        if (!directory.exists() && !directory.mkdirs()) {
            throw IllegalStateException("无法创建图片目录")
        }
        val file = File(directory, "$name.png")
        file.writeBytes(bytes)
        MediaScannerConnection.scanFile(
            this,
            arrayOf(file.absolutePath),
            arrayOf(mime),
            null,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)

        if (requestCode == REQUEST_LOCATION) {
            val granted = grantResults.isNotEmpty() &&
                grantResults.any { it == PackageManager.PERMISSION_GRANTED }
            pendingLocationResult?.success(granted)
            pendingLocationResult = null
            return
        }

        if (requestCode != REQUEST_WRITE_STORAGE) return

        val data = pendingSave
        val result = pendingResult
        pendingSave = null
        pendingResult = null

        if (grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED &&
            data != null
        ) {
            try {
                saveLegacy(data.first, data.second, "image/png")
                result?.success(true)
            } catch (error: Exception) {
                result?.error("save_failed", error.message, null)
            }
        } else {
            result?.error("permission_denied", "需要存储权限才能保存图片", null)
        }
    }

    // ---------------------------------------------------------------- 安全存储

    private fun getOrCreateKey(): SecretKey {
        val alias = "njit_pocket_secure"
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getEntry(alias, null) as? KeyStore.SecretKeyEntry)?.let {
            return it.secretKey
        }
        val generator =
            KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        generator.init(
            KeyGenParameterSpec.Builder(
                alias,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encrypt(value: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateKey())
        val iv = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
        val body = Base64.encodeToString(
            cipher.doFinal(value.toByteArray(Charsets.UTF_8)),
            Base64.NO_WRAP,
        )
        return "$iv:$body"
    }

    private fun decrypt(stored: String): String? {
        val separator = stored.indexOf(':')
        if (separator <= 0) return null
        val iv = Base64.decode(stored.substring(0, separator), Base64.NO_WRAP)
        val body = Base64.decode(stored.substring(separator + 1), Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, getOrCreateKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(body), Charsets.UTF_8)
    }

    private fun saveSecret(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        val value = call.argument<String>("value")
        if (key == null || value == null) {
            result.error("bad_args", "缺少参数", null)
            return
        }
        try {
            securePrefs.edit().putString(key, encrypt(value)).apply()
            result.success(true)
        } catch (error: Exception) {
            result.error("secret_failed", error.message, null)
        }
    }

    private fun readSecret(call: MethodCall, result: MethodChannel.Result) {
        val key = call.argument<String>("key")
        if (key == null) {
            result.success(null)
            return
        }
        val stored = securePrefs.getString(key, null)
        if (stored == null) {
            result.success(null)
            return
        }
        try {
            result.success(decrypt(stored))
        } catch (error: Exception) {
            result.success(null)
        }
    }

    companion object {
        private const val REQUEST_WRITE_STORAGE = 1001
        private const val REQUEST_LOCATION = 1002
        private const val REQUEST_PICK_JSON = 1003
        const val ACTION_INSTALL_RESULT = "cn.edu.njit.pocket.INSTALL_RESULT"
    }
}

class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        // 安装结果由系统界面展示，这里仅接收回调避免广播无人处理。
    }
}
