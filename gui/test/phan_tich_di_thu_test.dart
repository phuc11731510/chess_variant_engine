// Màn Phân tích như bàn phân tích tự do: đi thử một nước bất kỳ trên bàn (chạm / kéo / phong cấp), rồi chạy lại MCTS ở thế sau
// nước đó; lùi nước, quay về thế của ván, đi xuống cây khi nước thử trùng một nút của cây.
import 'package:fairyzero_gui/domain/board_state.dart';
import 'package:fairyzero_gui/domain/chon_nuoc.dart';
import 'package:fairyzero_gui/engine/engine_service.dart';
import 'package:fairyzero_gui/engine/phan_tich.dart';
import 'package:fairyzero_gui/ui/board_view.dart';
import 'package:fairyzero_gui/ui/phan_tich_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Engine tìm kiếm giả: ghi lại các thế được tìm; cây luôn có hai nước con của gốc.
class _PT extends PhanTich {
  _PT() : super(gen: 7, onnxPath: 'x');
  final calls = <List<String>>[];
  String? _tp;

  @override
  String? get treePosition => _tp;

  @override
  Future<TienDoTim> tim(String startFen, List<String> moves, int nodes,
      {bool fresh = false, void Function(TienDoTim)? onProgress}) async {
    calls.add(List.of(moves));
    _tp = PhanTich.positionCmd(startFen, moves);
    return TienDoTim(nodes, 100, done: true, bestmove: 'b8b7');
  }

  @override
  Future<NutCay> cay(List<String> path) async {
    if (_tp == null) throw StateError('chưa tìm kiếm');
    final kids = path.isEmpty
        ? [const NutCon('b8b7', 500, 0.4, 0.1, 0.0, false), const NutCon('d8d7', 0, 0.01, 0.0, 0.0, false)]
        : [const NutCon('b3b4', 90, 0.3, 0.1, 0.0, false)];
    return NutCay(path, path.isEmpty ? 800 : 500, 0.1, 0.0, 100, false, kids);
  }

  @override
  void dung() {}
}

/// Engine luật cờ giả: bên Trắng đi b3b4 / c3c4, bên Đen đi b8b7 / c8c7 / d8d7 (bàn là thế xuất phát thật, đổi bên đi theo số nước).
class _Rules implements EngineService {
  int applied = 0;
  @override
  Future<void> start() async {}
  @override
  Future<void> newGame({String? fen}) async => applied = 0;
  @override
  Future<void> applyMove(String uci) async => applied++;
  @override
  Future<List<String>> legalMoves() async => applied.isEven ? ['b3b4', 'c3c4'] : ['b8b7', 'c8c7', 'd8d7'];
  @override
  Future<String> currentFen() async => kVariantStartposFen.replaceFirst(' w ', applied.isOdd ? ' b ' : ' w ');
  @override
  Future<GameResult> gameResult() async => GameResult.undecided;
  @override
  Future<String> bestMove() async => throw StateError('không tìm');
  @override
  Future<void> dispose() async {}
}

Future<_PT> _mo(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 1100);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final pt = _PT();
  await tester.pumpWidget(MaterialApp(
    home: PhanTichScreen(
      pt: pt,
      startFen: kVariantStartposFen,
      moves: const [],
      title: 'Ván thử · thế xuất phát',
      nextPlayed: 'b3b4',
      rulesFactory: (_) => _Rules(),
    ),
  ));
  await tester.pumpAndSettle();
  return pt;
}

BoardView _bv(WidgetTester t) => t.widget<BoardView>(find.byType(BoardView));

