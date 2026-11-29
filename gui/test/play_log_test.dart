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

String tenTep(String p) => p.split(RegExp(r'[\\/]')).last;
