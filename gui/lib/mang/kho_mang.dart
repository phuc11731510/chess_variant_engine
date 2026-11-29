import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../platform/android_paths.dart';
import 'doi_gpu.dart';
import 'doi_pt.dart';

/// Release chứa `gen<N>.pt` của mọi đời (kho công khai: hỏi API không cần đăng nhập được 60 lần / giờ / địa chỉ IP;
/// máy tính hỏi bằng token của `gh` nếu có, xem [KhoMang._ghToken]). Tải tệp không tính vào hạn mức này.
const String kReleaseApi = 'https://api.github.com/repos/phuc11731510/chess_variant_engine';
const String kReleaseTag = 'NN_Model';
const String kReleaseDownload = 'https://github.com/phuc11731510/chess_variant_engine/releases/download/NN_Model';

/// Một mạng đã tải và đổi xong, trong `<kho>/gen<N>/`.
class MangDaTai {
  final int gen;
  final String dir;
  final int bytes;
  final DateTime when;
  const MangDaTai(this.gen, this.dir, this.bytes, this.when);
  String get onnx => '$dir/$kTenKhung';

  /// Máy tính: `gen<N>.onnx` xuất bằng chính hàm của train.py (`lay_mang.py onnx`: đồ thị có gộp phép tính, DirectML trên
  /// Iris Xe nhanh hơn khung ~40%, đo 2026-11-29: 141 / 99 lượt mỗi giây ở lô 32); null nếu chưa có.
  String? get fusedOnnx {
    final f = File('$dir/gen$gen.onnx');
    return f.existsSync() ? f.path : null;
  }

  /// Mạng engine máy tính nên nạp: bản gộp nếu có, không thì khung.
  String get desktopOnnx => fusedOnnx ?? onnx;

  /// Mạng GPU (TFLite) của đời này; có thể chưa tạo (mạng tải trước khi app có GPU): [KhoMang.ensureGpu].
  String get gpu => '$dir/$kTenGpu';
}

/// Một `gen<N>.pt` trên Release.
class MangTrenRelease {
  final int gen;
  final int bytes;
  final String url;
  final DateTime updated;
  const MangTrenRelease(this.gen, this.bytes, this.url, this.updated);
}

/// Tiến độ tải một mạng: [done]/[total] byte khi đang tải; [converting] khi đang đổi; [error] hoặc [finished] ở cuối.
class TaiTienDo {
  final int done, total;
  final bool converting, finished;

  /// Máy tính: đang xuất bản ONNX gộp phép tính bằng Python ([KhoMang.xuatOnnxGop]).
  final bool fusing;
  final String? error;
  const TaiTienDo({this.done = 0, this.total = 0, this.converting = false, this.fusing = false, this.finished = false,
      this.error});
}

final RegExp _genDir = RegExp(r'^gen(\d+)$');
final RegExp _genPt = RegExp(r'^gen(\d+)\.pt$');

/// Tên tệp / thư mục cuối của [path] (Windows dùng `\`, Android `/`).
String tenTep(String path) => path.split(RegExp(r'[\\/]')).last;

/// Kho mạng của app: thư mục `mang/` trong chỗ riêng của app (Android: gỡ app là sạch; Windows:
/// `%LOCALAPPDATA%\FairyZero\mang`). Mỗi mạng là một thư mục `gen<N>/` gồm khung đồ thị (asset
/// `assets/mang/khung.onnx`), tệp trọng số đổi từ `gen<N>.pt` và dấu `xong.txt`.
class KhoMang {
  final String root;
  KhoMang._(this.root);

  /// Máy tính: `custom_engine/python/lay_mang.py` (đặt bởi màn hình chính). Có thì mỗi mạng tải về được xuất thêm
  /// `gen<N>.onnx` (xem [MangDaTai.fusedOnnx]) bằng `py -3`; không có Python / lỗi thì chỉ dùng khung.
  static String? layMangPy;

