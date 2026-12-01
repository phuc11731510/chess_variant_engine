// Chơi với máy xong ván: nút "Phân tích ván" (mở lại ván vừa chơi ở chế độ xem lại + phân tích MCTS, như app xem ván).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fairyzero_gui/config/launch_config.dart';
import 'package:fairyzero_gui/domain/board_state.dart' show kVariantStartposFen;
import 'package:fairyzero_gui/engine/engine_service.dart';
import 'package:fairyzero_gui/main.dart';

/// Engine giả: người cầm Trắng đi a3a4 rồi hết ván (Trắng thắng); có đường dẫn nhật ký như UciProcessEngine.
class _Engine implements EngineService, GameLogPath {
  final List<String> moves = [];
  final bool ends;
  _Engine({required this.ends});
  @override
  String? get logPath => moves.isEmpty ? null : '/giả/choi_20261201_000000.txt';
  @override
  Future<void> start() async {}
  @override
  Future<void> newGame({String? fen}) async => moves.clear();
  @override
  Future<void> applyMove(String uci) async => moves.add(uci);
  @override
  Future<List<String>> legalMoves() async => moves.isEmpty ? ['a3a4'] : [];
  @override
  Future<String> currentFen() async => kVariantStartposFen.replaceFirst(' w ', moves.length.isOdd ? ' b ' : ' w ');
  @override
  Future<GameResult> gameResult() async => ends && moves.isNotEmpty ? GameResult.white : GameResult.undecided;
  @override
  Future<String> bestMove() async => '0000';
  @override
  Future<void> dispose() async {}
}

void main() {
  testWidgets('nút Phân tích ván chỉ hiện khi hết ván và có nhật ký', (tester) async {
    final got = <String>[];
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final ends in [false, true]) {
      final e = _Engine(ends: ends);
      await tester.pumpWidget(MaterialApp(
        home: BoardScreen(
          key: UniqueKey(),
          config: const LaunchConfig(enginePath: '', humanPlaysWhite: true, demoMove: 'a3a4'),
          engineFactory: (_) => e,
          desktopBar: true,
          touchUi: true,
          title: 'Chơi với máy',
          onAnalyze: got.add,
        ),
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final co = find.byTooltip('Phân tích ván này (MCTS + cây tìm kiếm, cả nước của bạn và của máy)');
      expect(co, ends ? findsOneWidget : findsNothing, reason: ends ? 'hết ván: có nút' : 'ván đang chơi: không có nút');
      if (ends) {
        await tester.tap(co);
        await tester.pump();
        expect(got, ['/giả/choi_20261201_000000.txt']);
      }
    }
  });

  testWidgets('không có onAnalyze (máy tính / app xem ván): không có nút', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final e = _Engine(ends: true);
    await tester.pumpWidget(MaterialApp(
      home: BoardScreen(
        config: const LaunchConfig(enginePath: '', demoMove: 'a3a4'),
        engineFactory: (_) => e,
        desktopBar: true,
        touchUi: true,
      ),
    ));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(find.byIcon(Icons.account_tree_outlined), findsNothing);
  });
}
