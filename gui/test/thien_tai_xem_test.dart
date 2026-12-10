// Màn xem ván với ván của gói "thế thiên tài": mở thẳng ở dấu hiệu đầu, thanh dấu hiệu (nút tới / lui, giải thích nước !! / !),
// bàn tô nước vừa đi của ván ở MỌI thế, thế có dấu hiệu tô thêm nước thiên tài / nước hay (màu khác), ván thường không có thanh dấu hiệu.
import 'dart:convert';
import 'dart:io';

import 'package:fairyzero_gui/config/launch_config.dart';
import 'package:fairyzero_gui/engine/engine_service.dart';
import 'package:fairyzero_gui/main.dart';
import 'package:fairyzero_gui/ui/board_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Engine implements EngineService {
  final List<String> script;
  int applied = 0;
  _Engine(this.script);
  static const fen = 'k9/10/10/10/10/10/10/10/10/K9 w - - 8+8 0 1';

  @override
  Future<void> start() async {}
  @override
  Future<void> newGame({String? fen}) async => applied = 0;
  @override
  Future<void> applyMove(String uci) async => applied++;
  @override
  Future<List<String>> legalMoves() async => applied < script.length ? [script[applied]] : [];
  @override
  Future<String> currentFen() async => fen;
  @override
  Future<GameResult> gameResult() async => applied >= script.length ? GameResult.white : GameResult.undecided;
  @override
  Future<String> bestMove() async => throw StateError('xem lại không tìm nước');
  @override
  Future<void> dispose() async {}
}

const _tsv =
    'so\ttep\tnua_nuoc\tket_qua\tquan_trang\tquan_den\tly_do\tghi_chu\n'
    '0\tvan_0000.txt\t3\tW\t2\t2\tno_moves\t\n'
    '1\tvan_0001.txt\t3\tB\t2\t2\tchecks\t\n';

Map<String, dynamic> _mark(int ply, String nhan, String a8k, String a200, String a1) => {
  'nhan': nhan,
  'ply': ply,
  'fen': 'f$ply',
  'a8k': a8k,
  'a200': a200,
  'a1': a1,
  'g': 123.4,
  'p_a8k': 0.0456,
  'n200_a8k': 7,
};

Directory _lib() {
  final dir = Directory.systemTemp.createTempSync('fz_tt_xem_');
  File('${dir.path}/chi_muc.tsv').writeAsStringSync(_tsv);
  File('${dir.path}/van_0000.txt').writeAsStringSync('a1a2 a10a9 a2a3\n');
  File('${dir.path}/dau_hieu.json').writeAsStringSync(
    jsonEncode({
      '0': {
        'van': '1209111531-00003',
        'so_nuoc': 3,
        'ket_qua': 'Trắng thắng',
        'dau_hieu': [_mark(1, '!!', 'a10a9', 'a1a2', 'a2a3'), _mark(2, '!', 'a2a3', 'a2a3', 'a1a3')],
      },
    }),
  );
  return dir;
}

