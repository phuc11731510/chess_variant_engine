import 'dart:convert';
import 'dart:io';

import '../mang/kho_mang.dart' show desktopDataDir;
import 'launch_config.dart';

/// Máy nghĩ mỗi nước theo số lượt thăm cố định hay thời gian cố định.
enum ThinkMode { visits, time }

/// Kiểu thế khởi đầu ngẫu nhiên (GUI cho chọn):
/// - [moi]: 8 Tốt + 4 Sergeant, quân thêm +1 bốc ngẫu nhiên trong Hậu/Tượng/Xe/Centaur;
/// - [moiMa]: 8 Tốt + 4 Sergeant, quân thêm +1 luôn là Mã (mỗi bên đúng 3 Mã);
/// - [cu]: 10 Tốt + 5 Sergeant (bản trước).
enum StartKind { moi, moiMa, cu }

/// Thư mục của kho mã trên máy tính, tìm từ chỗ đặt app: đi ngược lên từ `fairyzero_gui.exe` tới thư mục có
/// `custom_engine/` (app build nằm ở `gui/build/windows/x64/runner/Release/`).
/// Chỗ của những thứ màn hình chính cần: engine, nhật ký ván, cài đặt, bộ sinh thế khởi đầu. Máy tính: [RepoPaths] (kho mã);
/// điện thoại: `MobilePaths` (engine nằm trong app, thư mục riêng của app).
abstract interface class HomePaths {
  /// Tệp engine chạy thành tiến trình riêng; null = engine nằm trong app (Android, FFI).
  String? get engine;

  /// Nhật ký ván tự đấu (tu_dau_*.txt) và ván chơi với máy (choi_*.txt).
  String get logDir;
  String get playLogDir;

  /// `lay_mang.py` để xuất bản ONNX gộp phép tính (máy tính có Python); null = không có.
  String? get layMang;

  /// Tệp cài đặt (null = [DesktopSettings.defaultPath]).
  String? get settingsPath;

  /// Một thế khởi đầu ngẫu nhiên như lúc sinh dữ liệu; null nếu không có.
  /// [kind] chọn bản 8 Tốt + 4 Sergeant (quân thêm ngẫu nhiên hay luôn là Mã) hoặc bản cũ 10 Tốt + 5 Sergeant.
  Future<String?> randomStartFen({StartKind kind = StartKind.moi});
}

class RepoPaths implements HomePaths {
  final String root;
  const RepoPaths(this.root);

  @override
  String get engine => _j([root, 'custom_engine', 'build-dml', 'custom_engine.exe']);
  @override
  String get logDir => _j([root, 'tu_dau_log']);

  /// Nhật ký các ván chơi với máy (choi_*.txt).
  @override
  String get playLogDir => _j([root, 'choi_log']);
  String get startGenerator => _j([root, 'custom_engine', 'python', 'sinh_the_khoi_dau.py']);
  String get startGeneratorMa => _j([root, 'custom_engine', 'python', 'sinh_the_khoi_dau_ma.py']);
  String get startGeneratorCu => _j([root, 'custom_engine', 'python', 'sinh_the_khoi_dau_cu.py']);
  @override
  String get layMang => _j([root, 'custom_engine', 'python', 'lay_mang.py']);
  @override
  String? get settingsPath => null;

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

