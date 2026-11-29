import 'dart:convert';
import 'dart:io';

import '../mang/kho_mang.dart' show desktopDataDir;
import 'launch_config.dart';

/// Máy nghĩ mỗi nước theo số lượt thăm cố định hay thời gian cố định.
enum ThinkMode { visits, time }

/// Thư mục của kho mã trên máy tính, tìm từ chỗ đặt app: đi ngược lên từ `fairyzero_gui.exe` tới thư mục có
/// `custom_engine/` (app build nằm ở `gui/build/windows/x64/runner/Release/`).
class RepoPaths {
  final String root;
  const RepoPaths(this.root);

  String get engine => _j([root, 'custom_engine', 'build-dml', 'custom_engine.exe']);
  String get logDir => _j([root, 'tu_dau_log']);
  String get startGenerator => _j([root, 'custom_engine', 'python', 'sinh_the_khoi_dau.py']);
  String get layMang => _j([root, 'custom_engine', 'python', 'lay_mang.py']);

  static String _j(List<String> parts) => parts.join(Platform.pathSeparator);

  /// Kho chứa [start] (mặc định: thư mục của app đang chạy) hoặc một thư mục cha của nó; null nếu không thấy.
  static RepoPaths? detect([String? start]) {
    var d = Directory(start ?? File(Platform.resolvedExecutable).parent.path).absolute;
    for (var i = 0; i < 10; i++) {
      if (Directory(_j([d.path, 'custom_engine'])).existsSync() && Directory(_j([d.path, 'gui'])).existsSync()) {
        return RepoPaths(d.path);
      }
      final up = d.parent;
      if (up.path == d.path) break;
      d = up;
    }
    return null;
  }

  /// Một thế khởi đầu ngẫu nhiên y như lúc sinh dữ liệu và arena (`sinh_the_khoi_dau.py --n 1`, cần `py -3`); null nếu
  /// không sinh được (không có Python, bộ sinh lỗi).
  Future<String?> randomStartFen() async {
    final out = File(_j([Directory.systemTemp.path, 'fz_the_khoi_dau_$pid.txt']));
    try {
      final r = await Process.run('py', ['-3', startGenerator, '--n', '1', '--out', out.path])
          .timeout(const Duration(seconds: 60));
      if (r.exitCode != 0 || !out.existsSync()) return null;
      for (final l in out.readAsLinesSync()) {
        final t = l.trim();
        if (t.isNotEmpty && !t.startsWith('#')) return t;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      try {
        if (out.existsSync()) out.deleteSync();
      } catch (_) {}
    }
  }
}

/// Cài đặt của màn hình chính trên máy tính, nhớ giữa các lần mở (`%LOCALAPPDATA%\FairyZero\cai_dat.json`).
class DesktopSettings {
  /// 'dml' (GPU qua DirectML) hoặc 'cpu'.
  String provider;

  /// Đời mạng trong Kho mạng (null = đời mới nhất đã tải).
  int? netGen;

  // Xem tự đấu. Mặc định (chủ dự án 2026-11-29): 8000 lượt / nước, nhiệt độ 0,5 cả ván, bỏ nước kém quá 70,44 Elo
  // như sinh dữ liệu, KHÔNG nhiễu Dirichlet (xem mạng đánh tốt nhất), thế khởi đầu ngẫu nhiên như sinh dữ liệu.
  ThinkMode spMode;
  int spVisits;
  int spMs;
  double spTemperature;
  double spEloCutoff;
  bool spNoise;
  bool spRandomStart;

  // Chơi với máy.
  ThinkMode plMode;
  int plVisits;
  int plMs;
  bool plWhite;
  bool plRandomStart;

  /// Chơi với máy: nhiệt độ chọn nước (0 = luôn đi nước tốt nhất), ngưỡng Elo (chỉ có tác dụng khi nhiệt độ > 0), nhiễu.
  double plTemperature;
  double plEloCutoff;
  bool plNoise;

  DesktopSettings({
    this.provider = 'dml',
    this.netGen,
    this.spMode = ThinkMode.visits,
    this.spVisits = 8000,
    this.spMs = 10000,
    this.spTemperature = 0.5,
    this.spEloCutoff = LaunchConfig.trainingEloCutoff,
    this.spNoise = false,
    this.spRandomStart = true,
    this.plMode = ThinkMode.visits,
    this.plVisits = 800,
    this.plMs = 5000,
    this.plWhite = true,
    this.plRandomStart = true,
    this.plTemperature = 0,
    this.plEloCutoff = LaunchConfig.trainingEloCutoff,
    this.plNoise = false,
  });

