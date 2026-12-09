// Quân đã bị ăn: đếm bằng cách so FEN liền nhau (phong cấp không bị tính là ăn), bảng mỗi loại một cột + chỉ số dưới,
// hiện ở màn xem ván (dưới bảng tìm kiếm) và ở màn Phân tích (cạnh bàn).
import 'dart:io';

import 'package:fairyzero_gui/config/launch_config.dart';
import 'package:fairyzero_gui/domain/captured.dart';
import 'package:fairyzero_gui/engine/engine_service.dart';
import 'package:fairyzero_gui/engine/phan_tich.dart';
import 'package:fairyzero_gui/main.dart';
import 'package:fairyzero_gui/ui/board_view.dart';
import 'package:fairyzero_gui/ui/captured_panel.dart';
import 'package:fairyzero_gui/ui/phan_tich_screen.dart';
import 'package:fairyzero_gui/ui/search_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

// Ván thử 3 nửa nước: T ăn Mã đen (c10... n), Đen ăn Tốt trắng, T ăn Mã đen còn lại. Sau cùng: Đen mất n×2, Trắng mất p×1.
const _f0 = 'knn7/10/10/10/10/10/10/10/PPP7/K9 w - - 8+8 0 1';
const _f1 = 'kPn7/10/10/10/10/10/10/10/PP8/K9 b - - 8+8 0 1';
const _f2 = 'k1n7/10/10/10/10/10/10/10/PP8/K9 w - - 8+8 0 1';
const _f3 = 'k1P7/10/10/10/10/10/10/10/P9/K9 b - - 8+8 0 1';
const _fens = [_f0, _f1, _f2, _f3];
const _moves = ['a1a2', 'a10a9', 'a2a3'];

class _Rules implements EngineService {
  int applied = 0;
  @override
  Future<void> start() async {}
  @override
  Future<void> newGame({String? fen}) async => applied = 0;
  @override
  Future<void> applyMove(String uci) async => applied++;
  @override
  Future<List<String>> legalMoves() async => applied < _moves.length ? [_moves[applied]] : [];
  @override
  Future<String> currentFen() async => _fens[applied];
  @override
  Future<GameResult> gameResult() async => applied >= _moves.length ? GameResult.white : GameResult.undecided;
  @override
  Future<String> bestMove() async => throw StateError('xem lại không tìm nước');
  @override
  Future<void> dispose() async {}
}

class _PT extends PhanTich {
  _PT() : super(gen: 7, onnxPath: 'x');
  @override
  String? get treePosition => null;
  @override
  Future<NutCay> cay(List<String> path) async => throw StateError('chưa tìm kiếm');
  @override
  void dung() {}
}

double _opacity(WidgetTester t, String key) =>
    t.widget<Opacity>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Opacity))).opacity;

Finder _text(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text));

