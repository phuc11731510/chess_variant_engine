import 'dart:async';

import 'package:flutter/material.dart';

import '../config/launch_config.dart';
import '../domain/board_state.dart';
import '../domain/advantage.dart';
import '../domain/captured.dart';
import '../domain/chon_nuoc.dart';
import '../domain/search_record.dart';
import '../domain/uci_move.dart';
import '../engine/engine_service.dart';
import '../engine/native_ffi_engine.dart';
import '../engine/phan_tich.dart';
import 'board_view.dart';
import 'captured_panel.dart';

/// Màn "Phân tích": chạy MCTS độc lập ở một thế (thế sau [moves] tính từ [startFen]) bằng mạng của [pt], rồi đi xuống
/// cây tìm kiếm để xem lượt thăm chia vào đâu. Cây còn nguyên tới khi tìm thế khác; "Tìm thêm" cộng lượt vào cùng cây.
///
/// Cũng là bàn phân tích tự do (như phân tích trên chess.com): chạm / kéo một quân trên bàn để đi THỬ một nước bất kỳ
/// (không cần là nước trong cây tìm kiếm), rồi bấm "Tìm mới" để chạy MCTS ở thế sau nước đó. Các nước đi thử xếp thành một
/// đường nối tiếp từ thế của ván ([moves]); bấm một nước trong đường đó để quay lại thế ấy, hoặc "Lùi một nước".
class PhanTichScreen extends StatefulWidget {
  final PhanTich pt;
  final String startFen;
  final List<String> moves;

  /// Dòng tiêu đề (vd "Ván 992.8 · sau nửa nước 24").
  final String title;

  /// Lần tìm trong dữ liệu huấn luyện ở CÙNG thế (lần đã chọn nước kế tiếp của ván), để so ở tầng gốc; null nếu không có.
  final SearchRecord? record;

  /// Nước ván đã đi tiếp từ thế này (null ở cuối ván).
  final String? nextPlayed;

  /// Dựng engine chỉ-luật-cờ cho bộ luật đã cho (để dựng bàn và liệt kê nước hợp lệ); null = engine thật (NativeFfiEngine).
  /// Chỉ để kiểm thử.
  final EngineService Function(int ruleSet)? rulesFactory;

  const PhanTichScreen({
    super.key,
    required this.pt,
    required this.startFen,
    required this.moves,
    required this.title,
    this.record,
    this.nextPlayed,
    this.rulesFactory,
  });

  @override
  State<PhanTichScreen> createState() => _PhanTichScreenState();
}

class _PhanTichScreenState extends State<PhanTichScreen> {
  static const _choices = [200, 800, 1600, 3000, 8000, 20000];
  int _nodes = 800;
  TienDoTim? _progress;
  bool _busy = false;
  String? _error;

  /// Đường đi từ gốc tới nút đang xem, và nút đó (null = chưa có cây cho thế này).
  List<String> _path = [];
  NutCay? _node;

  /// Các nước người xem đi thử, nối tiếp sau [PhanTichScreen.moves]; thế gốc của cây = thế sau cả đường này.
  List<String> _line = [];
  bool _autoSearch = false;

  /// Engine chỉ luật cờ để dựng FEN + nước hợp lệ của thế đang xem (engine phân tích đang giữ cây, không đặt thế khác lên nó được).
  EngineService? _rules;
  Future<void> _boardQueue = Future.value();
  final Map<String, ({String fen, List<String> legal, CapturedTally captured})> _posCache = {};
  CapturedTally _tally = CapturedTally.empty;
  Advantage? _advantage;
  BoardState? _board;
  Set<int> _lastMove = const {};
  final ChonNuoc _chon = ChonNuoc();
  String? _readyKey; // khoá thế mà bàn + nước hợp lệ đang hiện đã dựng xong

  List<String> get _base => [...widget.moves, ..._line];
  String get _posKey => [..._line, ..._path].join(' ');
  String get _rootCmd => PhanTich.positionCmd(widget.startFen, _base);
  bool get _atGamePosition => _line.isEmpty && _path.isEmpty;

