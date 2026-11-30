import 'dart:io';

/// Nhật ký một ván (tự đấu, hoặc chơi với máy): mỗi nước engine đi, ghi đúng lệnh `position` đã gửi (có đủ
/// dãy nước từ thế gốc nên dựng lại được thế, kể cả bộ đếm luật 50 nước), số lượt
/// tìm / tốc độ thật, và vài nước tốt nhất engine đã cân nhắc (điểm + biến chính).
/// Chơi với máy: mỗi nước của người cũng một mục ([humanEntry], tiêu đề có "người", không có lần tìm), và khi hết
/// ván một dòng `# kết quả: ...` ([result]). Ghi ngay sau mỗi nước (đóng app giữa chừng vẫn còn đủ các nước đã đi)
/// vào `<dir>/<prefix>_<thời điểm>.txt` (mặc định `tu_dau_log/tu_dau_...`); lỗi ghi tệp không bao giờ làm hỏng ván.
class SelfPlayLog {
  final String header;

  /// Thư mục ghi (null = `tu_dau_log` trong thư mục hiện hành) và tiền tố tên tệp.
  final String? dir;
  final String prefix;
  File? _file;
  bool _failed = false;

  SelfPlayLog(this.header, {this.dir, this.prefix = 'tu_dau'});

  /// Ghi nối vào nhật ký ván dở [path] (chơi tiếp): một dòng `# ...` ([header]) báo lần chơi tiếp, rồi các nước sau đó.
  /// Phần đọc lại ([parseReplay]) lấy lệnh `position` cuối cùng nên vẫn đủ cả ván.
  SelfPlayLog.resume(String path, this.header)
      : dir = null,
        prefix = 'choi',
        _file = File(path) {
    _write('$header\n');
  }

  /// Đường dẫn tệp (null nếu chưa ghi gì hoặc không ghi được).
  String? get path => _file?.path;

  void entry({
    required int ply,
    required String positionCmd,
    required Map<int, String> infos,
    required List<String> stats,
    required String bestmove,
  }) {
    if (_failed) return;
    try {
      _file ??= _open();
      final b = StringBuffer()
        ..writeln('--- nửa nước ${ply + 1} (${ply.isEven ? "trắng" : "đen"} đi) → $bestmove')
        ..writeln(positionCmd);
      for (final k in (infos.keys.toList()..sort())) {
        b.writeln('  ${infos[k]}');
      }
      // N = số lượt tìm, P = xác suất ban đầu (prior) của mạng, Q = giá trị nước đó từ phía người đi.
      for (final s in stats) {
        b.writeln('    $s');
      }
      _file!.writeAsStringSync(b.toString(), mode: FileMode.append, flush: true);
    } catch (_) {
      _failed = true;
    }
  }

  /// Nước [move] của NGƯỜI ở nửa nước [ply] (0 = nước đầu) từ thế [positionCmd]; không có lần tìm.
  void humanEntry({required int ply, required String positionCmd, required String move}) =>
      _write('--- nửa nước ${ply + 1} (${ply.isEven ? "trắng" : "đen"} đi · người) → $move\n$positionCmd\n');

  /// Dòng kết quả khi hết ván (chỉ ghi nếu tệp đã có nước nào).
  void result(String text) {
    if (_file != null) _write('# kết quả: $text\n');
  }

  void _write(String text) {
    if (_failed) return;
    try {
      _file ??= _open();
      _file!.writeAsStringSync(text, mode: FileMode.append, flush: true);
    } catch (_) {
      _failed = true;
    }
  }

  File _open() {
    final dir = Directory(this.dir ?? 'tu_dau_log')..createSync(recursive: true);
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        '${prefix}_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}.txt';
    final f = File('${dir.path}${Platform.pathSeparator}$name');
    f.writeAsStringSync('$header\n');
    return f;
  }
}