Future<void> _pump(WidgetTester tester, Size size, Directory dir, List<int> prepared) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: BoardScreen(
        config: LaunchConfig(enginePath: '', replayDir: dir.path),
        engineFactory: (_) => _Engine(['a1a2', 'a10a9', 'a2a3']),
        touchUi: true,
        prepareGame: (e) {
          prepared.add(e.id);
          File('${dir.path}/van_${e.id.toString().padLeft(4, '0')}.txt').writeAsStringSync('a1a2 a10a9 a2a3\n');
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mở ván có dấu hiệu: tới thẳng thế !! đầu tiên, bàn tô nước vừa đi của ván VÀ nước thiên tài (hai lớp riêng)', (tester) async {
    final dir = _lib();
    await _pump(tester, const Size(1340, 800), dir, []);
    expect(find.textContaining('nửa nước 1/3'), findsOneWidget, reason: 'mở ở thế sau 1 nửa nước = dấu hiệu đầu');
    expect(find.textContaining('dấu hiệu 1/2'), findsOneWidget);
    expect(find.textContaining('Nước thiên tài: a10a9'), findsOneWidget);
    expect(find.textContaining('tìm nông chọn a1a2'), findsOneWidget);
    expect(find.textContaining('4.6%'), findsOneWidget, reason: 'prior thô của a8k');
    expect(find.textContaining('hơn nước đối thủ 123 Elo'), findsOneWidget);
    // Nước ván vừa đi tới thế này (a1a2: a1 = 0, a2 = 10) và, ở lớp khác màu, nước thiên tài a10a9 (a10 = 90, a9 = 80).
    expect(tester.widget<BoardView>(find.byType(BoardView)).lastMoveFlats, {0, 10});
    expect(tester.widget<BoardView>(find.byType(BoardView)).suggestFlats, {90, 80});
  });

  testWidgets('nút dấu hiệu sau / trước nhảy giữa các thế, quay vòng; thế không có dấu hiệu thì tô nước vừa đi', (tester) async {
    final dir = _lib();
    await _pump(tester, const Size(1340, 800), dir, []);
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.pumpAndSettle();
    expect(find.textContaining('nửa nước 2/3'), findsOneWidget);
    expect(find.textContaining('dấu hiệu 2/2'), findsOneWidget);
    expect(find.textContaining('Nước hay: a2a3'), findsOneWidget);
    expect(tester.widget<BoardView>(find.byType(BoardView)).lastMoveFlats, {90, 80}, reason: 'nước vừa đi (a10a9)');
    expect(tester.widget<BoardView>(find.byType(BoardView)).suggestFlats, {10, 20}, reason: 'nước hay a2a3');
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.pumpAndSettle();
    expect(find.textContaining('dấu hiệu 1/2'), findsOneWidget, reason: 'hết dấu hiệu thì quay về dấu hiệu đầu');
    await tester.tap(find.byIcon(Icons.skip_previous));
    await tester.pumpAndSettle();
    expect(find.textContaining('dấu hiệu 2/2'), findsOneWidget, reason: 'lùi từ dấu hiệu đầu quay về dấu hiệu cuối');
    // sang thế không có dấu hiệu (đầu ván): thanh nói số dấu hiệu, bàn tô nước vừa đi (không có ở thế xuất phát)
    await tester.tap(find.byIcon(Icons.first_page));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ván có 2 thế được đánh dấu (1 !!, 1 !)'), findsOneWidget);
    expect(tester.widget<BoardView>(find.byType(BoardView)).lastMoveFlats, isEmpty);
    expect(tester.widget<BoardView>(find.byType(BoardView)).suggestFlats, isEmpty, reason: 'thế không có dấu hiệu thì không gợi ý');
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.textContaining('dấu hiệu 1/2'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nửa nước 3'), findsWidgets, reason: 'ở thế cuối bảng tìm kiếm nói nửa nước 3');
    expect(tester.widget<BoardView>(find.byType(BoardView)).lastMoveFlats, {10, 20}, reason: 'nước vừa đi (a2a3) được tô');
    expect(tester.widget<BoardView>(find.byType(BoardView)).suggestFlats, isEmpty);
  });

  testWidgets('ván không có dấu hiệu: không có thanh dấu hiệu, mở ở đầu ván; chuyển ván qua danh sách', (tester) async {
    final dir = _lib();
    final prepared = <int>[];
    await _pump(tester, const Size(1340, 800), dir, prepared);
    expect(find.byIcon(Icons.skip_next), findsOneWidget);
    if (find.text('Ván').evaluate().isNotEmpty) {
      await tester.tap(find.text('Ván')); // bảng chọn ván là ngăn kéo khi không đủ chỗ cạnh bàn
      await tester.pumpAndSettle();
    }
    await tester.tap(find.textContaining('#1').first);
    await tester.pumpAndSettle();
    expect(prepared, [0, 1]);
    expect(find.byIcon(Icons.skip_next), findsNothing, reason: 'ván 1 không có dấu hiệu');
    expect(find.textContaining('nửa nước 0/3'), findsOneWidget);
    expect(find.textContaining('dấu hiệu'), findsNothing);
  });

  testWidgets('màn hình dọc: thanh dấu hiệu + thanh nước đi vẫn vừa màn hình, bàn không tràn', (tester) async {
    final dir = _lib();
    await _pump(tester, const Size(800, 1340), dir, []);
    expect(find.textContaining('dấu hiệu 1/2'), findsOneWidget);
    final board = tester.getRect(find.byType(AspectRatio).first);
    final bar = tester.getRect(find.byIcon(Icons.skip_next));
    expect(board.bottom, lessThanOrEqualTo(bar.top + 1), reason: 'thanh dấu hiệu nằm dưới bàn');
    expect(tester.takeException(), isNull);
  });
}
