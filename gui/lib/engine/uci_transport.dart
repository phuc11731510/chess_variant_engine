import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'uci_process_engine.dart' show EngineException;

/// Đường truyền các dòng UCI giữa GUI và engine. [UciProcessEngine] chỉ nói UCI qua đây, nên cùng một bộ xử lý (bảng tìm
/// kiếm, nhật ký ván, xem tự đấu, chơi với máy) chạy được với engine là một tiến trình riêng (máy tính, [ProcessTransport])
/// lẫn engine nằm ngay trong app (Android, `FfiUciTransport` trong native_ffi_engine.dart: Android không cho app chạy tệp
/// thực thi tải về / đóng gói theo cách thường).
abstract interface class UciTransport {
  /// Mở engine; mỗi dòng engine in ra được giao cho [onLine] (bất đồng bộ, theo thứ tự).
  Future<void> open(void Function(String line) onLine);

  /// Gửi một dòng lệnh UCI.
  void send(String line);

  /// Đóng engine (sau `quit`).
  Future<void> close();
}

/// Engine là tiến trình `<enginePath> --uci-nn`, nói UCI qua stdin / stdout.
class ProcessTransport implements UciTransport {
  final String enginePath;
  ProcessTransport(this.enginePath);

  Process? _proc;
  StreamSubscription<String>? _out, _err;

  @override
  Future<void> open(void Function(String line) onLine) async {
    final exe = File(enginePath);
    if (!exe.existsSync()) throw EngineException('Khong tim thay engine: $enginePath');
    // workingDirectory = thư mục engine để DLL (onnxruntime...) + model tương đối resolve đúng.
    _proc = await Process.start(exe.absolute.path, const ['--uci-nn'], workingDirectory: exe.parent.absolute.path);
    _out = _proc!.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(onLine);
    _err = _proc!.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) {
          // ignore: avoid_print
          print('[engine:stderr] $l');
        });
  }

  @override
  void send(String line) => _proc?.stdin.writeln(line);

  @override
  Future<void> close() async {
    await _out?.cancel();
    await _err?.cancel();
    _proc?.kill();
    _proc = null;
  }
}