  /// Một thế khởi đầu ngẫu nhiên y như lúc sinh dữ liệu và arena (`sinh_the_khoi_dau*.py --n 1`, cần `py -3`); null nếu
  /// không sinh được (không có Python, bộ sinh lỗi).
  @override
  Future<String?> randomStartFen({StartKind kind = StartKind.moi}) async {
    final out = File(_j([Directory.systemTemp.path, 'fz_the_khoi_dau_$pid.txt']));
    try {
      final generator = switch (kind) {
        StartKind.moi => startGenerator,
        StartKind.moiMa => startGeneratorMa,
        StartKind.cu => startGeneratorCu,
      };
      final r = await Process.run('py', ['-3', generator, '--n', '1', '--out', out.path])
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

/// Tham số tìm kiếm "nâng cao" của một chế độ (xem tự đấu / chơi với máy): mặc định như lúc sinh dữ liệu
/// ([LaunchConfig.trainingUciOptions]). [uciOptions] đổi chúng thành các `setoption` gửi SAU CÙNG (ghi đè mặc định của chế độ).
class SearchParams {
  double cpuct;
  double cpuctFactor;
  double policyTemp;
  /// Hệ số giảm FPU (fpu-strategy reduction, mặc định): nước chưa thăm tính Q = Q nút cha − fpuValue × √(tổng prior các
  /// nước đã thăm); 0 = Q nút cha (sinh dữ liệu).
  double fpuValue;
  double noiseEpsilon; // chỉ dùng khi bật nhiễu Dirichlet
  double noiseAlpha;

  /// Số lượt thăm gom thành một lô / cỡ lô gửi lên mạng; null = tự động (CPU 32 / 16, DirectML 64 / 64).
  int? minibatch;
  int? fixedBatch;

  /// Số thế trong bộ đệm đánh giá của mạng. Điện thoại: bộ đệm gọn (nn-cache-compact, ~300 byte / thế thay cho ~1,7 KB) và
  /// tối đa [LaunchConfig.mobileNnCacheMax]: 2.000.000 thế kiểu thường giữ sẵn ~3,4 GB ngay khi engine khởi động, Android
  /// tắt app vì thiếu bộ nhớ (Galaxy A36, 7,5 GB, 2026-11-29).
  int nnCache;
  bool reuseTree;
  bool twoFoldDraws;
  bool stickyEndgames;

  /// Tự đấu: số nửa nước tối đa, tới đó tính hoà (như --max-moves 400 của sinh dữ liệu); 0 = không giới hạn.
  int maxPlies;

  /// Tuỳ chọn UCI khác, mỗi dòng `tên = giá trị` (dòng trống / bắt đầu bằng # bỏ qua); gửi sau cùng.
  String extra;

  SearchParams({
    this.cpuct = 1.5,
    this.cpuctFactor = 0,
    this.policyTemp = 1.0,
    this.fpuValue = 0,
    this.noiseEpsilon = 0.25,
    this.noiseAlpha = 0.15,
    this.minibatch,
    this.fixedBatch,
    int? nnCache,
    this.reuseTree = false,
    this.twoFoldDraws = false,
    this.stickyEndgames = false,
    this.maxPlies = LaunchConfig.selfPlayMaxPlies,
    this.extra = '',
  }) : nnCache = nnCache ?? (Platform.isAndroid ? LaunchConfig.mobileNnCache : 2000000);

  /// Mặc định của chế độ xem tự đấu (như sinh dữ liệu) / chơi với máy (giữ cây, không giới hạn ván).
  factory SearchParams.selfPlay() => SearchParams();
  factory SearchParams.play() => SearchParams(reuseTree: true, maxPlies: 0);

  Map<String, Object?> toJson() => {
    'cpuct': cpuct,
    'cpuctFactor': cpuctFactor,
    'policySoftmaxTemp': policyTemp,
    'fpuValue': fpuValue,
    'noiseEpsilon': noiseEpsilon,
    'noiseAlpha': noiseAlpha,
    'minibatchSize': minibatch,
    'fixedBatch': fixedBatch,
    'nnCacheSize': nnCache,
    'reuseTree': reuseTree,
    'twoFoldDraws': twoFoldDraws,
    'stickyEndgames': stickyEndgames,
    'maxPlies': maxPlies,
    'tuyChonUciKhac': extra,
  };

  /// Đọc lại từ [j] (không phải bảng / khoá thiếu / sai kiểu: giữ mặc định [d]).
  static SearchParams fromJson(Object? j, SearchParams d) {
    if (j is! Map) return d;
    double real(String k, double def) => j[k] is num ? (j[k] as num).toDouble() : def;
    int? optInt(String k, int? def) {
      if (!j.containsKey(k)) return def;
      final v = j[k];
      return v is int && v > 0 ? v : null;
    }

    int nonNegInt(String k, int def) => j[k] is int && (j[k] as int) >= 0 ? j[k] as int : def;
    bool flag(String k, bool def) => j[k] is bool ? j[k] as bool : def;
    return SearchParams(
      cpuct: real('cpuct', d.cpuct),
      cpuctFactor: real('cpuctFactor', d.cpuctFactor),
      policyTemp: real('policySoftmaxTemp', d.policyTemp),
      fpuValue: real('fpuValue', d.fpuValue),
      noiseEpsilon: real('noiseEpsilon', d.noiseEpsilon),
      noiseAlpha: real('noiseAlpha', d.noiseAlpha),
      minibatch: optInt('minibatchSize', d.minibatch),
      fixedBatch: optInt('fixedBatch', d.fixedBatch),
      nnCache: nonNegInt('nnCacheSize', d.nnCache),
      reuseTree: flag('reuseTree', d.reuseTree),
      twoFoldDraws: flag('twoFoldDraws', d.twoFoldDraws),
      stickyEndgames: flag('stickyEndgames', d.stickyEndgames),
      maxPlies: nonNegInt('maxPlies', d.maxPlies),
      extra: j['tuyChonUciKhac'] is String ? j['tuyChonUciKhac'] as String : d.extra,
    );
  }

  /// Các dòng `tên = giá trị` của [extra].
  List<(String, String)> get extraOptions => [
    for (final l in extra.split(RegExp(r'\r?\n')))
      if (l.trim().isNotEmpty && !l.trim().startsWith('#') && l.contains('='))
        (l.substring(0, l.indexOf('=')).trim(), l.substring(l.indexOf('=') + 1).trim()),
  ];

  static String _n(double v) => v == v.roundToDouble() ? v.toStringAsFixed(1) : '$v';

  /// Các `setoption` của bộ tham số này, với nhiễu bật / tắt [noise] (tắt: noise-epsilon 0).
  List<(String, String)> uciOptions({required bool noise}) => [
    ('cpuct', _n(cpuct)),
    ('cpuct-factor', _n(cpuctFactor)),
    ('PolicySoftmaxTemp', _n(policyTemp)),
    ('fpu-value', _n(fpuValue)),
    ('noise-epsilon', noise ? _n(noiseEpsilon) : '0'),
    ('noise-alpha', _n(noiseAlpha)),
    if (minibatch != null) ('minibatch-size', '$minibatch'),
    if (fixedBatch != null) ('FixedBatch', '$fixedBatch'),
    if (Platform.isAndroid) ...[
      ('nn-cache-size', '${nnCache.clamp(0, LaunchConfig.mobileNnCacheMax)}'),
      ('nn-cache-compact', 'true'),
    ] else
      ('nn-cache-size', '$nnCache'),
    ('ReuseTree', '$reuseTree'),
    ('two-fold-draws', '$twoFoldDraws'),
    ('sticky-endgames', '$stickyEndgames'),
    ...extraOptions,
  ];
}

/// Cài đặt của màn hình chính trên máy tính, nhớ giữa các lần mở (`%LOCALAPPDATA%\FairyZero\cai_dat.json`).
class DesktopSettings {
  /// Máy tính: 'dml' (GPU qua DirectML) hoặc 'cpu'. Điện thoại: 'dual' (GPU + CPU cùng lúc), 'gpu' hoặc 'cpu'.
  String provider;

  /// Tệp đã đọc ra cài đặt này; [save] ghi lại vào đó.
  String? path;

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

  /// Kiểu thế khởi đầu: [StartKind.moi] / [StartKind.moiMa] / [StartKind.cu].
  StartKind spStartKind;

  // Chơi với máy.
  ThinkMode plMode;
  int plVisits;
  int plMs;
  bool plWhite;
  bool plRandomStart;

  /// Kiểu thế khởi đầu: [StartKind.moi] / [StartKind.moiMa] / [StartKind.cu].
  StartKind plStartKind;

  /// Chơi với máy: nhiệt độ chọn nước (0 = luôn đi nước tốt nhất), ngưỡng Elo (chỉ có tác dụng khi nhiệt độ > 0), nhiễu.
  double plTemperature;
  double plEloCutoff;
  bool plNoise;

  /// Tham số tìm kiếm nâng cao của từng chế độ.
  SearchParams spAdv;
  SearchParams plAdv;

  DesktopSettings({
    String? provider,
    this.netGen,
    this.spMode = ThinkMode.visits,
    this.spVisits = 8000,
    this.spMs = 10000,
    this.spTemperature = 0.5,
    this.spEloCutoff = LaunchConfig.trainingEloCutoff,
    this.spNoise = false,
    this.spRandomStart = true,
    this.spStartKind = StartKind.moi,
    this.plMode = ThinkMode.visits,
    this.plVisits = 800,
    this.plMs = 5000,
    this.plWhite = true,
    this.plRandomStart = true,
    this.plStartKind = StartKind.moi,
    this.plTemperature = 0,
    this.plEloCutoff = LaunchConfig.trainingEloCutoff,
    this.plNoise = false,
    SearchParams? spAdv,
    SearchParams? plAdv,
  }) : provider = provider ?? (Platform.isAndroid ? 'dual' : 'dml'),
       spAdv = spAdv ?? SearchParams.selfPlay(),
       plAdv = plAdv ?? SearchParams.play();

  /// Các thiết bị chạy mạng chọn được trên máy này.
  static List<String> get providers => Platform.isAndroid ? const ['dual', 'gpu', 'cpu'] : const ['dml', 'cpu'];

  static String providerName(String p) => switch (p) {
    'dml' => 'GPU (DirectML)',
    'dual' => 'GPU + CPU',
    'gpu' => 'GPU',
    _ => 'CPU',
  };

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
    'spStartKind': spStartKind.name,
    'spStartCu': spStartKind == StartKind.cu,   // khoá cũ, để bản GUI trước đọc được
    'plMode': plMode.name,
    'plVisits': plVisits,
    'plMs': plMs,
    'plWhite': plWhite,
    'plRandomStart': plRandomStart,
    'plStartKind': plStartKind.name,
    'plStartCu': plStartKind == StartKind.cu,   // khoá cũ, để bản GUI trước đọc được
    'plTemperature': plTemperature,
    'plEloCutoff': plEloCutoff,
    'plNoise': plNoise,
    'spNangCao': spAdv.toJson(),
    'plNangCao': plAdv.toJson(),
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
    StartKind startKind(String k, String cuKey, StartKind def) {
      final v = j[k];
      if (v is String) {
        for (final x in StartKind.values) {
          if (x.name == v) return x;
        }
      }
      final cu = j[cuKey];   // cài đặt cũ chỉ có khoá bool
      if (cu is bool) return cu ? StartKind.cu : StartKind.moi;
      return def;
    }

    final p = pick<String>('provider', d.provider);
    return DesktopSettings(
      provider: providers.contains(p) ? p : d.provider,
      netGen: j['netGen'] is int ? j['netGen'] as int : null,
      spMode: mode('spMode', d.spMode),
      spVisits: posInt('spVisits', d.spVisits),
      spMs: posInt('spMs', d.spMs),
      spTemperature: nonNeg('spTemperature', d.spTemperature),
      spEloCutoff: nonNeg('spEloCutoff', d.spEloCutoff),
      spNoise: pick<bool>('spNoise', d.spNoise),
      spRandomStart: pick<bool>('spRandomStart', d.spRandomStart),
      spStartKind: startKind('spStartKind', 'spStartCu', d.spStartKind),
      plMode: mode('plMode', d.plMode),
      plVisits: posInt('plVisits', d.plVisits),
      plMs: posInt('plMs', d.plMs),
      plWhite: pick<bool>('plWhite', d.plWhite),
      plRandomStart: pick<bool>('plRandomStart', d.plRandomStart),
      plStartKind: startKind('plStartKind', 'plStartCu', d.plStartKind),
      plTemperature: nonNeg('plTemperature', d.plTemperature),
      plEloCutoff: nonNeg('plEloCutoff', d.plEloCutoff),
      plNoise: pick<bool>('plNoise', d.plNoise),
      spAdv: SearchParams.fromJson(j['spNangCao'], SearchParams.selfPlay()),
      plAdv: SearchParams.fromJson(j['plNangCao'], SearchParams.play()),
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
        if (j is Map<String, Object?>) return DesktopSettings.fromJson(j)..path = p;
      }
    } catch (_) {}
    return DesktopSettings()..path = p;
  }

  /// Ghi qua tệp tạm rồi đổi tên (không để lại tệp ghi dở). Lỗi ghi bỏ qua (chỉ mất phần "nhớ").
  void save([String? path]) {
    final p = path ?? this.path ?? defaultPath;
    if (p == null) return;
    try {
      final f = File(p);
      f.parent.createSync(recursive: true);
      final tam = File('$p.tam')..writeAsStringSync(const JsonEncoder.withIndent('  ').convert(toJson()));
      tam.renameSync(p);
    } catch (_) {}
  }

  /// Cấu hình engine của chế độ xem tự đấu với mạng [model] và thế khởi đầu [startFen].
  /// Điện thoại: [gpuModel] = mạng GPU (.tflite) cho 'gpu' / 'dual', [cpuThreads] = số luồng CPU của mạng.
  LaunchConfig selfPlayConfig({required String engine, required String model, String? startFen, String? logDir,
          String? gpuModel, int? cpuThreads}) =>
      LaunchConfig(
        enginePath: engine,
        modelPath: model,
        provider: provider,
        gpuModelPath: gpuModel,
        cpuThreads: cpuThreads,
        visits: spMode == ThinkMode.visits ? spVisits : null,
        movetimeMs: spMode == ThinkMode.time ? spMs : null,
        selfPlay: true,
        startFen: startFen,
        temperaturePermille: (spTemperature * 1000).round(),
        tempCutoffPly: 0,
        eloCutoff: spEloCutoff,
        rootNoise: spNoise,
        logDir: logDir,
        extraUciOptions: spAdv.uciOptions(noise: spNoise),
        maxPlies: spAdv.maxPlies,
      );

  /// Cấu hình engine của chế độ chơi với máy.
  /// [humanWhite] / [resumeLog]: chơi tiếp một ván dở (bên người cầm và tệp nhật ký lấy từ ván đó, không theo cài đặt).
  LaunchConfig playConfig({required String engine, required String model, String? startFen, String? logDir,
          String? gpuModel, int? cpuThreads, bool? humanWhite, String? resumeLog}) =>
      LaunchConfig(
    enginePath: engine,
    modelPath: model,
    provider: provider,
    gpuModelPath: gpuModel,
    cpuThreads: cpuThreads,
    visits: plMode == ThinkMode.visits ? plVisits : null,
    movetimeMs: plMode == ThinkMode.time ? plMs : null,
    humanPlaysWhite: humanWhite ?? plWhite,
    resumeLogPath: resumeLog,
    startFen: startFen,
    temperaturePermille: (plTemperature * 1000).round(),
    eloCutoff: plEloCutoff,
    rootNoise: plNoise,
    extraUciOptions: plAdv.uciOptions(noise: plNoise),
    logDir: logDir,
  );
}
