import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../config/launch_config.dart';
import '../domain/search_record.dart';
import 'engine_service.dart';
import 'self_play_log.dart';

/// Hiện thực [EngineService] cho DESKTOP: spawn `custom_engine.exe --uci-nn`,
/// trao đổi bằng văn bản UCI qua stdin/stdout (Kiểu A trong kế hoạch).
///
/// Mọi output engine được đọc **bất đồng bộ** qua một Stream (không khựng UI).
/// Mẫu request→response: gửi lệnh rồi `await` dòng phản hồi thoả điều kiện. Vì
/// engine xử lý lệnh tuần tự trên một luồng đọc, ta gửi/đợi tuần tự là an toàn.
class UciProcessEngine implements EngineService, SearchLogSource, GameLogSink {
  final LaunchConfig config;

  Process? _proc;
  StreamSubscription<String>? _outSub;
  StreamSubscription<String>? _errSub;
  bool _started = false;

  /// Lịch sử nước (UCI thật) tính từ thế gốc — luôn gửi lại đầy đủ để engine
  /// tận dụng tree-reuse (xem kế hoạch §5.3).
  final List<String> _moves = [];
  String _basePositionCmd = 'position startpos';

  /// Các yêu cầu đang chờ một dòng output khớp predicate (xử lý tuần tự).
  final List<_Pending> _pending = [];

  /// Bật để in mọi dòng engine ra log khi gỡ lỗi.
  final bool verbose;

  /// Tự đấu: nhật ký từng nước (lệnh position, số lượt tìm, các nước engine cân nhắc).
  SelfPlayLog? _log;
  String _goPosition = '';
  final Map<int, String> _lastInfo = {};
  final List<String> _lastStats = [];
  SearchRecord? _lastSearch;

  /// Chơi với máy: nước engine vừa chọn ở [bestMove] (chưa áp); nước áp vào mà khác nó là nước của người.
  String? _engineMove;
  bool get _playing => !config.selfPlay && config.replayPath == null && config.replayDir == null;

  UciProcessEngine(this.config, {this.verbose = false});

  @override
  SearchRecord? get lastSearch => _lastSearch;

  @override
  Future<void> start() async {
    if (_started) return;
    final exeFile = File(config.enginePath);
    if (!exeFile.existsSync()) {
      throw EngineException('Khong tim thay engine: ${config.enginePath}');
    }
    // workingDirectory = thư mục engine để DLL (onnxruntime...) + model tương
    // đối resolve đúng.
    _proc = await Process.start(exeFile.absolute.path, const [
      '--uci-nn',
    ], workingDirectory: exeFile.parent.absolute.path);

    _outSub = _proc!.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(_onLine);
    _errSub = _proc!.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen((l) {
          // ignore: avoid_print
          print('[engine:stderr] $l');
        });

    // --- Handshake UCI ---
    _send('uci');
    await _expect(
      (l) => l.trim() == 'uciok',
      timeout: const Duration(seconds: 10),
      what: 'uciok',
    );

    if (config.modelPath != null) {
      _send('setoption name WeightsFile value ${config.modelPath}');
    }
    _send('setoption name Provider value ${config.provider}');
    if (config.visits != null) {
      _send('setoption name Visits value ${config.visits}');
    }
    if (config.selfPlay) {
      for (final (name, value) in config.selfPlayUciOptions) {
        _send('setoption name $name value $value');
      }
      // Chỉ để ghi nhật ký: engine báo 8 nước nhiều lượt tìm nhất (không đổi cách chọn nước).
      _send('setoption name MultiPV value 8');
      _send('setoption name RootStats value true');
      _log = SelfPlayLog(
        '# tự đấu ${DateTime.now().toIso8601String()} · model ${config.modelPath} · '
        'provider ${config.provider} · ${config.thinkSummary} · '
        'options ${config.selfPlayUciOptions.map((o) => "${o.$1}=${o.$2}").join(" ")}',
        dir: config.logDir,
      );
    } else if (_playing) {
      for (final (name, value) in config.playUciOptions) {
        _send('setoption name $name value $value');
      }
      // Nhật ký ván chơi (choi_log/choi_*.txt): mỗi nước, lần tìm của máy (8 nước nhiều lượt tìm nhất, chỉ để ghi).
      _send('setoption name MultiPV value 8');
      _send('setoption name RootStats value true');
      _log = SelfPlayLog(
        '# chơi với máy ${DateTime.now().toIso8601String()} · bạn cầm ${config.humanPlaysWhite ? "Trắng" : "Đen"} · '
        'model ${config.modelPath} · provider ${config.provider} · ${config.thinkSummary} · options '
        '${[...config.playUciOptions, ...config.extraUciOptions].map((o) => "${o.$1}=${o.$2}").join(" ")}',
        dir: config.logDir ?? 'choi_log',
        prefix: 'choi',
      );
    }
    // GPU qua DirectML: lô 64 (đo 2026-11-29, Iris Xe, mạng xuất từ train.py: 177 lượt / giây ở lô 64, 141 ở lô 32 như
    // sinh dữ liệu). Cỡ lô chỉ đổi thứ tự lượt thăm được gom, không đổi cách tìm kiếm.
    if (config.provider == 'dml' && config.replayPath == null && config.replayDir == null) {
      _send('setoption name FixedBatch value ${LaunchConfig.dmlBatch}');
      _send('setoption name minibatch-size value ${LaunchConfig.dmlBatch}');
    }
    // Tham số nâng cao của màn hình chính: sau cùng, ghi đè mọi thứ ở trên.
    for (final (name, value) in config.extraUciOptions) {
      _send('setoption name $name value $value');
    }

    // isready: engine (re)dựng backend nếu có model -> chờ lâu hơn.
    _send('isready');
    await _expect(
      (l) => l.trim() == 'readyok',
      timeout: const Duration(seconds: 60),
      what: 'readyok',
    );
    _started = true;
  }