  /// Xuất `gen<N>.onnx` từ [pt] vào thư mục mạng [dir] bằng [layMangPy]; true = có tệp.
  static Future<bool> xuatOnnxGop(String pt, String dir, int gen) async {
    final py = layMangPy;
    if (Platform.isAndroid || py == null || !File(py).existsSync()) return false;
    final sep = Platform.pathSeparator;
    final dichPt = '$dir${sep}gen$gen.pt', dich = '$dir${sep}gen$gen.onnx';
    try {
      File(pt).copySync(dichPt);
      final r = await Process.run('py', ['-3', py, 'onnx', dich, '--rel', kReleaseDownload],
              environment: {'PYTHONIOENCODING': 'utf-8'})
          .timeout(const Duration(minutes: 5));
      return r.exitCode == 0 && File(dich).existsSync();
    } catch (_) {
      return false;
    } finally {
      try {
        File(dichPt).deleteSync();
      } catch (_) {}
    }
  }

  static KhoMang? _shared;

  /// Kho của app (một bản dùng chung); dọn các tệp dở dang của lần tải bị ngắt.
  static Future<KhoMang> open() async {
    if (_shared != null) return _shared!;
    final files = Platform.isAndroid ? await AndroidPaths.externalFilesDir() : desktopDataDir();
    if (files == null || files.isEmpty) throw const FileSystemException('Không xác định được thư mục riêng của app');
    final k = KhoMang._('$files/mang');
    Directory(k.root).createSync(recursive: true);
    for (final e in Directory(k.root).listSync(followLinks: false)) {
      final n = tenTep(e.path);
      if (n.endsWith('.tai') || n.endsWith('.tam')) {
        try {
          e.deleteSync(recursive: true);
        } on FileSystemException {
          // để lần sau
        }
      }
    }
    return _shared = k;
  }

  /// Các mạng đã đổi xong, đời mới nhất trước.
  List<MangDaTai> local() {
    final out = <MangDaTai>[];
    final d = Directory(root);
    if (!d.existsSync()) return out;
    for (final e in d.listSync(followLinks: false)) {
      final m = _genDir.firstMatch(tenTep(e.path));
      if (e is! Directory || m == null) continue;
      final done = File('${e.path}/$kTenXong');
      if (!done.existsSync()) continue;
      var bytes = 0;
      for (final f in e.listSync(followLinks: false)) {
        if (f is File) bytes += f.lengthSync();
      }
      out.add(MangDaTai(int.parse(m.group(1)!), e.path, bytes, done.lastModifiedSync()));
    }
    out.sort((a, b) => b.gen.compareTo(a.gen));
    return out;
  }

  MangDaTai? find(int gen) {
    for (final m in local()) {
      if (m.gen == gen) return m;
    }
    return null;
  }

  int get totalBytes => local().fold(0, (a, m) => a + m.bytes);

  /// Đường dẫn mạng GPU của [m]; tạo từ tệp trọng số của khung ONNX nếu chưa có (một lần, ~1-2 giây, trong isolate).
  Future<String> ensureGpu(MangDaTai m) async {
    if (File(m.gpu).existsSync()) return m.gpu;
    final khung = (await rootBundle.load('assets/mang/khung_gpu_b16.tflite')).buffer.asUint8List();
    final bangGpu = await rootBundle.loadString('assets/mang/bang_ghep_gpu_b16.json');
    final bang = await rootBundle.loadString('assets/mang/bang_ghep.json');
    await taoMangGpuNen(dir: m.dir, khungGpu: khung, bangGpuJson: bangGpu, bangGhepJson: bang);
    return m.gpu;
  }

  void delete(int gen) {
    final d = Directory('$root/gen$gen');
    if (d.existsSync()) d.deleteSync(recursive: true);
  }

