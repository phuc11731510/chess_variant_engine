import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../config/desktop_settings.dart';
import '../config/launch_config.dart';
import '../main.dart' show BoardScreen;
import '../mang/kho_mang.dart';
import 'kho_mang_screen.dart';

/// Màn hình chính trên máy tính (mở app không kèm chế độ ở dòng lệnh): chọn mạng trong Kho mạng (tải `gen<N>.pt` từ
/// Release, đổi ngay trên máy), GPU / CPU, rồi Xem tự đấu, Chơi với máy, hoặc xem lại một ván tự đấu đã ghi. Mọi cài
/// đặt được nhớ ([DesktopSettings]). [autoSelfPlay] (`--tu-dau`, xem_tu_dau.bat): mở thẳng xem tự đấu với cài đặt đã lưu.
class DesktopHome extends StatefulWidget {
  final bool autoSelfPlay;

  /// Kho mã (engine, tu_dau_log, bộ sinh thế khởi đầu); null = tự tìm từ chỗ đặt app. [enginePath] ghi đè engine.
  final RepoPaths? repo;
  final String? enginePath;
  const DesktopHome({super.key, this.autoSelfPlay = false, this.repo, this.enginePath});

  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  late final DesktopSettings _s = DesktopSettings.load();
  late final RepoPaths? _repo = widget.repo ?? RepoPaths.detect();
  KhoMang? _kho;
  List<MangDaTai> _nets = [];
  String? _khoError;
  String? _busy;
  String? _warn;

  String? get _engine => widget.enginePath ?? _repo?.engine;
  bool get _engineOk => _engine != null && File(_engine!).existsSync();

  MangDaTai? get _net {
    if (_nets.isEmpty) return null;
    return _nets.firstWhere((m) => m.gen == _s.netGen, orElse: () => _nets.first);
  }

