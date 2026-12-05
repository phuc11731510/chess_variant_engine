import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../config/desktop_settings.dart';
import '../config/launch_config.dart';
import '../config/replay_loader.dart';
import '../engine/engine_service.dart' show EngineService;
import '../engine/native_ffi_engine.dart' show FfiUciTransport;
import '../engine/uci_process_engine.dart' show UciProcessEngine;
import '../main.dart' show BoardScreen;
import '../mang/kho_mang.dart';
import 'kho_mang_screen.dart';

/// Màn hình chính (máy tính: mở app không kèm chế độ ở dòng lệnh; điện thoại: app FairyZero `vn.fairyzero.gui`): chọn mạng
/// trong Kho mạng (tải `gen<N>.pt` từ Release, đổi ngay trên máy), thiết bị chạy mạng, rồi Xem tự đấu, Chơi với máy, hoặc
/// xem lại một ván đã ghi. Mọi cài đặt được nhớ ([DesktopSettings]). [autoSelfPlay] (`--tu-dau`, xem_tu_dau.bat): mở thẳng
/// xem tự đấu với cài đặt đã lưu.
class DesktopHome extends StatefulWidget {
  final bool autoSelfPlay;

  /// Chỗ của engine, nhật ký, cài đặt, bộ sinh thế khởi đầu ([RepoPaths] / `MobilePaths`); null = tìm kho mã từ chỗ đặt
  /// app. [enginePath] ghi đè engine.
  final HomePaths? paths;
  final String? enginePath;
  const DesktopHome({super.key, this.autoSelfPlay = false, this.paths, this.enginePath});

  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  late final HomePaths? _repo = widget.paths ?? RepoPaths.detect();
  late final DesktopSettings _s = DesktopSettings.load(_repo?.settingsPath);
  KhoMang? _kho;
  List<MangDaTai> _nets = [];

  /// Tăng mỗi lần "Về như sinh dữ liệu": các ô nhập dựng lại với giá trị mới.
  int _resetGen = 0;
  String? _khoError;
  String? _busy;
  String? _warn;

  String? get _engine => widget.enginePath ?? _repo?.engine;

  /// Engine nằm trong app (điện thoại): không có tệp engine riêng.
  bool get _inApp => _repo != null && _repo.engine == null && widget.enginePath == null;
  bool get _engineOk => _inApp || (_engine != null && File(_engine!).existsSync());

  /// Engine của một chế độ chơi: điện thoại nói UCI với engine trong app qua FFI; máy tính chạy tiến trình riêng (mặc định).
  EngineService Function(LaunchConfig)? get _engineFactory =>
      _inApp ? (c) => UciProcessEngine(c, transport: FfiUciTransport()) : null;

  /// Màn hẹp (điện thoại dọc): mỗi dòng cài đặt xếp nhãn / ô / ghi chú chồng lên nhau.
  bool get _narrow => MediaQuery.sizeOf(context).width < 640;

  MangDaTai? get _net {
    if (_nets.isEmpty) return null;
    return _nets.firstWhere((m) => m.gen == _s.netGen, orElse: () => _nets.first);
  }

  @override
  void initState() {
    super.initState();
    KhoMang.layMangPy = _repo?.layMang;
    _s.save(); // ghi đủ mọi tham số (kể cả mặc định mới) vào cai_dat.json để chỉnh tay được
    _init();
  }