  /// Danh sách `gen<N>.pt` trên Release, đời mới nhất trước (hỏi theo trang 100 tệp).
  Future<List<MangTrenRelease>> remote() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final rel = await _getJson(c, '$kReleaseApi/releases/tags/$kReleaseTag') as Map<String, dynamic>;
      final id = rel['id'];
      final out = <MangTrenRelease>[];
      for (var page = 1;; page++) {
        final list = await _getJson(c, '$kReleaseApi/releases/$id/assets?per_page=100&page=$page') as List;
        for (final a in list.cast<Map<String, dynamic>>()) {
          final m = _genPt.firstMatch(a['name'] as String);
          if (m == null || a['state'] != 'uploaded') continue;
          out.add(MangTrenRelease(int.parse(m.group(1)!), a['size'] as int, a['browser_download_url'] as String,
              DateTime.parse(a['updated_at'] as String).toLocal()));
        }
        if (list.length < 100) break;
      }
      out.sort((a, b) => b.gen.compareTo(a.gen));
      return out;
    } finally {
      c.close(force: true);
    }
  }

  /// Token GitHub để hỏi API (5000 lần / giờ / tài khoản thay vì 60 lần / giờ / địa chỉ IP, mà IP nhà thì mọi máy
  /// dùng chung): biến môi trường `GH_TOKEN` / `GITHUB_TOKEN`, không có thì `gh auth token` (máy tính đã đăng nhập
  /// `gh`). Hỏi một lần mỗi lần chạy app; null = hỏi không đăng nhập. Token chỉ nằm trong bộ nhớ, không ghi ra đâu.
  static Future<String?>? _token;

  static Future<String?> _ghToken() async {
    if (Platform.isAndroid) return null;
    final env = Platform.environment;
    for (final k in ['GH_TOKEN', 'GITHUB_TOKEN']) {
      final v = env[k]?.trim();
      if (v != null && v.isNotEmpty) return v;
    }
    try {
      final r = await Process.run('gh', ['auth', 'token', '--hostname', 'github.com'])
          .timeout(const Duration(seconds: 10));
      final t = (r.stdout as String).trim();
      return r.exitCode == 0 && t.isNotEmpty && !t.contains(RegExp(r'\s')) ? t : null;
    } catch (_) {
      return null; // không có gh
    }
  }

  static Future<Object?> _getJson(HttpClient c, String url) async {
    final token = await (_token ??= _ghToken());
    var res = await _get(c, url, token);
    if (res.statusCode == 401 && token != null) {
      // token hết hạn / bị thu hồi: bỏ token cho tới lần chạy sau, hỏi lại không đăng nhập
      await res.drain<void>();
      _token = Future.value(null);
      res = await _get(c, url, null);
    }
    final body = await res.transform(utf8.decoder).join();
    final left = res.headers.value('x-ratelimit-remaining');
    if (res.statusCode == 429 || (res.statusCode == 403 && left == '0')) {
      final reset = int.tryParse(res.headers.value('x-ratelimit-reset') ?? '');
      final at = reset == null ? null : DateTime.fromMillisecondsSinceEpoch(reset * 1000).toLocal();
      final when = at == null ? 'ít phút nữa' : '${at.hour}:${at.minute.toString().padLeft(2, '0')}';
      throw HttpException(token != null
          ? 'GitHub tạm chặn tài khoản gh vì hỏi quá nhiều (5000 lần / giờ); mở lại được lúc $when'
          : 'GitHub tạm chặn địa chỉ IP này (60 lần / giờ khi không đăng nhập); mở lại được lúc $when. '
              'Đăng nhập gh (gh auth login) để hỏi bằng tài khoản');
    }
    if (res.statusCode != 200) throw HttpException('GitHub trả mã ${res.statusCode}');
    return jsonDecode(body);
  }

  static Future<HttpClientResponse> _get(HttpClient c, String url, String? token) async {
    final req = await c.getUrl(Uri.parse(url));
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    req.headers.set(HttpHeaders.userAgentHeader, 'fairyzero-xem');
    if (token != null) req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    return req.close().timeout(const Duration(seconds: 30));
  }

  /// Tải `gen<N>.pt` rồi đổi thành thư mục mạng; xong thì xoá `.pt`. Huỷ bằng cách huỷ đăng ký luồng.
  Stream<TaiTienDo> download(MangTrenRelease r) {
    late StreamController<TaiTienDo> ctl;
    HttpClient? c;
    var cancelled = false;
    final pt = File('$root/gen${r.gen}.pt.tai');

    Future<void> run() async {
      try {
        c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
        final req = await c!.getUrl(Uri.parse(r.url)); // GitHub chuyển hướng sang máy chứa tệp: HttpClient tự theo
        req.headers.set(HttpHeaders.userAgentHeader, 'fairyzero-xem');
        final res = await req.close();
        if (res.statusCode != 200) throw HttpException('tải trả mã ${res.statusCode}');
        final total = res.contentLength > 0 ? res.contentLength : r.bytes;
        final sink = pt.openWrite();
        var done = 0, last = 0;
        try {
          await for (final chunk in res) {
            if (cancelled) throw const _Huy();
            sink.add(chunk);
            done += chunk.length;
            if (done - last >= 1 << 18 || done == total) {
              last = done;
              ctl.add(TaiTienDo(done: done, total: total));
            }
          }
        } finally {
          await sink.close();
        }
        if (done != r.bytes) throw HttpException('tải được $done byte, Release ghi ${r.bytes} byte');
        ctl.add(TaiTienDo(done: done, total: total, converting: true));
        final khung = (await rootBundle.load('assets/mang/$kTenKhung')).buffer.asUint8List();
        final bang = await rootBundle.loadString('assets/mang/bang_ghep.json');
        final src = pt.path, dst = '$root/gen${r.gen}';
        await doiPtNen(ptPath: src, dich: dst, khung: khung, bangGhepJson: bang);
        // Mạng GPU (TFLite, chỉ Android) cùng lúc (lỗi ở bước này không làm hỏng mạng CPU vừa đổi: lần dùng GPU đầu tiên
        // sẽ thử tạo lại). Máy tính chạy chính khung ONNX (DirectML / CPU).
        if (!Platform.isAndroid && layMangPy != null) {
          ctl.add(TaiTienDo(done: done, total: total, fusing: true));
          await xuatOnnxGop(src, dst, r.gen);           // lỗi: vẫn dùng được khung
        }
        if (Platform.isAndroid) {
          try {
            final khungGpu = (await rootBundle.load('assets/mang/khung_gpu_b16.tflite')).buffer.asUint8List();
            final bangGpu = await rootBundle.loadString('assets/mang/bang_ghep_gpu_b16.json');
            await taoMangGpuNen(dir: dst, khungGpu: khungGpu, bangGpuJson: bangGpu, bangGhepJson: bang);
          } catch (_) {}
        }
        ctl.add(const TaiTienDo(finished: true));
      } on _Huy {
        // người dùng huỷ
      } catch (e) {
        if (!cancelled) ctl.add(TaiTienDo(error: '$e'));
      } finally {
        c?.close(force: true);
        try {
          if (pt.existsSync()) pt.deleteSync();
        } on FileSystemException {
          // open() dọn lần sau
        }
        await ctl.close();
      }
    }

    ctl = StreamController<TaiTienDo>(
      onListen: run,
      onCancel: () {
        cancelled = true;
        c?.close(force: true);
      },
    );
    return ctl.stream;
  }
}

