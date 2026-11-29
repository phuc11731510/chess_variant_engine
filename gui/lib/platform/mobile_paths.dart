import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

import '../config/desktop_settings.dart' show HomePaths;
import 'android_paths.dart';

/// [HomePaths] của app FairyZero trên điện thoại: engine nằm trong app (FFI), nhật ký ván và cài đặt trong thư mục
/// external-files RIÊNG của app (`/storage/emulated/0/Android/data/vn.fairyzero.gui/files`: xem / chép được bằng trình quản
/// lý tệp hay `adb pull`). Thế khởi đầu ngẫu nhiên bốc từ `assets/the_khoi_dau.txt.gz`: 20.000 thế do chính
/// `sinh_the_khoi_dau.py` sinh (bộ lấy mẫu đều như lúc sinh dữ liệu; điện thoại không có Python).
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

  static List<String>? _fens;
  static final Random _rng = Random.secure();

  @override
  Future<String?> randomStartFen() async {
    try {
      _fens ??= String.fromCharCodes(gzip.decode((await rootBundle.load('assets/the_khoi_dau.txt.gz')).buffer.asUint8List()))
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty && !l.startsWith('#'))
          .toList();
      final f = _fens!;
      return f.isEmpty ? null : f[_rng.nextInt(f.length)];
    } catch (_) {
      return null;
    }
  }
}