  @override
  void initState() {
    super.initState();
    final r = _repo;
    if (r != null) KhoMang.layMangPy = r.layMang;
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
  Future<String?> _startFen(bool random) async {
    if (!random || _repo == null) return null;
    setState(() => _busy = 'Đang sinh thế khởi đầu ngẫu nhiên…');
    final fen = await _repo.randomStartFen();
    if (!mounted) return null;
    setState(() {
      _busy = null;
      _warn = fen == null ? 'Không sinh được thế khởi đầu ngẫu nhiên (cần py -3): dùng thế chuẩn.' : null;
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
  String get _providerText => _s.provider == 'dml' ? 'GPU (DirectML)' : 'CPU';

  Future<void> _startSelfPlay({bool replace = false}) async {
    final net = _ready();
    if (net == null || _busy != null) return;
    final fen = await _startFen(_s.spRandomStart);
    if (!mounted) return;
    final cfg = _s.selfPlayConfig(engine: _engine!, model: net.desktopOnnx, startFen: fen, logDir: _repo?.logDir);
    final title = 'Xem tự đấu · gen${net.gen} · $_providerText · ${_think(_s.spMode, _s.spVisits, _s.spMs)} · '
        'T ${_num(_s.spTemperature)} · bỏ nước kém quá ${_s.spEloCutoff > 0 ? '${_num(_s.spEloCutoff)} Elo' : '(tắt)'} · '
        '${_s.spNoise ? 'có' : 'không'} nhiễu · ${fen == null ? 'thế chuẩn' : 'thế ngẫu nhiên'}';
    _open(
      BoardScreen(
        key: UniqueKey(),
        config: cfg,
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
    final fen = await _startFen(_s.plRandomStart);
    if (!mounted) return;
    final cfg = _s.playConfig(engine: _engine!, model: net.desktopOnnx, startFen: fen);
    final title = 'Chơi với máy · bạn cầm ${_s.plWhite ? 'Trắng' : 'Đen'} · gen${net.gen} · $_providerText · '
        'máy nghĩ ${_think(_s.plMode, _s.plVisits, _s.plMs)} · T ${_num(_s.plTemperature)}'
        '${_s.plTemperature > 0 ? ' · bỏ nước kém quá ${_s.plEloCutoff > 0 ? '${_num(_s.plEloCutoff)} Elo' : '(tắt)'}' : ''}'
        '${_s.plNoise ? ' · có nhiễu' : ''} · ${fen == null ? 'thế chuẩn' : 'thế ngẫu nhiên'}';
    _open(
      BoardScreen(
        key: UniqueKey(),
        config: cfg,
        desktopBar: true,
        title: title,
        onNewGame: () => _startPlay(replace: true),
      ),
      replace: replace,
    );
  }

  void _openLog(File f) {
    if (!_engineOk) {
      setState(() => _warn = 'Không thấy engine: $_engine');
      return;
    }
    // Xem lại chỉ cần luật của engine; mạng (nếu có) để engine khởi động như mọi lần, chạy bằng CPU.
    final cfg = LaunchConfig(enginePath: _engine!, modelPath: _net?.desktopOnnx, provider: 'cpu', replayPath: f.path);
    _open(BoardScreen(key: UniqueKey(), config: cfg, desktopBar: true, title: 'Xem lại · ${tenTep(f.path)}'));
  }

  /// Các nhật ký tự đấu gần đây nhất (tu_dau_log/tu_dau_*.txt).
  List<File> _recentLogs() {
    final dir = _repo == null ? null : Directory(_repo.logDir);
    if (dir == null || !dir.existsSync()) return const [];
    final fs = dir
        .listSync()
        .whereType<File>()
        .where((f) => RegExp(r'^tu_dau_.*\.txt$').hasMatch(tenTep(f.path)))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return fs.take(8).toList();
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

  Widget _row(String label, Widget field, {String? note}) => Padding(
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
  Widget _numField(String key, num value, void Function(num) onChanged, {bool decimal = false, bool positive = true}) =>
      SizedBox(
        width: 110,
        child: TextFormField(
          key: ValueKey(key),
          initialValue: decimal ? _num(value.toDouble()) : '$value',
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.,]' : r'[0-9]'))],
          decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
          onChanged: (t) {
            final v = decimal ? double.tryParse(t.replaceAll(',', '.')) : int.tryParse(t);
            if (v == null || v < 0 || (positive && v == 0)) return;
            onChanged(v);
            _s.save();
          },
        ),
      );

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
      Row(children: [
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
        const SizedBox(width: 12),
        if (mode == ThinkMode.visits)
          _numField('${keyPrefix}v', visits, (v) => setVisits(v.toInt()))
        else
          _numField('${keyPrefix}ms', ms / 1000, (v) => setMs((v * 1000).round()), decimal: true),
        const SizedBox(width: 8),
        Text(mode == ThinkMode.visits ? 'lượt / nước' : 'giây / nước', style: const TextStyle(color: Colors.white54)),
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
                        '${m.fusedOnnx == null ? '  · khung (chậm hơn ~30% trên GPU)' : ''}'),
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
          segments: const [
            ButtonSegment(value: 'dml', label: Text('GPU (DirectML)')),
            ButtonSegment(value: 'cpu', label: Text('CPU')),
          ],
          selected: {_s.provider},
          onSelectionChanged: (x) {
            _s.provider = x.first;
            _save();
          },
        ),
        note: 'ONNX Runtime; DirectML chạy trên GPU của máy',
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
        note: 'như sinh dữ liệu và arena (sinh_the_khoi_dau.py); tắt = thế chuẩn'),
    const SizedBox(height: 6),
    FilledButton.icon(
      onPressed: _busy == null ? () => _startSelfPlay() : null,
      icon: const Icon(Icons.play_arrow),
      label: const Text('Bắt đầu xem tự đấu'),
    ),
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
  ]);

  Widget _logsCard() {
    final logs = _recentLogs();
    String when(File f) {
      final t = f.lastModifiedSync();
      String two(int v) => v.toString().padLeft(2, '0');
      return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
    }

    return _card('Xem lại ván tự đấu', Icons.history, [
      if (logs.isEmpty)
        const Text('Chưa có ván tự đấu nào trong tu_dau_log.', style: TextStyle(color: Colors.white54))
      else
        for (final f in logs)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined, size: 20),
            title: Text(tenTep(f.path)),
            subtitle: Text(when(f)),
            onTap: () => _openLog(f),
          ),
      const Text('Ván trong dữ liệu huấn luyện: xem_lai.bat <thư mục / gói>.',
          style: TextStyle(color: Colors.white38, fontSize: 12)),
    ]);
  }
}