/// Đi một nước bằng hai lần chạm ô (r, f) -> (r2, f2).
Future<void> _di(WidgetTester t, int r, int f, int r2, int f2) async {
  _bv(t).onTapSquare!(r, f);
  await t.pump();
  _bv(t).onTapSquare!(r2, f2);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('đi thử một nước rồi Tìm mới: MCTS chạy ở thế sau nước đó, nước thử hiện thành chip', (tester) async {
    final pt = await _mo(tester);
    expect(find.textContaining('Muốn thử một nước'), findsOneWidget);
    // chạm b3 (hàng 3 = r 2, cột b = f 1): chọn quân, hiện ô đi tới
    _bv(tester).onTapSquare!(2, 1);
    await tester.pump();
    expect(_bv(tester).selectedFlat, 21);
    expect(_bv(tester).targetFlats, {31});
    _bv(tester).onTapSquare!(3, 1);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'b3b4'), findsOneWidget, reason: 'nước thử thành chip');
    expect(find.textContaining('Các nước bạn đã đi thử'), findsOneWidget);
    expect(_bv(tester).lastMoveFlats, {21, 31});
    expect(find.textContaining('Chưa có cây cho thế này'), findsOneWidget);
    expect(pt.calls, isEmpty, reason: 'không tự tìm khi người xem chưa bấm');
    await tester.tap(find.text('Tìm mới'));
    await tester.pumpAndSettle();
    expect(pt.calls, [
      ['b3b4']
    ], reason: 'tìm ở thế sau nước thử, tính từ thế của ván');
    expect(find.textContaining('Nút: N 800'), findsOneWidget);
  });

  testWidgets('nước thử trùng nút của cây thì đi xuống cây; nước ngoài cây thì thành thế mới; Lùi một nước trả cây về', (tester) async {
    final pt = await _mo(tester);
    await _di(tester, 2, 1, 3, 1); // b3b4
    await tester.tap(find.text('Tìm mới'));
    await tester.pumpAndSettle();
    // Đen đi b8b7 (r 7, f 1 -> r 6): có trong cây với 500 lượt -> đi xuống nút, KHÔNG thêm vào đường thử
    await _di(tester, 7, 1, 6, 1);
    expect(find.widgetWithText(ActionChip, 'b8b7'), findsOneWidget, reason: 'chip của đường đi xuống trong cây');
    expect(find.widgetWithText(ActionChip, 'b3b4'), findsOneWidget, reason: 'đường nước thử vẫn chỉ có b3b4');
    expect(find.textContaining('Nút: N 500'), findsOneWidget);
    expect(pt.calls.length, 1);
    // Lùi một nước: lên gốc của cây
    await tester.tap(find.text('Lùi một nước'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nút: N 800'), findsOneWidget);
    // Đen đi c8c7 (không có trong cây): thế mới, cây không còn
    await _di(tester, 7, 2, 6, 2);
    expect(find.widgetWithText(ActionChip, 'c8c7'), findsOneWidget);
    expect(find.textContaining('Nút:'), findsNothing);
    expect(find.textContaining('Chưa có cây cho thế này'), findsOneWidget);
    // Lùi một nước: quay về thế sau b3b4, cây của thế đó còn nguyên trong engine nên hiện lại
    await tester.tap(find.text('Lùi một nước'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'c8c7'), findsNothing);
    expect(find.textContaining('Nút: N 800'), findsOneWidget);
    // Thế của ván: bỏ hết nước thử
    await tester.tap(find.widgetWithText(ActionChip, 'Thế của ván'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'b3b4'), findsNothing);
    expect(find.textContaining('Muốn thử một nước'), findsOneWidget);
    expect(find.textContaining('Chưa có cây cho thế này'), findsOneWidget, reason: 'cây engine đang giữ là của thế khác');
  });

  testWidgets('Tìm mới khi đang đi sâu trong cây: tìm ở đúng thế đang hiện, không quay về gốc cũ', (tester) async {
    final pt = await _mo(tester);
    await _di(tester, 2, 1, 3, 1); // b3b4
    await tester.tap(find.text('Tìm mới'));
    await tester.pumpAndSettle();
    await _di(tester, 7, 1, 6, 1); // b8b7: nút có 500 lượt -> đi xuống cây
    expect(find.textContaining('Nút: N 500'), findsOneWidget);
    await _di(tester, 2, 1, 3, 1); // Trắng đi b3b4: là nút con có 90 lượt của cây giả -> đi tiếp xuống cây
    expect(find.widgetWithText(ActionChip, 'b3b4'), findsNWidgets(2), reason: 'một chip ở đường nước thử, một chip ở đường đi sâu trong cây');
    await tester.tap(find.text('Tìm mới'));
    await tester.pumpAndSettle();
    expect(pt.calls.last, ['b3b4', 'b8b7', 'b3b4'], reason: 'thế đang hiện = sau cả đường đi sâu trong cây');
    expect(find.textContaining('Nút: N 800'), findsOneWidget, reason: 'cây mới có gốc ở thế vừa tìm');
    // đường nước thử giờ gồm cả các nước đã đi sâu
    expect(find.widgetWithText(ActionChip, 'b8b7'), findsOneWidget);
  });

  testWidgets('bật "Tự tìm sau mỗi nước tôi đi": đi một nước là tìm luôn ở thế mới', (tester) async {
    final pt = await _mo(tester);
    await tester.tap(find.text('Tự tìm sau mỗi nước tôi đi'));
    await tester.pump();
    await _di(tester, 2, 2, 3, 2); // c3c4
    await tester.pumpAndSettle();
    expect(pt.calls, [
      ['c3c4']
    ]);
    expect(find.textContaining('Nút: N 800'), findsOneWidget);
  });

  test('ChonNuoc: chọn, đổi quân, bỏ chọn, kéo thả', () {
    final c = ChonNuoc();
    c.reset(BoardState.fromFen(kVariantStartposFen), ['b3b4', 'c3c4']);
    expect(c.tap(2, 1), isNull);
    expect(c.selected!.flat, 21);
    expect(c.tap(2, 2), isNull, reason: 'chạm quân khác của bên đi: đổi quân chọn');
    expect(c.selected!.flat, 22);
    expect(c.tap(5, 5), isNull, reason: 'chạm ô trống không phải ô đi tới: bỏ chọn');
    expect(c.selected, isNull);
    expect(c.tap(7, 1), isNull, reason: 'quân của bên không có lượt: không chọn');
    expect(c.selected, isNull);
    expect(c.beginDrag(2, 1), isTrue);
    expect(c.endDrag(3, 1), 'b3b4');
    expect(c.beginDrag(0, 0), isFalse, reason: 'quân không có nước hợp lệ');
    expect(c.beginDrag(2, 1), isTrue);
    expect(c.endDrag(4, 1), isNull, reason: 'thả sai ô: bỏ chọn');
    expect(c.selected, isNull);
  });

  test('ChonNuoc: phong cấp bắt buộc (hàng 9) và tuỳ chọn (hàng 8: có nước đứng lại)', () {
    final c = ChonNuoc();
    c.reset(BoardState.fromFen('9k/P9/10/10/10/10/10/10/10/K9 w - - 8+8 0 1'), ['a9a10r', 'a9a10q', 'a9a10n']);
    expect(c.tap(8, 0), isNull);
    expect(c.targets, {90});
    expect(c.tap(9, 0), isNull, reason: 'nhiều nước tới cùng ô: hiện bảng chọn quân, chưa đi');
    expect(c.promoSquare, 90);
    expect(c.promoOptions, ['q', 'r', 'n'], reason: 'xếp mạnh đến yếu');
    expect(c.tap(5, 5), isNull, reason: 'đang chờ chọn quân: bỏ qua chạm');
    expect(c.choosePromotion('r'), 'a9a10r');
    expect(c.promoSquare, isNull);

    c.reset(BoardState.fromFen('9k/10/P9/10/10/10/10/10/10/K9 w - - 8+8 0 1'), ['a8a9', 'a8a9q', 'a8a9m']);
    expect(c.tap(7, 0), isNull);
    expect(c.tap(8, 0), isNull);
    expect(c.promoOptions, ['q', 'm', 'p'], reason: 'thêm chính quân đang đi = không phong');
    expect(c.choosePromotion('p'), 'a8a9');
    expect(c.tap(7, 0), isNull);
    expect(c.tap(8, 0), isNull);
    expect(c.choosePromotion(''), isNull, reason: 'huỷ bảng chọn');
    expect(c.promoSquare, isNull);
  });

  test('ChonNuoc: thế hết nước đi', () {
    final c = ChonNuoc();
    expect(c.noMoves, isFalse, reason: 'chưa có bàn');
    c.reset(BoardState.fromFen(kVariantStartposFen), const []);
    expect(c.noMoves, isTrue);
    expect(c.tap(2, 1), isNull);
    expect(c.selected, isNull);
  });
}