void main() {
  test('CapturedTally: ăn quân, phong cấp không tính, tới thế bất kỳ', () {
    expect(CapturedTally.fromFens(const [_f0]).totalBlack, 0);
    final t1 = CapturedTally.fromFens(_fens, upTo: 1);
    expect(t1.black, {'n': 1});
    expect(t1.white, isEmpty);
    final t2 = CapturedTally.fromFens(_fens, upTo: 2);
    expect(t2.white, {'p': 1});
    final t3 = CapturedTally.fromFens(_fens);
    expect(t3.black, {'n': 2});
    expect(t3.white, {'p': 1});
    expect(CapturedTally.fromFens(_fens, upTo: 99).black, {'n': 2}, reason: 'upTo quá dài thì tính hết');
    // Phong cấp: Tốt trắng (hàng 9) lên hàng 10 thành Hậu, không ai bị ăn.
    final promo = CapturedTally.fromFens(const [
      '1k8/P9/10/10/10/10/10/10/10/K9 w - - 8+8 0 1',
      'Qk8/10/10/10/10/10/10/10/10/K9 b - - 8+8 0 1',
    ]);
    expect(promo.totalWhite + promo.totalBlack, 0);
    // Phong cấp kèm ăn: Tốt trắng ăn Xe đen ở hàng 10 và thành Hậu: chỉ Xe đen bị ăn.
    final promoCapture = CapturedTally.fromFens(const [
      'rk8/P9/10/10/10/10/10/10/10/K9 w - - 8+8 0 1',
      'Qk8/10/10/10/10/10/10/10/10/K9 b - - 8+8 0 1',
    ]);
    expect(promoCapture.black, {'r': 1});
    expect(promoCapture.white, isEmpty);
  });

  testWidgets('CapturedPanel: mỗi loại một cột cố định, 2 quân trở lên ghi số, loại chưa bị ăn để ô trống', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CapturedPanel(tally: const CapturedTally({'q': 1, 'p': 3}, {'n': 2, 'p': 1})),
      ),
    ));
    expect(_text('o_D_n'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('o_D_n')), matching: find.text('2')), findsOneWidget);
    expect(_text('o_D_p'), findsNothing, reason: 'một quân: chỉ biểu tượng, không số');
    expect(find.descendant(of: find.byKey(const ValueKey('o_T_p')), matching: find.text('3')), findsOneWidget);
    expect(_opacity(tester, 'o_D_n'), 1);
    expect(_opacity(tester, 'o_D_q'), lessThan(0.5), reason: 'Đen chưa mất Hậu: ô trống');
    expect(_opacity(tester, 'o_T_q'), 1);
    for (final t in CapturedPanel.columns) {
      expect(tester.getTopLeft(find.byKey(ValueKey('o_D_$t'))).dx, tester.getTopLeft(find.byKey(ValueKey('o_T_$t'))).dx,
          reason: 'cột loại $t thẳng hàng giữa hai bên');
    }
    // Hàng trên là Đen; lật bàn thì Trắng lên trên.
    expect(tester.getTopLeft(find.byKey(const ValueKey('o_D_p'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('o_T_p'))).dy));
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: CapturedPanel(tally: const CapturedTally({}, {}), flipped: true)),
    ));
    expect(tester.getTopLeft(find.byKey(const ValueKey('o_T_p'))).dy, lessThan(tester.getTopLeft(find.byKey(const ValueKey('o_D_p'))).dy));
  });

  testWidgets('màn xem ván: quân bị ăn đổi theo thế đang xem', (tester) async {
    tester.view.physicalSize = const Size(1340, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('fz_qba_');
    File('${dir.path}/chi_muc.tsv').writeAsStringSync(
        'so\ttep\tnua_nuoc\tket_qua\tquan_trang\tquan_den\tly_do\tghi_chu\n0\tvan_0000.txt\t3\tW\t2\t2\tno_moves\t\n');
    File('${dir.path}/van_0000.txt').writeAsStringSync('${_moves.join(' ')}\n');
    await tester.pumpWidget(MaterialApp(
      home: BoardScreen(
        config: LaunchConfig(enginePath: '', replayDir: dir.path),
        engineFactory: (_) => _Rules(),
        touchUi: true,
        prepareGame: (e) {},
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quan_bi_an')), findsOneWidget);
    expect(_opacity(tester, 'o_D_n'), lessThan(0.5), reason: 'đầu ván: chưa quân nào bị ăn');
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('o_D_n')), matching: find.text('2')), findsOneWidget);
    expect(_opacity(tester, 'o_T_p'), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft); // lùi về sau nửa nước 2: Đen mới mất 1 Mã
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const ValueKey('o_D_n')), matching: find.text('2')), findsNothing);
    expect(_opacity(tester, 'o_D_n'), 1);
    expect(tester.takeException(), isNull);
    dir.deleteSync(recursive: true);
  });

  testWidgets('màn xem ván dọc rộng: quân bị ăn nằm bên phải bảng thống kê, không lấy bớt chiều cao của bảng', (tester) async {
    tester.view.physicalSize = const Size(800, 1340);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('fz_qba2_');
    File('${dir.path}/chi_muc.tsv').writeAsStringSync(
        'so\ttep\tnua_nuoc\tket_qua\tquan_trang\tquan_den\tly_do\tghi_chu\n0\tvan_0000.txt\t3\tW\t2\t2\tno_moves\t\n');
    File('${dir.path}/van_0000.txt').writeAsStringSync('${_moves.join(' ')}\n');
    await tester.pumpWidget(MaterialApp(
      home: BoardScreen(
        config: LaunchConfig(enginePath: '', replayDir: dir.path),
        engineFactory: (_) => _Rules(),
        touchUi: true,
        prepareGame: (e) {},
      ),
    ));
    await tester.pumpAndSettle();
    final cap = tester.getRect(find.byKey(const ValueKey('quan_bi_an')));
    final table = tester.getRect(find.byType(SearchPanel));
    expect(cap.left, greaterThanOrEqualTo(table.right - 1), reason: 'cạnh bảng, không đè lên bảng');
    expect(cap.bottom, greaterThan(table.bottom - 80), reason: 'ở góc dưới bên phải');
    expect(table.height, greaterThan(cap.height * 2), reason: 'bảng thống kê giữ nguyên chiều cao, không bị lấy bớt');
    expect(tester.takeException(), isNull);
    dir.deleteSync(recursive: true);
  });

  testWidgets('màn Phân tích: quân bị ăn tới thế đang phân tích, hiện cạnh bàn', (tester) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: PhanTichScreen(
        pt: _PT(),
        startFen: _f0,
        moves: _moves,
        title: 'Ván thử',
        rulesFactory: (_) => _Rules(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quan_bi_an')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('o_D_n')), matching: find.text('2')), findsOneWidget);
    expect(_opacity(tester, 'o_T_p'), 1);
    final board = tester.getRect(find.byType(BoardView));
    final cap = tester.getRect(find.byKey(const ValueKey('quan_bi_an')));
    expect(cap.left, greaterThanOrEqualTo(board.right - 1), reason: 'màn rộng: bảng quân bị ăn nằm cạnh (bên phải) bàn');
    expect(tester.takeException(), isNull);
  });

  testWidgets('màn Phân tích hẹp (điện thoại dọc): quân bị ăn dưới bàn, không tràn', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: PhanTichScreen(pt: _PT(), startFen: _f0, moves: _moves, title: 'Ván thử', rulesFactory: (_) => _Rules()),
    ));
    await tester.pumpAndSettle();
    final board = tester.getRect(find.byType(BoardView));
    final cap = tester.getRect(find.byKey(const ValueKey('quan_bi_an')));
    expect(cap.top, greaterThanOrEqualTo(board.bottom - 1));
    expect(cap.right, lessThanOrEqualTo(400.5));
    expect(tester.takeException(), isNull);
  });
}