  Future<void> _init() async {
    try {
      _kho = await KhoMang.open();
      _refreshNets();
    } catch (e) {
      setState(() => _khoError = '$e');
    }
    if (widget.autoSelfPlay && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startSelfPlay());
    }
  }

  void _refreshNets() {
    final k = _kho;
    if (k == null) return;
    setState(() => _nets = k.local());
  }

  void _save() {
    _s.save();
    setState(() {});
  }

  Future<void> _openKho() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KhoMangScreen()));
    _refreshNets();
  }

  /// Kiểm engine + mạng trước khi mở một chế độ chơi; null = thiếu (đã báo).
  MangDaTai? _ready() {
    if (!_engineOk) {
      setState(() => _warn = 'Không thấy engine: ${_engine ?? "(không tìm được thư mục kho mã)"} -- build: ninja -C custom_engine\\build-dml');
      return null;
    }
    final net = _net;
    if (net == null) {
      setState(() => _warn = 'Chưa có mạng nào: mở Kho mạng để tải.');
      return null;
    }
    return net;
  }

  /// Thế khởi đầu ngẫu nhiên (như sinh dữ liệu) nếu [random]; không sinh được thì thế chuẩn, kèm cảnh báo.
  /// [kind] chọn bản 8 Tốt + 4 Sergeant (quân thêm ngẫu nhiên hay luôn là Mã) hoặc bản cũ 10 Tốt + 5 Sergeant.
  Future<String?> _startFen(bool random, StartKind kind) async {
    if (!random || _repo == null) return null;
    setState(() => _busy = 'Đang sinh thế khởi đầu ngẫu nhiên…');
    final fen = await _repo.randomStartFen(kind: kind);
    if (!mounted) return null;
    setState(() {
      _busy = null;
      _warn = fen == null
          ? 'Không sinh được thế khởi đầu ngẫu nhiên${_inApp ? '' : ' (cần py -3)'}: dùng thế chuẩn.'
          : null;
    });
    return fen;
  }

  void _open(Widget screen, {bool replace = false}) {
    final route = MaterialPageRoute<void>(builder: (_) => screen);
    replace ? Navigator.of(context).pushReplacement(route) : Navigator.of(context).push(route);
  }

  String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  String _think(ThinkMode m, int visits, int ms) =>
      m == ThinkMode.visits ? '$visits lượt / nước' : '${_num(ms / 1000)} giây / nước';
  String get _providerText => DesktopSettings.providerName(_s.provider);
  String _startName(StartKind k) => switch (k) {
    StartKind.moi => 'mới',
    StartKind.moiMa => 'mới +Mã',
    StartKind.cu => 'cũ',
  };
  String _startText(String? fen, StartKind kind) =>
      fen == null ? 'thế chuẩn' : 'thế ngẫu nhiên (${_startName(kind)})';
  String get _startKindNote =>
      'Mới = 8 Tốt + 4 Sergeant, quân thêm bốc ngẫu nhiên trong Hậu/Tượng/Xe/Centaur; '
      '+Mã = quân thêm luôn là Mã (3 Mã); Cũ = 10 Tốt + 5 Sergeant (bản trước).';
  Widget _startKind(StartKind kind, void Function(StartKind) set) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final k in StartKind.values)
        ChoiceChip(
          label: Text(switch (k) {
            StartKind.moi => 'Mới 8T+4S',
            StartKind.moiMa => 'Mới +Mã',
            StartKind.cu => 'Cũ 10T+5S',
          }),
          selected: kind == k,
          onSelected: (_) {
            set(k);
            _save();
          },
        ),
    ],
  );

  /// Mạng engine nạp: (WeightsFile, mạng GPU). Máy tính: bản ONNX gộp (hoặc khung). Điện thoại: 'gpu' chạy .tflite,
  /// 'dual' chạy khung ONNX trên CPU + .tflite trên GPU, 'cpu' chỉ khung ONNX; .tflite tạo lần đầu cần (~1-2 giây).
  Future<(String, String?)?> _models(MangDaTai net) async {
    if (!_inApp) return (net.desktopOnnx, null);
    if (_s.provider == 'cpu') return (net.onnx, null);
    setState(() => _busy = 'Đang chuẩn bị mạng GPU…');
    try {
      final gpu = await _kho!.ensureGpu(net);
      return (_s.provider == 'gpu' ? gpu : net.onnx, gpu);
    } catch (e) {
      if (mounted) setState(() => _warn = 'Không tạo được mạng GPU: $e');
      return null;
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// Điện thoại: 4 luồng CPU cho mạng (Galaxy A36: 4 nhân lớn; 5 luồng trở lên chậm hẳn vì nhân nhỏ kéo cả nhóm).
  int? get _cpuThreads => _inApp ? 4 : null;

  Future<void> _startSelfPlay({bool replace = false}) async {
    final net = _ready();
    if (net == null || _busy != null) return;
    final fen = await _startFen(_s.spRandomStart, _s.spStartKind);
    if (!mounted) return;
    final m = await _models(net);
    if (m == null || !mounted) return;
    final cfg = _s.selfPlayConfig(engine: _engine ?? '', model: m.$1, gpuModel: m.$2, cpuThreads: _cpuThreads,
        startFen: fen, logDir: _repo?.logDir);
    final title = 'Xem tự đấu · gen${net.gen} · $_providerText · ${_think(_s.spMode, _s.spVisits, _s.spMs)} · '
        'T ${_num(_s.spTemperature)} · bỏ nước kém quá ${_s.spEloCutoff > 0 ? '${_num(_s.spEloCutoff)} Elo' : '(tắt)'} · '
        '${_s.spNoise ? 'có' : 'không'} nhiễu · ${_startText(fen, _s.spStartKind)}';
    _open(
      BoardScreen(
        key: UniqueKey(),
        config: cfg,
        engineFactory: _engineFactory,
        desktopBar: true,
        title: title,
        onNewGame: () => _startSelfPlay(replace: true),
      ),
      replace: replace,
    );
  }

  Future<void> _startPlay({bool replace = false}) async {
    final net = _ready();
    if (net == null || _busy != null) return;
    final fen = await _startFen(_s.plRandomStart, _s.plStartKind);
    if (!mounted) return;
    final m = await _models(net);
    if (m == null || !mounted) return;
    final cfg = _s.playConfig(engine: _engine ?? '', model: m.$1, gpuModel: m.$2, cpuThreads: _cpuThreads,
        startFen: fen, logDir: _repo?.playLogDir);
    final title = 'Chơi với máy · bạn cầm ${_s.plWhite ? 'Trắng' : 'Đen'} · gen${net.gen} · $_providerText · '
        'máy nghĩ ${_think(_s.plMode, _s.plVisits, _s.plMs)} · T ${_num(_s.plTemperature)}'
        '${_s.plTemperature > 0 ? ' · bỏ nước kém quá ${_s.plEloCutoff > 0 ? '${_num(_s.plEloCutoff)} Elo' : '(tắt)'}' : ''}'
        '${_s.plNoise ? ' · có nhiễu' : ''} · ${_startText(fen, _s.plStartKind)}';
    _open(
      BoardScreen(
        key: UniqueKey(),
        config: cfg,
        engineFactory: _engineFactory,
        desktopBar: true,
        title: title,
        onNewGame: () => _startPlay(replace: true),
        onAnalyze: _inApp ? (p) => _openLog(File(p), atEnd: true) : null,
      ),
      replace: replace,
    );
  }

  void _openLog(File f, {bool atEnd = false}) {
    if (!_engineOk) {
      setState(() => _warn = 'Không thấy engine: $_engine');
      return;
    }
    // Ván chơi mà bạn cầm Đen (dòng đầu nhật ký ghi "bạn cầm Đen"): lật bàn như lúc chơi.
    var black = false;
    try {
      black = _isPlayLog(f) && f.readAsLinesSync().take(3).any((l) => l.contains('bạn cầm Đen'));
    } catch (_) {}
    // Xem lại chỉ cần luật của engine (điện thoại: engine trong app, chỉ luật); máy tính: mạng (nếu có) để engine khởi động
    // như mọi lần, chạy bằng CPU.
    final cfg = LaunchConfig(enginePath: _engine ?? '', modelPath: _net?.desktopOnnx, provider: 'cpu', replayPath: f.path,
        humanPlaysWhite: !black);
    final kind = _isPlayLog(f) ? 'ván chơi' : 'ván tự đấu';
    _open(BoardScreen(
      key: UniqueKey(),
      config: cfg,
      desktopBar: true,
      title: 'Xem lại $kind · ${tenTep(f.path)}',
      // Ván chơi với máy chưa kết thúc: nút "Chơi tiếp" (hiện khi nạp xong mà ván chưa hết).
      onResume: _isPlayLog(f) ? () => _resumePlay(f, black) : null,
      // Phân tích (điện thoại): mạng mặc định = mạng đang chọn ở màn hình chính; ván vừa chơi xong thì mở ở nước cuối.
      analysisNetGen: _net?.gen,
      startAtEnd: atEnd,
    ));
  }

  /// Chơi tiếp ván dở trong nhật ký [f]: nạp lại thế xuất phát + các nước đã đi, bên người cầm như lúc chơi ([black]),
  /// mạng và cách nghĩ theo cài đặt hiện tại; các nước sau ghi nối vào chính tệp [f].
  Future<void> _resumePlay(File f, bool black) async {
    void say(String t) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(t)));
    final net = _net;
    if (!_engineOk || net == null) {
      say(!_engineOk ? 'Không thấy engine: $_engine' : 'Chưa có mạng nào: mở Kho mạng (màn hình chính) để tải.');
      return;
    }
    if (_busy != null) return;
    final ReplayGame g;
    try {
      g = readReplayFile(f.path);
    } catch (e) {
      say('Không đọc được nhật ký ${tenTep(f.path)}: $e');
      return;
    }
    final m = await _models(net);
    if (m == null || !mounted) return;
    final cfg = _s.playConfig(engine: _engine ?? '', model: m.$1, gpuModel: m.$2, cpuThreads: _cpuThreads,
        startFen: g.startFen, logDir: _repo?.playLogDir, humanWhite: !black, resumeLog: f.path);
    final title = 'Chơi tiếp · bạn cầm ${black ? 'Đen' : 'Trắng'} · gen${net.gen} · $_providerText · '
        'máy nghĩ ${_think(_s.plMode, _s.plVisits, _s.plMs)} · ${g.moves.length} nửa nước đã đi';
    _open(
      BoardScreen(
        key: UniqueKey(),
        config: cfg,
        engineFactory: _engineFactory,
        desktopBar: true,
        title: title,
        resumeMoves: g.moves,
        onNewGame: () => _startPlay(replace: true),
        onAnalyze: _inApp ? (p) => _openLog(File(p), atEnd: true) : null,
      ),
      replace: true,
    );
  }

  /// Ván chơi với máy chưa kết thúc (nhật ký chưa có dòng `# kết quả:`): chơi tiếp được. Nhớ theo (tệp, giờ sửa).
  final Map<String, bool> _unfinished = {};
  bool _isUnfinished(File f) {
    if (!_isPlayLog(f)) return false;
    return _unfinished.putIfAbsent('${f.path}|${f.lastModifiedSync().millisecondsSinceEpoch}', () {
      try {
        return !f.readAsStringSync().contains('# kết quả:');
      } catch (_) {
        return false;
      }
    });
  }

  static bool _isPlayLog(File f) => tenTep(f.path).startsWith('choi_');

  /// Các nhật ký gần đây nhất: ván tự đấu (tu_dau_log/tu_dau_*.txt) và ván chơi với máy (choi_log/choi_*.txt).
  List<File> _recentLogs() {
    final r = _repo;
    if (r == null) return const [];
    final fs = <File>[];
    for (final (dir, prefix) in [(r.logDir, 'tu_dau_'), (r.playLogDir, 'choi_')]) {
      final d = Directory(dir);
      if (!d.existsSync()) continue;
      fs.addAll(d.listSync().whereType<File>().where((f) {
        final n = tenTep(f.path);
        return n.startsWith(prefix) && n.endsWith('.txt');
      }));
    }
    fs.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return fs.take(12).toList();
  }

  /// Mọi nhật ký của một loại: ván chơi với máy ([play], choi_*.txt) hoặc ván tự đấu (tu_dau_*.txt).
  List<File> _logFiles(bool play) {
    final r = _repo;
    if (r == null) return const [];
    final d = Directory(play ? r.playLogDir : r.logDir);
    if (!d.existsSync()) return const [];
    final prefix = play ? 'choi_' : 'tu_dau_';
    return d.listSync().whereType<File>().where((f) {
      final n = tenTep(f.path);
      return n.startsWith(prefix) && n.endsWith('.txt');
    }).toList();
  }

  /// Xoá các nhật ký [fs] sau khi hỏi lại ([what] = mô tả trong câu hỏi). Chỉ xoá đúng các tệp đó, không đụng gì khác.
  Future<void> _deleteLogs(List<File> fs, String what) async {
    if (fs.isEmpty) return;
    final chuaXong = fs.where(_isUnfinished).length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xoá lịch sử?'),
        content: Text(
          chuaXong > 0
              ? 'Xoá $what? Không hoàn tác được.\n\nTrong đó có $chuaXong ván chơi chưa xong: xoá rồi thì không chơi tiếp được nữa.'
              : 'Xoá $what? Không hoàn tác được.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    var loi = 0;
    for (final f in fs) {
      try {
        f.deleteSync();
      } catch (_) {
        loi++;
      }
    }
    setState(() {
      _unfinished.clear();
      _warn = loi > 0 ? 'Không xoá được $loi tệp (đang mở bằng chương trình khác?).' : null;
    });
  }

  // ---------------- giao diện ----------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF302E2B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262421),
        title: const Text('FairyZero'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_busy != null) _banner(_busy!, Colors.white70, busy: true),
              if (_warn != null) _banner(_warn!, Colors.orangeAccent, onClose: () => setState(() => _warn = null)),
              _netCard(),
              _selfPlayCard(),
              _playCard(),
              _logsCard(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner(String text, Color color, {bool busy = false, VoidCallback? onClose}) => Card(
    color: const Color(0xFF3A3733),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(children: [
        if (busy) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        if (busy) const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(color: color))),
        if (onClose != null) IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onClose),
      ]),
    ),
  );

  Widget _card(String title, IconData icon, List<Widget> children) => Card(
    color: const Color(0xFF262421),
    margin: const EdgeInsets.only(bottom: 14),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 20, color: Colors.white70),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 10),
        ...children,
      ]),
    ),
  );

  Widget _row(String label, Widget field, {String? note}) => _narrow
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 4),
            field,
            if (note != null) ...[
              const SizedBox(height: 3),
              Text(note, style: const TextStyle(color: Colors.white38, fontSize: 12)),
            ],
          ]),
        )
      : Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      SizedBox(width: 230, child: Text(label, style: const TextStyle(color: Colors.white70))),
      field,
      if (note != null) ...[
        const SizedBox(width: 10),
        Expanded(child: Text(note, style: const TextStyle(color: Colors.white38, fontSize: 12))),
      ],
    ]),
  );

  /// Ô nhập số (nguyên hoặc thập phân, >= 0); giá trị hợp lệ mới được ghi qua [onChanged].
  /// Ô nhập số (nguyên hoặc thập phân; >= 0, hoặc mọi số nếu [negative]); giá trị hợp lệ mới được ghi qua [onChanged].
  Widget _numField(String key, num value, void Function(num) onChanged,
          {bool decimal = false, bool positive = true, bool negative = false, double width = 110, String? suffix}) =>
      SizedBox(
        width: width,
        child: TextFormField(
          key: ValueKey('$key#$_resetGen'),
          initialValue: decimal ? _num(value.toDouble()) : '$value',
          keyboardType: TextInputType.numberWithOptions(decimal: decimal, signed: negative),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9${decimal ? '.,' : ''}${negative ? '-' : ''}]')),
          ],
          decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), suffixText: suffix),
          onChanged: (t) {
            final v = decimal ? double.tryParse(t.replaceAll(',', '.')) : int.tryParse(t);
            if (v == null || (!negative && v < 0) || (positive && v == 0)) return;
            onChanged(v);
            _s.save();
          },
        ),
      );

  /// Ô số nguyên được để trống (= tự động): [onChanged] nhận null khi trống.
  Widget _optIntField(String key, int? value, void Function(int?) onChanged, String hint) => SizedBox(
    width: 110,
    child: TextFormField(
      key: ValueKey('$key#$_resetGen'),
      initialValue: value?.toString() ?? '',
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(isDense: true, border: const OutlineInputBorder(), hintText: hint),
      onChanged: (t) {
        final v = int.tryParse(t);
        if (t.trim().isNotEmpty && (v == null || v <= 0)) return;
        onChanged(t.trim().isEmpty ? null : v);
        _s.save();
      },
    ),
  );

  /// Mục "Nâng cao" của một chế độ: mọi tham số tìm kiếm của [p] (mặc định như sinh dữ liệu), nút về mặc định [reset].
  Widget _advanced(String key, SearchParams p, VoidCallback reset, {required bool selfPlay}) {
    Widget real(String label, double v, void Function(double) set, String note, {bool negative = false}) => _row(
      label,
      _numField('$key.$label', v, (x) => set(x.toDouble()), decimal: true, positive: false, negative: negative),
      note: note,
    );
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: const Text('Nâng cao: tham số tìm kiếm', style: TextStyle(fontSize: 14, color: Colors.white70)),
        subtitle: Text(
            'mặc định như lúc sinh dữ liệu; lưu trong ${_s.path ?? 'cai_dat.json'}, chỉnh tay được khi app tắt',
            style: const TextStyle(fontSize: 11, color: Colors.white38)),
        children: [
          real('cpuct', p.cpuct, (v) => p.cpuct = v, 'hệ số khám phá PUCT: lớn = tìm rộng, nhỏ = đào sâu nước đang tốt'),
          real('cpuct-factor', p.cpuctFactor, (v) => p.cpuctFactor = v, 'tăng cpuct theo số lượt thăm (0 = cố định)'),
          real('PolicySoftmaxTemp', p.policyTemp, (v) => p.policyTemp = v, 'nhiệt độ softmax của prior: > 1 phẳng hơn, < 1 nhọn hơn'),
          real('fpu-value', p.fpuValue, (v) => p.fpuValue = v,
              'hệ số giảm FPU (chiến lược reduction): nước chưa thăm tính Q = Q nút cha − hệ số × √(tổng prior các nước đã '
              'thăm); 0 = bằng Q nút cha như sinh dữ liệu; lc0 mặc định 0,33. Gán thẳng giá trị: fpu-strategy = absolute ở ô dưới',
              negative: true),
          real('noise-epsilon', p.noiseEpsilon, (v) => p.noiseEpsilon = v, 'phần nhiễu trộn vào prior ở gốc (khi bật nhiễu)'),
          real('noise-alpha', p.noiseAlpha, (v) => p.noiseAlpha = v, 'độ nhọn của nhiễu Dirichlet: nhỏ = dồn vào ít nước'),
          _row('minibatch-size', _optIntField('$key.mb', p.minibatch, (v) => p.minibatch = v, 'tự động'),
              note: _inApp
                  ? 'số lượt thăm một luồng tìm gom thành một lô; trống = ${LaunchConfig.mobileBatch}'
                  : 'số lượt thăm gom một lô; trống = 32 (CPU) / ${LaunchConfig.dmlBatch} (DirectML)'),
          if (!_inApp)
            _row('FixedBatch', _optIntField('$key.fb', p.fixedBatch, (v) => p.fixedBatch = v, 'tự động'),
                note: 'cỡ lô gửi lên mạng; trống = 16 (CPU) / ${LaunchConfig.dmlBatch} (DirectML)'),
          _row('nn-cache-size', _numField('$key.cache', p.nnCache, (v) => p.nnCache = v.toInt(), positive: false, width: 130),
              note: _inApp
                  ? 'số thế giữ đánh giá của mạng trong bộ nhớ đệm (kiểu gọn, ~300 byte / thế); tối đa '
                      '${LaunchConfig.mobileNnCacheMax}, mặc định ${LaunchConfig.mobileNnCache}'
                  : 'số thế giữ đánh giá của mạng trong bộ nhớ đệm (mỗi thế ~1,7 KB)'),
          _row('Giữ cây giữa các nước (ReuseTree)', _switch(p.reuseTree, (x) => p.reuseTree = x)),
          _row('two-fold-draws', _switch(p.twoFoldDraws, (x) => p.twoFoldDraws = x),
              note: 'lặp thế 2 lần trong cây tính là hoà'),
          _row('sticky-endgames', _switch(p.stickyEndgames, (x) => p.stickyEndgames = x),
              note: 'nút đã biết thắng / thua / hoà chắc chắn giữ nguyên giá trị'),
          if (selfPlay)
            _row('Giới hạn ván (nửa nước)', _numField('$key.max', p.maxPlies, (v) => p.maxPlies = v.toInt(), positive: false),
                note: 'tới đây thì hoà như sinh dữ liệu (400); 0 = không giới hạn'),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: TextFormField(
              key: ValueKey('$key.extra#$_resetGen'),
              initialValue: p.extra,
              minLines: 2,
              maxLines: 6,
              style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Tuỳ chọn UCI khác (mỗi dòng: tên = giá trị; gửi sau cùng, ghi đè mọi thứ ở trên)',
                hintText: 'vd:\nMovesLeftMaxEffect = 0.0345\nsmart-pruning-factor = 0',
              ),
              onChanged: (t) {
                p.extra = t;
                _s.save();
              },
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () {
                reset();
                _resetGen++;
                _save();
              },
              icon: const Icon(Icons.settings_backup_restore),
              label: const Text('Về như sinh dữ liệu'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _switch(bool v, void Function(bool) onChanged) => Switch(
    value: v,
    onChanged: (x) {
      onChanged(x);
      _save();
    },
  );

  Widget _thinkRow(String label, ThinkMode mode, int visits, int ms, void Function(ThinkMode) setMode,
      void Function(int) setVisits, void Function(int) setMs, String keyPrefix) {
    return _row(
      label,
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8, children: [
        SegmentedButton<ThinkMode>(
          segments: const [
            ButtonSegment(value: ThinkMode.visits, label: Text('Số lượt thăm')),
            ButtonSegment(value: ThinkMode.time, label: Text('Thời gian')),
          ],
          selected: {mode},
          onSelectionChanged: (x) {
            setMode(x.first);
            _save();
          },
        ),
        if (mode == ThinkMode.visits)
          _numField('${keyPrefix}v', visits, (v) => setVisits(v.toInt()), width: 190, suffix: 'lượt / nước')
        else
          _numField('${keyPrefix}ms', ms / 1000, (v) => setMs((v * 1000).round()), decimal: true, width: 190,
              suffix: 'giây / nước'),
      ]),
    );
  }

  Widget _netCard() {
    final net = _net;
    return _card('Mạng', Icons.memory, [
      if (_khoError != null) Text('Không mở được Kho mạng: $_khoError', style: const TextStyle(color: Colors.orangeAccent)),
      _row(
        'Đời mạng',
        Row(children: [
          if (_nets.isEmpty)
            const Text('chưa có mạng nào', style: TextStyle(color: Colors.orangeAccent))
          else
            DropdownButton<int>(
              value: net!.gen,
              items: [
                for (final m in _nets)
                  DropdownMenuItem(
                    value: m.gen,
                    child: Text('gen${m.gen}${m == _nets.first ? '  (mới nhất)' : ''}'
                        '${!_inApp && m.fusedOnnx == null ? '  · khung (chậm hơn ~30% trên GPU)' : ''}'),
                  ),
              ],
              onChanged: (g) {
                _s.netGen = g;
                _save();
              },
            ),
          const SizedBox(width: 12),
          OutlinedButton.icon(onPressed: _openKho, icon: const Icon(Icons.download), label: const Text('Kho mạng…')),
        ]),
        note: 'tải gen<N>.pt mới nhất từ Release, đổi ngay trên máy',
      ),
      _row(
        'Chạy mạng bằng',
        SegmentedButton<String>(
          segments: [
            for (final p in DesktopSettings.providers) ButtonSegment(value: p, label: Text(DesktopSettings.providerName(p))),
          ],
          selected: {_s.provider},
          onSelectionChanged: (x) {
            _s.provider = x.first;
            _save();
          },
        ),
        note: _inApp
            ? 'GPU + CPU: GPU (TFLite FP16) và CPU (ONNX Runtime, 4 luồng) cùng lúc, mỗi bên một lô của hai luồng tìm: '
                'nhanh nhất (Galaxy A36: ~117 lượt / giây, riêng GPU ~86, riêng CPU ~50)'
            : 'ONNX Runtime; DirectML chạy trên GPU của máy',
      ),
      if (!_engineOk)
        Text('Không thấy engine: ${_engine ?? "(không tìm được thư mục kho mã)"}',
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
    ]);
  }

  /// Ba dòng chọn nước chung của hai chế độ: nhiệt độ, ngưỡng Elo, nhiễu Dirichlet.
  List<Widget> _choiceRows(String key, double temp, void Function(double) setTemp, double elo,
      void Function(double) setElo, bool noise, void Function(bool) setNoise) => [
    _row('Nhiệt độ chọn nước', _numField('${key}T', temp, (v) => setTemp(v.toDouble()), decimal: true, positive: false),
        note: '0 = luôn đi nước nhiều lượt thăm nhất; > 0 = bốc nước theo số lượt thăm^(1/T); sinh dữ liệu: 0,5 cả ván'),
    _row('Bỏ nước kém hơn nước tốt nhất quá (Elo)',
        _numField('${key}E', elo, (v) => setElo(v.toDouble()), decimal: true, positive: false),
        note: 'chỉ có tác dụng khi nhiệt độ > 0: không bao giờ bốc nước kém hơn nước nhiều lượt thăm nhất quá chừng này '
            'Elo; 0 = tắt; sinh dữ liệu: ${_num(LaunchConfig.trainingEloCutoff)}'),
    _row('Nhiễu Dirichlet ở gốc', _switch(noise, setNoise),
        note: 'sinh dữ liệu có nhiễu (0,25); tắt để máy tìm kiếm tốt nhất'),
  ];

  Widget _selfPlayCard() => _card('Xem tự đấu', Icons.smart_toy_outlined, [
    _thinkRow('Máy nghĩ mỗi nước', _s.spMode, _s.spVisits, _s.spMs, (m) => _s.spMode = m, (v) => _s.spVisits = v,
        (v) => _s.spMs = v, 'sp'),
    ..._choiceRows('sp', _s.spTemperature, (v) => _s.spTemperature = v, _s.spEloCutoff, (v) => _s.spEloCutoff = v,
        _s.spNoise, (x) => _s.spNoise = x),
    _row('Thế khởi đầu ngẫu nhiên', _switch(_s.spRandomStart, (x) => _s.spRandomStart = x),
        note: _inApp
            ? 'mỗi ván một thế mới của sinh_the_khoi_dau*.py (Python trong app), như sinh dữ liệu; tắt = thế chuẩn'
            : 'như sinh dữ liệu và arena (sinh_the_khoi_dau*.py); tắt = thế chuẩn'),
    if (_s.spRandomStart)
      _row('Kiểu thế khởi đầu', _startKind(_s.spStartKind, (x) => _s.spStartKind = x), note: _startKindNote),
    const SizedBox(height: 6),
    FilledButton.icon(
      onPressed: _busy == null ? () => _startSelfPlay() : null,
      icon: const Icon(Icons.play_arrow),
      label: const Text('Bắt đầu xem tự đấu'),
    ),
    _advanced('sp', _s.spAdv, () => _s.spAdv = SearchParams.selfPlay(), selfPlay: true),
  ]);

  Widget _playCard() => _card('Chơi với máy', Icons.sports_esports_outlined, [
    _row(
      'Bạn cầm',
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('Trắng')),
          ButtonSegment(value: false, label: Text('Đen')),
        ],
        selected: {_s.plWhite},
        onSelectionChanged: (x) {
          _s.plWhite = x.first;
          _save();
        },
      ),
    ),
    _thinkRow('Máy nghĩ mỗi nước', _s.plMode, _s.plVisits, _s.plMs, (m) => _s.plMode = m, (v) => _s.plVisits = v,
        (v) => _s.plMs = v, 'pl'),
    ..._choiceRows('pl', _s.plTemperature, (v) => _s.plTemperature = v, _s.plEloCutoff, (v) => _s.plEloCutoff = v,
        _s.plNoise, (x) => _s.plNoise = x),
    _row('Thế khởi đầu ngẫu nhiên', _switch(_s.plRandomStart, (x) => _s.plRandomStart = x)),
    if (_s.plRandomStart)
      _row('Kiểu thế khởi đầu', _startKind(_s.plStartKind, (x) => _s.plStartKind = x), note: _startKindNote),
    const Padding(
      padding: EdgeInsets.only(top: 2, bottom: 6),
      child: Text('Máy tìm kiếm với tham số như lúc sinh dữ liệu và giữ cây giữa các nước. Mặc định: nhiệt độ 0, không nhiễu.',
          style: TextStyle(color: Colors.white38, fontSize: 12)),
    ),
    FilledButton.icon(
      onPressed: _busy == null ? () => _startPlay() : null,
      icon: const Icon(Icons.play_arrow),
      label: const Text('Bắt đầu chơi'),
    ),
    _advanced('pl', _s.plAdv, () => _s.plAdv = SearchParams.play(), selfPlay: false),
  ]);

  Widget _logsCard() {
    final logs = _recentLogs();
    String when(File f) {
      final t = f.lastModifiedSync();
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
    }

    return _card('Xem lại ván', Icons.history, [
      if (logs.isEmpty)
        const Text('Chưa có ván nào (tự đấu: tu_dau_log, chơi với máy: choi_log).', style: TextStyle(color: Colors.white54))
      else
        for (final f in logs)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(_isPlayLog(f) ? Icons.sports_esports_outlined : Icons.smart_toy_outlined, size: 20),
            title: Text(tenTep(f.path)),
            subtitle: Text('${_isPlayLog(f) ? 'Chơi với máy' : 'Tự đấu'} · ${when(f)}${_isUnfinished(f) ? ' · chưa xong (chơi tiếp được)' : ''}'),
            trailing: IconButton(
              tooltip: 'Xoá ván này',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => _deleteLogs([f], 'ván ${tenTep(f.path)}'),
            ),
            onTap: () => _openLog(f),
          ),
      if (logs.isNotEmpty)
        Wrap(spacing: 8, children: [
          for (final play in [true, false])
            if (_logFiles(play).isNotEmpty)
              TextButton.icon(
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: Text('Xoá hết ván ${play ? 'chơi với máy' : 'tự đấu'} (${_logFiles(play).length})'),
                onPressed: () {
                  final fs = _logFiles(play);
                  _deleteLogs(fs, 'toàn bộ ${fs.length} ván ${play ? 'chơi với máy' : 'tự đấu'}');
                },
              ),
        ]),
      if (!_inApp)
        const Text('Ván trong dữ liệu huấn luyện: xem_lai.bat <thư mục / gói>.',
            style: TextStyle(color: Colors.white38, fontSize: 12))
      else
        Text('Nhật ký ván: ${_repo?.logDir} và ${_repo?.playLogDir}',
            style: const TextStyle(color: Colors.white38, fontSize: 12)),
    ]);
  }
}
