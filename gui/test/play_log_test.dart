import 'dart:io';

import 'package:fairyzero_gui/config/replay_loader.dart';
import 'package:fairyzero_gui/domain/board_state.dart' show kVariantStartposFen;
import 'package:fairyzero_gui/domain/game_controller.dart';
import 'package:fairyzero_gui/engine/engine_service.dart';
import 'package:fairyzero_gui/engine/self_play_log.dart';
import 'package:flutter_test/flutter_test.dart';

/// Engine giả: người cầm Trắng đi a3a4, máy đáp a8a7, rồi ván hết (Trắng thắng); ghi các kết quả nhật ký nhận được.
class _FakeEngine implements EngineService, GameLogSink {
  final List<String> moves = [];
  final List<String> noted = [];

  @override
  Future<void> start() async {}
  @override
  Future<void> newGame({String? fen}) async => moves.clear();
  @override
  Future<void> applyMove(String uci) async => moves.add(uci);
  @override
  Future<List<String>> legalMoves() async => moves.isEmpty ? ['a3a4'] : (moves.length == 1 ? ['a8a7'] : []);
  @override
  Future<String> currentFen() async => kVariantStartposFen.replaceFirst(' w ', moves.length.isOdd ? ' b ' : ' w ');
  @override
  Future<GameResult> gameResult() async => moves.length >= 2 ? GameResult.white : GameResult.undecided;
  @override
  Future<String> bestMove() async => 'a8a7';
  @override
  Future<void> dispose() async {}
  @override
  void noteResult(String text) => noted.add(text);
}

void main() {
  _extra();
  test('nhật ký ván chơi: đủ các nước (cả nước cuối của người), bảng tìm kiếm chỉ cho nước của máy, dòng kết quả', () {
    final dir = Directory.systemTemp.createTempSync('fz_choi');
    final log = SelfPlayLog('# chơi với máy · bạn cầm Trắng', dir: dir.path, prefix: 'choi');
    const fen = 'k9/10/10/10/10/10/10/10/10/9K w - - 8+8 0 1';
    log.humanEntry(ply: 0, positionCmd: 'position fen $fen', move: 'j1j2');
    log.entry(
      ply: 1,
      positionCmd: 'position fen $fen moves j1j2',
      infos: {1: 'depth 3 multipv 1 score cp 10 nodes 800 pv a10b10'},
      stats: [],
      bestmove: 'a10b10',
    );
    log.humanEntry(ply: 2, positionCmd: 'position fen $fen moves j1j2 a10b10', move: 'j2j3');
    log.result('Trắng thắng · ... · 3 nửa nước');
    expect(tenTep(log.path!).startsWith('choi_'), isTrue);
    final g = readReplayFile(log.path!);
    expect(g.startFen, fen);
    expect(g.moves, ['j1j2', 'a10b10', 'j2j3']);
    expect(g.searches.keys.toList(), [1], reason: 'chỉ nước của máy có lần tìm');
    expect(File(log.path!).readAsStringSync().trimRight().endsWith('# kết quả: Trắng thắng · ... · 3 nửa nước'), isTrue);
    dir.deleteSync(recursive: true);
  });

  test('GameController báo kết quả cho nhật ký đúng một lần khi hết ván', () async {
    final e = _FakeEngine();
    final c = GameController(engine: e, humanIsWhite: true);
    await c.init();
    await c.playHumanUci('a3a4');
    expect(c.gameOver, isTrue);
    expect(e.noted.length, 1);
    expect(e.noted.single.startsWith('Trắng thắng'), isTrue);
    c.dispose();
  });
}

/// Như [_FakeEngine] nhưng ghi lại lúc nào nước được áp trong chế độ nạp lại ([MoveRestorer]).
class _RestoreEngine extends _FakeEngine implements MoveRestorer {
  bool _restoring = false;
  final List<(String, bool)> applied = [];
  @override
  set restoring(bool on) => _restoring = on;
  @override
  Future<void> applyMove(String uci) async {
    applied.add((uci, _restoring));
    await super.applyMove(uci);
  }
}

void _extra() {
  test('chơi tiếp: nạp lại nước đã đi (không ghi lại vào nhật ký), tới lượt máy thì máy đi tiếp', () async {
    final e = _RestoreEngine();
    final c = GameController(engine: e, humanIsWhite: true);
    await c.init(resumeMoves: ['a3a4']);
    expect(e.applied.first, ('a3a4', true), reason: 'nước nạp lại phải áp trong chế độ restoring');
    expect(e.applied.last, ('a8a7', false), reason: 'máy đi tiếp sau khi nạp xong');
    expect(c.moves, ['a3a4', 'a8a7']);
    expect(c.fens.length, c.moves.length + 1);
    expect(c.gameOver, isTrue);
    c.dispose();
  });

  test('chơi tiếp: nước trong nhật ký không hợp lệ thì dừng ở đó và báo', () async {
    final e = _RestoreEngine();
    final c = GameController(engine: e, humanIsWhite: true);
    await c.init(resumeMoves: ['b3b4']);
    expect(c.moves, isEmpty);
    expect(c.status, contains('không hợp lệ'));
    c.dispose();
  });

  test('nhật ký chơi tiếp ghi nối vào đúng tệp cũ, đọc lại ra đủ cả ván', () {
    final dir = Directory.systemTemp.createTempSync('fz_tiep');
    final log = SelfPlayLog('# chơi với máy · bạn cầm Trắng', dir: dir.path, prefix: 'choi');
    const fen = 'k9/10/10/10/10/10/10/10/10/9K w - - 8+8 0 1';
    log.humanEntry(ply: 0, positionCmd: 'position fen $fen', move: 'j1j2');
    final path = log.path!;
    final cont = SelfPlayLog.resume(path, '# chơi tiếp');
    cont.entry(
      ply: 1,
      positionCmd: 'position fen $fen moves j1j2',
      infos: {1: 'depth 3 multipv 1 score cp 10 nodes 800 pv a10b10'},
      stats: [],
      bestmove: 'a10b10',
    );
    cont.humanEntry(ply: 2, positionCmd: 'position fen $fen moves j1j2 a10b10', move: 'j2j3');
    expect(Directory(dir.path).listSync().length, 1, reason: 'không mở tệp mới');
    final g = readReplayFile(path);
    expect(g.startFen, fen);
    expect(g.moves, ['j1j2', 'a10b10', 'j2j3']);
    dir.deleteSync(recursive: true);
  });

  test('thế khởi đầu ngẫu nhiên: bàn trống cho tới khi engine báo thế thật', () async {
    final e = _FakeEngine();
    final c = GameController(engine: e, humanIsWhite: true, blankUntilLoaded: true);
    expect(c.board.pieceCounts(), (0, 0));
    await c.init();
    expect(c.board.pieceCounts().$1, greaterThan(0));
    c.dispose();
    final plain = GameController(engine: _FakeEngine(), humanIsWhite: true);
    expect(plain.board.pieceCounts().$1, greaterThan(0), reason: 'thế chuẩn: vẽ ngay như trước');
    plain.dispose();
  });
}

String tenTep(String p) => p.split(RegExp(r'[\\/]')).last;
