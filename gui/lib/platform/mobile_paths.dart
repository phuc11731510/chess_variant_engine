import 'dart:io';

import '../config/desktop_settings.dart' show HomePaths;
import 'android_paths.dart';

/// [HomePaths] của app FairyZero trên điện thoại: engine nằm trong app (FFI), nhật ký ván và cài đặt trong thư mục
/// external-files RIÊNG của app (`/storage/emulated/0/Android/data/vn.fairyzero.gui/files`: xem / chép được bằng trình quản
/// lý tệp hay `adb pull`). Thế khởi đầu ngẫu nhiên: `sinh_the_khoi_dau.py` chạy bằng Python trong app, như lúc sinh dữ liệu.
class MobilePaths implements HomePaths {
  final String files;
  MobilePaths._(this.files);

  static Future<MobilePaths> open() async {
    final d = await AndroidPaths.externalFilesDir();
    if (d == null || d.isEmpty) throw const FileSystemException('Không xác định được thư mục riêng của app');
    return MobilePaths._(d);
  }

  @override
  String? get engine => null;
  @override
  String get logDir => '$files/tu_dau_log';
  @override
  String get playLogDir => '$files/choi_log';
  @override
  String? get layMang => null;
  @override
  String get settingsPath => '$files/cai_dat.json';

  /// Thế mới mỗi lần, của chính `sinh_the_khoi_dau.py` chạy bằng Python trong app (Chaquopy, MainActivity.kt).
  /// [cu] = bản cũ (10 Tốt + 5 Sergeant), false = bản mới (8 Tốt + 4 Sergeant).
  @override
  Future<String?> randomStartFen({bool cu = false}) async {
    try {
      return await AndroidPaths.randomStartFen(cu: cu);
    } catch (_) {
      return null;
    }
  }
}