  Map<String, Object?> toJson() => {
    'provider': provider,
    'netGen': netGen,
    'spMode': spMode.name,
    'spVisits': spVisits,
    'spMs': spMs,
    'spTemperature': spTemperature,
    'spEloCutoff': spEloCutoff,
    'spNoise': spNoise,
    'spRandomStart': spRandomStart,
    'plMode': plMode.name,
    'plVisits': plVisits,
    'plMs': plMs,
    'plWhite': plWhite,
    'plRandomStart': plRandomStart,
    'plTemperature': plTemperature,
    'plEloCutoff': plEloCutoff,
    'plNoise': plNoise,
  };

  /// Đọc lại từ [j]; khoá thiếu / sai kiểu giữ mặc định.
  factory DesktopSettings.fromJson(Map<String, Object?> j) {
    final d = DesktopSettings();
    T pick<T>(String k, T def) => j[k] is T ? j[k] as T : def;
    int posInt(String k, int def) {
      final v = j[k];
      return v is int && v > 0 ? v : def;
    }

    double nonNeg(String k, double def) {
      final v = j[k];
      return v is num && v >= 0 ? v.toDouble() : def;
    }

    ThinkMode mode(String k, ThinkMode def) =>
        ThinkMode.values.firstWhere((m) => m.name == j[k], orElse: () => def);
    final p = pick<String>('provider', d.provider);
    return DesktopSettings(
      provider: LaunchConfig.validProviders.contains(p) ? p : d.provider,
      netGen: j['netGen'] is int ? j['netGen'] as int : null,
      spMode: mode('spMode', d.spMode),
      spVisits: posInt('spVisits', d.spVisits),
      spMs: posInt('spMs', d.spMs),
      spTemperature: nonNeg('spTemperature', d.spTemperature),
      spEloCutoff: nonNeg('spEloCutoff', d.spEloCutoff),
      spNoise: pick<bool>('spNoise', d.spNoise),
      spRandomStart: pick<bool>('spRandomStart', d.spRandomStart),
      plMode: mode('plMode', d.plMode),
      plVisits: posInt('plVisits', d.plVisits),
      plMs: posInt('plMs', d.plMs),
      plWhite: pick<bool>('plWhite', d.plWhite),
      plRandomStart: pick<bool>('plRandomStart', d.plRandomStart),
      plTemperature: nonNeg('plTemperature', d.plTemperature),
      plEloCutoff: nonNeg('plEloCutoff', d.plEloCutoff),
      plNoise: pick<bool>('plNoise', d.plNoise),
    );
  }

  static String? get defaultPath {
    final dir = desktopDataDir();
    return dir == null ? null : '$dir${Platform.pathSeparator}cai_dat.json';
  }

  /// Cài đặt đã lưu ở [path] (mặc định [defaultPath]); chưa có / hỏng thì mặc định.
  static DesktopSettings load([String? path]) {
    final p = path ?? defaultPath;
    try {
      if (p != null && File(p).existsSync()) {
        final j = jsonDecode(File(p).readAsStringSync());
        if (j is Map<String, Object?>) return DesktopSettings.fromJson(j);
      }
    } catch (_) {}
    return DesktopSettings();
  }

  /// Ghi qua tệp tạm rồi đổi tên (không để lại tệp ghi dở). Lỗi ghi bỏ qua (chỉ mất phần "nhớ").
  void save([String? path]) {
    final p = path ?? defaultPath;
    if (p == null) return;
    try {
      final f = File(p);
      f.parent.createSync(recursive: true);
      final tam = File('$p.tam')..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(toJson()));
      tam.renameSync(p);
    } catch (_) {}
  }

  /// Cấu hình engine của chế độ xem tự đấu với mạng [model] và thế khởi đầu [startFen].
  LaunchConfig selfPlayConfig({required String engine, required String model, String? startFen, String? logDir}) =>
      LaunchConfig(
        enginePath: engine,
        modelPath: model,
        provider: provider,
        visits: spMode == ThinkMode.visits ? spVisits : null,
        movetimeMs: spMode == ThinkMode.time ? spMs : null,
        selfPlay: true,
        startFen: startFen,
        temperaturePermille: (spTemperature * 1000).round(),
        tempCutoffPly: 0,
        eloCutoff: spEloCutoff,
        rootNoise: spNoise,
        logDir: logDir,
      );

  /// Cấu hình engine của chế độ chơi với máy.
  LaunchConfig playConfig({required String engine, required String model, String? startFen}) => LaunchConfig(
    enginePath: engine,
    modelPath: model,
    provider: provider,
    visits: plMode == ThinkMode.visits ? plVisits : null,
    movetimeMs: plMode == ThinkMode.time ? plMs : null,
    humanPlaysWhite: plWhite,
    startFen: startFen,
    temperaturePermille: (plTemperature * 1000).round(),
    eloCutoff: plEloCutoff,
    rootNoise: plNoise,
  );
}
