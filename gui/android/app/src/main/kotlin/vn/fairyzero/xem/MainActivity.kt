package vn.fairyzero.xem

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// MethodChannel nhỏ để Dart hỏi / xin những thứ chỉ Android biết:
///  - `externalFilesDir`: thư mục external-files RIÊNG của app (/storage/emulated/0/Android/data/<pkg>/files): app luôn
///    đọc / ghi được, `adb push` vào đây được; nơi lưu đệm chỉ mục dữ liệu (và model.onnx khi chơi với máy).
///  - `downloadDir`: thư mục Download chung (dữ liệu huấn luyện của vòng lặp Termux nằm ở Download/FairyZero).
///  - `hasAllFilesAccess` / `requestAllFilesAccess`: quyền "Truy cập mọi tệp" (MANAGE_EXTERNAL_STORAGE). Từ Android 11,
///    app không đọc được tệp .xz do Termux ghi trong Download nếu thiếu quyền này; người dùng bật MỘT LẦN trong Cài đặt.
///  - `randomStartFen`: một thế khởi đầu ngẫu nhiên MỚI của sinh_the_khoi_dau*.py (Python trong app, Chaquopy), như lúc
///    sinh dữ liệu; `kind` = "moi" (quân thêm ngẫu nhiên), "moiMa" (quân thêm luôn là Mã) hoặc "cu" (10 Tốt + 5 Sergeant);
///    null nếu lỗi. Chạy ở luồng nền (lần đầu khởi động Python ~1 giây).
/// Tự viết tại đây (không phải pub plugin) nên build Android trên Windows không đòi symlink / Developer Mode.
class MainActivity : FlutterActivity() {
    private val channelName = "fairyzero/paths"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "externalFilesDir" -> result.success(getExternalFilesDir(null)?.absolutePath)
                    "downloadDir" -> result.success(
                        Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).absolutePath
                    )
                    "hasAllFilesAccess" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.R || Environment.isExternalStorageManager()
                    )
                    "randomStartFen" -> Thread {
                        val kind = call.argument<String>("kind")
                            ?: if (call.argument<Boolean>("cu") == true) "cu" else "moi"
                        val fen = try {
                            randomStartFen(kind)
                        } catch (e: Throwable) {
                            null
                        }
                        runOnUiThread { result.success(fen) }
                    }.start()
                    "requestAllFilesAccess" -> {
                        openAllFilesSettings()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun randomStartFen(kind: String): String {
        synchronized(Python::class.java) {
            if (!Python.isStarted()) Python.start(AndroidPlatform(this))
        }
        val py = Python.getInstance()
        val rng = py.getModule("random").callAttr("SystemRandom")
        val mod = when (kind) {
            "cu" -> "sinh_the_khoi_dau_cu"
            "moiMa" -> "sinh_the_khoi_dau_ma"
            else -> "sinh_the_khoi_dau"
        }
        return py.getModule(mod).callAttr("sinh_dong", 1, rng, false).asList()[0].toString()
    }

    private fun openAllFilesSettings() {
        try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, Uri.parse("package:$packageName"))
            )
        } catch (e: Exception) {
            startActivity(Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION))
        }
    }
}