  @override
  Future<void> newGame({String? fen}) async {
    _ensureStarted();
    _send('ucinewgame');
    _moves.clear();
    final base = fen ?? config.startFen;
    _basePositionCmd = (base == null || base.isEmpty)
        ? 'position startpos'
        : 'position fen $base';
    _sendPosition();
    await _syncReady();
  }

  @override
  Future<void> applyMove(String uci) async {
    _ensureStarted();
    if (_playing && uci != _engineMove) {
      _log?.humanEntry(ply: _moves.length, positionCmd: _positionCmd(), move: uci);
    }
    _engineMove = null;
    _moves.add(uci);
    _sendPosition();
    await _syncReady();
  }

  @override
  Future<List<String>> legalMoves() async {
    _ensureStarted();
    _send('legalmoves');
    final line = await _expect(
      (l) => l.startsWith('legalmoves'),
      what: 'legalmoves',
    );
    final parts = line.trim().split(RegExp(r'\s+'));
    return parts.length > 1 ? parts.sublist(1) : <String>[];
  }

  @override
  Future<String> currentFen() async {
    _ensureStarted();
    _send('fen');
    final line = await _expect((l) => l.startsWith('fen '), what: 'fen');
    return line.substring(4).trim();
  }

  @override
  Future<GameResult> gameResult() async {
    _ensureStarted();
    _send('result');
    final line = await _expect((l) => l.startsWith('result '), what: 'result');
    switch (line.substring(7).trim()) {
      case 'white':
        return GameResult.white;
      case 'black':
        return GameResult.black;
      case 'draw':
        return GameResult.draw;
      default:
        return GameResult.undecided;
    }
  }

  @override
  Future<String> bestMove() async {
    _ensureStarted();
    _goPosition = _positionCmd();
    _lastInfo.clear();
    _lastStats.clear();
    if (config.visits != null) {
      _send('go nodes ${config.visits}');
    } else {
      _send(
        'go movetime ${config.movetimeMs ?? LaunchConfig.defaultMovetimeMs}',
      );
    }
    final line = await _expect(
      (l) => l.startsWith('bestmove'),
      timeout: const Duration(minutes: 5),
      what: 'bestmove',
    );
    final parts = line.trim().split(RegExp(r'\s+'));
    final best = parts.length > 1 ? parts[1] : '0000';
    _engineMove = best;
    if (_log != null) {
      _lastSearch = SearchRecord(
        ply: _moves.length,
        bestmove: best,
        positionCmd: _goPosition,
        infos: [for (final k in (_lastInfo.keys.toList()..sort())) _lastInfo[k]!],
        stats: List.of(_lastStats),
      );
    }
    _log?.entry(
      ply: _moves.length,
      positionCmd: _goPosition,
      infos: Map.of(_lastInfo),
      stats: List.of(_lastStats),
      bestmove: best,
    );
    return best;
  }

  @override
  void noteResult(String text) => _log?.result(text);

  @override
  Future<void> dispose() async {
    try {
      _send('quit');
    } catch (_) {}
    await _outSub?.cancel();
    await _errSub?.cancel();
    _proc?.kill();
    _proc = null;
    _started = false;
    // Hủy mọi yêu cầu đang chờ.
    for (final p in _pending) {
      if (!p.completer.isCompleted) {
        p.completer.completeError(EngineException('Engine da dong'));
      }
    }
    _pending.clear();
  }

  // ----------------- nội bộ -----------------

  void _ensureStarted() {
    if (!_started) throw EngineException('Engine chua start()');
  }

  String _positionCmd() {
    final mv = _moves.isEmpty ? '' : ' moves ${_moves.join(' ')}';
    return '$_basePositionCmd$mv';
  }

  void _sendPosition() => _send(_positionCmd());

  /// Rào đồng bộ: `position`/`ucinewgame` không có phản hồi, dùng isready/readyok
  /// để chắc engine đã xử lý xong trước khi đi tiếp.
  Future<void> _syncReady() async {
    _send('isready');
    await _expect(
      (l) => l.trim() == 'readyok',
      timeout: const Duration(seconds: 30),
      what: 'readyok',
    );
  }

  void _send(String cmd) {
    if (verbose) {
      // ignore: avoid_print
      print('[engine:<<] $cmd');
    }
    _proc?.stdin.writeln(cmd);
  }

  Future<String> _expect(
    bool Function(String) match, {
    Duration timeout = const Duration(seconds: 15),
    String what = '',
  }) {
    final p = _Pending(match);
    _pending.add(p);
    return p.completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(p);
        throw EngineException('Engine khong phan hoi "$what" dung han');
      },
    );
  }

  void _onLine(String line) {
    if (verbose) {
      // ignore: avoid_print
      print('[engine:>>] $line');
    }
    if (_log != null && line.startsWith('info string stat ')) {
      _lastStats.add(line.substring(17));
    } else if (_log != null && line.startsWith('info depth ')) {
      final m = RegExp(r'multipv (\d+)').firstMatch(line);
      if (m != null) _lastInfo[int.parse(m.group(1)!)] = line.substring(5);
    }
    for (var i = 0; i < _pending.length; i++) {
      if (_pending[i].match(line)) {
        final p = _pending.removeAt(i);
        if (!p.completer.isCompleted) p.completer.complete(line);
        return;
      }
    }
  }
}

class _Pending {
  final bool Function(String) match;
  final Completer<String> completer = Completer<String>();
  _Pending(this.match);
}

class EngineException implements Exception {
  final String message;
  EngineException(this.message);
  @override
  String toString() => 'EngineException: $message';
}