  @override
  void initState() {
    super.initState();
    _showBoard();
    if (widget.pt.treePosition == _rootCmd) _open(const []);
  }

  @override
  void dispose() {
    widget.pt.dung();
    _rules?.dispose();
    super.dispose();
  }

  /// [fresh] = "Tìm mới": tìm ở đúng thế ĐANG HIỆN trên bàn. Đang đi sâu trong cây (đường [_path]) thì thế đang hiện chưa phải gốc
  /// của cây, nên gộp đường đó vào đường nước thử để nó thành gốc mới; không thì engine sẽ tìm lại ở gốc cũ và kéo người xem về đó.
  /// "Tìm thêm" (không [fresh]) cộng lượt vào cùng cây, ở gốc của nó.
  Future<void> _search({required bool fresh}) async {
    if (fresh && _path.isNotEmpty) {
      _line = [..._line, ..._path];
      _path = [];
      _node = null;
    }
    setState(() {
      _busy = true;
      _error = null;
      _progress = const TienDoTim(0, 0);
    });
    try {
      final r = await widget.pt.tim(widget.startFen, _base, _nodes,
          fresh: fresh, onProgress: (p) { if (mounted) setState(() => _progress = p); });
      if (!mounted) return;
      setState(() => _progress = r);
      await _open(fresh ? const [] : _path);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(List<String> path) async {
    try {
      final n = await widget.pt.cay(path);
      if (!mounted) return;
      setState(() {
        _path = List.of(path);
        _node = n;
        _error = null;
      });
      _showBoard();
    } catch (e) {
      if (!mounted) return;
      if (path.isNotEmpty) {
        await _open(const []);
      } else {
        setState(() {
          _node = null;
          _error = '$e';
        });
      }
    }
  }

  Future<void> _showBoard() {
    final key = _posKey;
    // Một yêu cầu một lúc: engine luật cờ chỉ có một ván, các yêu cầu chồng nhau sẽ giẫm lên nhau.
    return _boardQueue = _boardQueue.then((_) => _dungBan(key));
  }

  Future<void> _dungBan(String key) async {
    if (!mounted || key != _posKey) return;
    try {
      var p = _posCache[key];
      if (p == null) {
        final r = _rules ??= widget.rulesFactory?.call(widget.pt.ruleSet) ??
            NativeFfiEngine(const LaunchConfig(enginePath: ''), rulesOnly: true, ruleSet: widget.pt.ruleSet);
        await r.start();
        await r.newGame(fen: widget.startFen);
        final fens = [await r.currentFen()]; // FEN sau từng nửa nước: để đếm quân đã bị ăn
        for (final m in [...widget.moves, ..._line, ..._path]) {
          await r.applyMove(m);
          fens.add(await r.currentFen());
        }
        p = (fen: fens.last, legal: await r.legalMoves(), captured: CapturedTally.fromFens(fens));
        _posCache[key] = p;
      }
      if (!mounted || key != _posKey) return;
      final all = [...widget.moves, ..._line, ..._path];
      final mv = all.isEmpty ? null : UciMove.tryParse(all.last);
      setState(() {
        _board = BoardState.fromFen(p!.fen);
        _chon.reset(_board!, p.legal);
        _tally = p.captured;
        _advantage = Advantage.fromFen(p.fen);
        _readyKey = key;
        _lastMove = mv == null ? const {} : {mv.from.flat, mv.to.flat};
      });
    } catch (_) {
      // bàn cờ chỉ để nhìn: lỗi dựng FEN không chặn phân tích
    }
  }

  /// Bàn đã dựng xong cho thế đang xem (khác lúc vừa đổi thế, đang chờ engine luật cờ).
  bool get _boardReady => _board != null && _readyKey == _posKey;

  // --- đi thử nước trên bàn ---

  void _afterTouch() => setState(() {});

  void _tapSquare(int r, int f) {
    if (_busy || !_boardReady) return;
    final uci = _chon.tap(r, f);
    if (uci != null) {
      _userMove(uci);
    } else {
      _afterTouch();
    }
  }

  bool _beginDrag(int r, int f) {
    if (_busy || !_boardReady) return false;
    final ok = _chon.beginDrag(r, f);
    _afterTouch();
    return ok;
  }

  void _endDrag(int r, int f) {
    final uci = _chon.endDrag(r, f);
    if (uci != null) {
      _userMove(uci);
    } else {
      _afterTouch();
    }
  }

  void _cancelDrag() {
    _chon.clear();
    _afterTouch();
  }

  void _pickPromotion(String letter) {
    final uci = _chon.choosePromotion(letter);
    if (uci != null) {
      _userMove(uci);
    } else {
      _afterTouch();
    }
  }

  /// Người xem đi nước [uci] từ thế đang xem. Nước đó đã là một nút có lượt thăm của cây thì đi xuống nút ấy; không thì
  /// đây là nước ngoài cây: thế mới thành thế gốc để tìm lại ("Tìm mới"; cây cũ không còn thuộc thế đang xem).
  void _userMove(String uci) {
    final n = _node;
    if (n != null && n.children.any((c) => c.move == uci && c.n > 0 && !c.terminal)) {
      _open([..._path, uci]);
      return;
    }
    setState(() {
      _line = [..._line, ..._path, uci];
      _path = [];
      _node = null;
      _progress = null;
      _error = null;
      _chon.clear();
    });
    _showBoard();
    if (_autoSearch) _search(fresh: true);
  }

  /// Quay về thế sau [n] nước đi thử đầu tiên (0 = thế của ván). Cây hiện có còn dùng được nếu nó đúng là của thế đó.
  void _setLine(int n) {
    if (_busy) return;
    setState(() {
      _line = _line.sublist(0, n);
      _path = [];
      _node = null;
      _progress = null;
      _error = null;
      _chon.clear();
    });
    _showBoard();
    if (widget.pt.treePosition == _rootCmd) _open(const []);
  }

  /// Lùi một nước: đang đi sâu trong cây thì lên một nút, không thì bỏ nước đi thử cuối.
  void _undo() {
    if (_busy) return;
    if (_path.isNotEmpty) {
      _open(_path.sublist(0, _path.length - 1));
    } else if (_line.isNotEmpty) {
      _setLine(_line.length - 1);
    }
  }

  bool get _whiteToMove => _board?.whiteToMove ?? true;

  String _sign(double x, [int d = 3]) => '${x >= 0 ? '+' : ''}${x.toStringAsFixed(d)}';

  @override
  Widget build(BuildContext context) {
    final p = _progress;
    final node = _node;
    return Scaffold(
      backgroundColor: const Color(0xFF302E2B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262421),
        title: Text('Phân tích · gen${widget.pt.gen}${widget.pt.dangDung == null ? '' : ' · ${widget.pt.dangDung}'}',
            style: const TextStyle(fontSize: 17)),
      ),
      body: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth > c.maxHeight && c.maxWidth >= 700;
        final boardSide = wide ? c.maxHeight - 24 : (c.maxWidth < 420 ? c.maxWidth - 24 : 400.0);
        final board = _board == null
            ? SizedBox(width: boardSide, height: boardSide)
            : SizedBox(
                width: boardSide,
                height: boardSide,
                child: BoardView(
                  board: _board!,
                  lastMoveFlats: _lastMove,
                  selectedFlat: _chon.selected?.flat,
                  targetFlats: _chon.targets,
                  onTapSquare: _tapSquare,
                  promoSquare: _chon.promoSquare,
                  promoOptions: _chon.promoOptions,
                  playerIsWhite: _whiteToMove,
                  onPickPromotion: _pickPromotion,
                  onDragStart: _beginDrag,
                  onDragEnd: _endDrag,
                  onDragCancel: _cancelDrag,
                ),
              );
        final panel = ListView(
          padding: const EdgeInsets.all(12),
          children: [
            Text(widget.title, style: const TextStyle(color: Colors.white70)),
            const SizedBox(height: 8),
            _controls(),
            _lineBar(),
            if (p != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '${p.done ? 'Xong' : 'Đang tìm'}: ${p.nodes} lượt ở gốc · ${p.nps} lượt/giây'
                  '${p.bestmove != null ? ' · nước tốt nhất ${p.bestmove}' : ''}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 6), child: LinearProgressIndicator()),
            if (widget.pt.loiGpu != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Không dùng được GPU, đang chạy bằng CPU: ${widget.pt.loiGpu}',
                    style: const TextStyle(color: Colors.orangeAccent, fontSize: 12)),
              ),
            if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: Colors.orangeAccent))),
            const SizedBox(height: 10),
            if (node != null) ...[
              _breadcrumb(),
              const SizedBox(height: 6),
              Text(
                'Nút: N ${node.n} · Q Trắng ${_sign(_whiteToMove ? node.q : -node.q)} · hoà ${(node.d * 100).toStringAsFixed(1)}% · '
                'còn ~${node.m.toStringAsFixed(0)} nửa nước${node.terminal ? ' · thế kết thúc' : ''} · ${_whiteToMove ? 'Trắng' : 'Đen'} đi',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              const SizedBox(height: 6),
              _children(node),
            ] else if (!_busy)
              Text(
                _boardReady && _chon.noMoves
                    ? 'Thế này không còn nước đi hợp lệ (ván đã kết thúc): không tìm được.'
                    : 'Chưa có cây cho thế này: chọn số lượt rồi bấm "Tìm mới".',
                style: const TextStyle(color: Colors.white54)),
          ],
        );
        // Quân đã bị ăn: chỗ trống cạnh bàn (màn hình rộng), ngay dưới bàn (màn hình dọc hẹp), hoặc đầu bảng bên phải (màn hình ngang).
        Widget captured() => FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topLeft,
              child: CapturedPanel(tally: _tally, advantage: _advantage),
            );
        if (wide) {
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.all(12), child: board),
            Expanded(
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), child: Align(alignment: Alignment.centerLeft, child: captured())),
                Expanded(child: panel),
              ]),
            ),
          ]);
        }
        final beside = c.maxWidth - boardSide - 24 >= CapturedPanel.widthFor(26) * 0.8;
        if (beside) {
          // Bàn lệch trái, quân bị ăn ở khoảng trống bên phải bàn.
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                board,
                const SizedBox(width: 10),
                Expanded(child: captured()),
              ]),
            ),
            Expanded(child: panel),
          ]);
        }
        return Column(children: [
          Padding(padding: const EdgeInsets.only(top: 12), child: Center(child: board)),
          Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: Align(alignment: Alignment.centerLeft, child: captured())),
          Expanded(child: panel),
        ]);
      }),
    );
  }

  Widget _controls() {
    final hasTree = _node != null;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButton<int>(
          value: _nodes,
          items: [for (final n in _choices) DropdownMenuItem(value: n, child: Text('$n lượt'))],
          onChanged: _busy ? null : (v) => setState(() => _nodes = v ?? _nodes),
        ),
        FilledButton(onPressed: _busy || _chon.noMoves ? null : () => _search(fresh: true), child: const Text('Tìm mới')),
        OutlinedButton(onPressed: _busy || !hasTree ? null : () => _search(fresh: false), child: Text('Tìm thêm $_nodes')),
        if (_busy) TextButton(onPressed: widget.pt.dung, child: const Text('Dừng')),
        OutlinedButton.icon(
          onPressed: _busy || _atGamePosition || (_path.isEmpty && _line.isEmpty) ? null : _undo,
          icon: const Icon(Icons.undo, size: 18),
          label: const Text('Lùi một nước'),
        ),
        FilterChip(
          label: const Text('Tự tìm sau mỗi nước tôi đi'),
          selected: _autoSearch,
          onSelected: (v) => setState(() => _autoSearch = v),
        ),
      ],
    );
  }

  /// Hướng dẫn đi thử, và đường các nước người xem đã đi thử (bấm một nước để quay lại thế ngay sau nó).
  Widget _lineBar() {
    if (_line.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Muốn thử một nước: chạm quân trên bàn rồi chạm ô đích (hoặc kéo quân). Nước đó thành thế mới; bấm "Tìm mới" để chạy MCTS ở thế đó.',
          style: TextStyle(color: Colors.white54, fontSize: 12),
        ),
      );
    }
    final chips = <Widget>[
      ActionChip(label: const Text('Thế của ván'), onPressed: _busy ? null : () => _setLine(0)),
    ];
    for (var i = 0; i < _line.length; i++) {
      chips.add(ActionChip(
        label: Text(_line[i]),
        backgroundColor: const Color(0x334FC3F7),
        onPressed: _busy || (i == _line.length - 1 && _path.isEmpty) ? null : () => _setLine(i + 1),
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Các nước bạn đã đi thử từ thế của ván:', style: TextStyle(color: Colors.white70, fontSize: 12)),
        const SizedBox(height: 4),
        Wrap(spacing: 4, runSpacing: 4, children: chips),
      ]),
    );
  }

  Widget _breadcrumb() {
    final chips = <Widget>[
      ActionChip(label: const Text('Gốc'), onPressed: _path.isEmpty ? null : () => _open(const [])),
    ];
    for (var i = 0; i < _path.length; i++) {
      chips.add(ActionChip(
        label: Text(_path[i]),
        onPressed: i == _path.length - 1 ? null : () => _open(_path.sublist(0, i + 1)),
      ));
    }
    return Wrap(spacing: 4, runSpacing: 4, children: chips);
  }

  static const _mono = TextStyle(fontFamily: 'monospace', fontSize: 14, color: Colors.white, height: 1.3);

  Widget _children(NutCay node) {
    final rec = _atGamePosition ? widget.record : null;
    final recN = <String, int>{};
    int? recTotal;
    if (rec != null) {
      for (final c in rec.candidates) {
        if (c.n != null) recN[c.move] = c.n!;
      }
      recTotal = rec.nodes ?? (recN.isEmpty ? null : recN.values.reduce((a, b) => a + b));
    }
    final sumN = node.children.fold<int>(0, (a, c) => a + c.n);
    final visited = node.children.where((c) => c.n > 0).toList();
    final unvisited = node.children.length - visited.length;
    String row(String mv, String n, String pct, String p, String q, String r) =>
        '${mv.padRight(7)}${n.padLeft(7)}${pct.padLeft(7)}${p.padLeft(8)}${q.padLeft(8)}${rec == null ? '' : r.padLeft(8)}';
    final white = _whiteToMove;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(row('Nước', 'N', '%N', 'P', 'Q Trắng', '%N ghi'), style: _mono.copyWith(color: Colors.white54)),
      ),
      for (final c in visited)
        InkWell(
          onTap: c.terminal ? null : () => _open([..._path, c.move]),
          child: Container(
            width: double.infinity,
            color: _atGamePosition && c.move == widget.nextPlayed ? const Color(0x33FFC107) : null,
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                row(
                  c.move,
                  '${c.n}',
                  sumN == 0 ? '' : (100 * c.n / sumN).toStringAsFixed(1),
                  c.p.toStringAsFixed(4),
                  _sign(white ? c.q : -c.q),
                  recTotal == null || recTotal == 0 || !recN.containsKey(c.move) ? '' : (100 * recN[c.move]! / recTotal).toStringAsFixed(1),
                ) + (c.terminal ? '  kết thúc' : ''),
                style: _mono,
              ),
            ),
          ),
        ),
      const SizedBox(height: 6),
      Text(
        '${unvisited > 0 ? '$unvisited nước chưa được thăm. ' : ''}Chạm một nước để đi xuống. Q theo phía Trắng; P = prior trong cây '
        '(không nhiễu); %N = phần lượt của nút này.'
        '${rec != null ? ' %N ghi = tỉ lệ lượt thăm trong dữ liệu huấn luyện ở cùng thế (có nhiễu, ${recTotal ?? '?'} lượt).' : ''}'
        '${widget.nextPlayed != null && _atGamePosition ? ' Dòng tô vàng = nước ván đã đi (${widget.nextPlayed}).' : ''}',
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
    ]);
  }
}