/// Thư mục dữ liệu của app trên máy tính (kho mạng, cài đặt): `%LOCALAPPDATA%\FairyZero` (Windows), `~/.fairyzero`.
String? desktopDataDir() {
  final env = Platform.environment;
  final local = env['LOCALAPPDATA'];
  if (local != null && local.isNotEmpty) return '$local\\FairyZero';
  final home = env['HOME'] ?? env['USERPROFILE'];
  return home == null ? null : '$home/.fairyzero';
}

/// [doiPt] trong một isolate riêng (đọc 20 MB và chép byte không làm khựng giao diện). Hàm đứng riêng để bao đóng gửi
/// sang isolate chỉ mang các tham số: một bao đóng viết bên trong [KhoMang.download] mang theo cả ngữ cảnh của hàm đó
/// (StreamController, HttpClient), là những thứ không gửi sang isolate được.
Future<void> doiPtNen({required String ptPath, required String dich, required Uint8List khung, required String bangGhepJson}) =>
    Isolate.run(() => doiPt(ptPath: ptPath, dich: dich, khung: khung, bangGhepJson: bangGhepJson));

class _Huy implements Exception {
  const _Huy();
}

/// "20,3 MB"
String coTep(int bytes) {
  if (bytes >= 1 << 30) return '${(bytes / (1 << 30)).toStringAsFixed(2).replaceAll('.', ',')} GB';
  return '${(bytes / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}
