import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart' show LogicalKeyboardKey, appFlavor;

import 'config/launch_config.dart';
import 'config/replay_library.dart';
import 'config/replay_loader.dart';
import 'data/generation_cache.dart';
import 'data/thien_tai.dart';
import 'domain/advantage.dart';
import 'domain/captured.dart';
import 'domain/game_controller.dart';
import 'engine/engine_service.dart';
import 'engine/uci_process_engine.dart';
import 'engine/native_ffi_engine.dart';
import 'platform/mobile_paths.dart';
import 'ui/android_home.dart';
import 'ui/board_view.dart';
import 'ui/captured_panel.dart';
import 'ui/desktop_home.dart';
import 'ui/game_picker.dart';
import 'ui/move_strip.dart';
import 'ui/kho_mang_screen.dart';
import 'ui/phan_tich_ctl.dart';
import 'ui/phan_tich_screen.dart';
import 'ui/search_panel.dart';

/// Chọn engine theo nền tảng: desktop spawn tiến trình UCI; Android nạp
/// libfairyzero.so qua dart:ffi ([NativeFfiEngine], M4) — chơi ngay trên máy.
EngineService _makeEngine(LaunchConfig config) {
  if (Platform.isAndroid) {
    // Xem lại ván chỉ cần luật cờ của engine (không mạng, không tìm kiếm).
    final viewOnly = config.replayPath != null || config.replayDir != null;
    return NativeFfiEngine(config, rulesOnly: viewOnly);
  }
  return UciProcessEngine(config);
}

/// FairyZero GUI — điểm vào.
///
/// M4: chơi với máy bằng chạm-chạm. Chạm quân mình → tô ô đích hợp lệ → chạm ô
/// đích → đi nước → máy đáp. (Kéo-thả M5, bảng phong cấp M6.)
void main(List<String> args) {
  final config = LaunchConfig.fromArgs(args);
  // ignore: avoid_print
  print(config.toString());
  // Máy tính: không kèm chế độ ở dòng lệnh (hoặc --tu-dau) = màn hình chính (chọn mạng, xem tự đấu, chơi với máy).
  // Các cờ cũ (--self-play, --replay, --replay-dir, --black / --white / --visits ... không kèm chế độ) vẫn mở thẳng bàn cờ.
  final tuDau = args.any((a) => a.split(RegExp(r'\s+')).contains('--tu-dau'));
  final home = !Platform.isAndroid && (args.every((a) => a.trim().isEmpty) || tuDau);
  // Android, bản `gui` (app FairyZero, vn.fairyzero.gui): màn hình chính như máy tính, engine trong app; bản `xem`: xem ván
  // dữ liệu huấn luyện.
  if (Platform.isAndroid && appFlavor == 'gui') {
    WidgetsFlutterBinding.ensureInitialized();
    MobilePaths.open().then(
      (p) => runApp(FairyZeroApp(config: config, mobilePaths: p)),
      onError: (Object e) => runApp(MaterialApp(home: Scaffold(body: Center(child: Text('$e'))))),
    );
    return;
  }
  runApp(FairyZeroApp(config: config, desktopHome: home, autoSelfPlay: tuDau));
}

class FairyZeroApp extends StatelessWidget {
  final LaunchConfig config;
  final bool desktopHome, autoSelfPlay;

  /// Android bản `gui`: màn hình chính với các đường dẫn của app.
  final MobilePaths? mobilePaths;
  const FairyZeroApp({super.key, required this.config, this.desktopHome = false, this.autoSelfPlay = false,
      this.mobilePaths});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'FairyZero',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      // Android: danh sách các đời dữ liệu huấn luyện trên máy, bấm một đời để xem ván (không chơi với máy).
      home: mobilePaths != null
          ? DesktopHome(paths: mobilePaths)
          : Platform.isAndroid
          ? AndroidHome(
              openViewer: (cacheDir, gen, {game}) {
                final preparer = GameFilePreparer(cacheDir);
                return BoardScreen(
                  config: LaunchConfig(enginePath: '', replayDir: cacheDir, replayGame: game),
                  prepareGame: (e) => preparer.ensure(e.id),
                  dataGen: gen,
                );
              },
            )
          : desktopHome
          ? DesktopHome(autoSelfPlay: autoSelfPlay)
          : BoardScreen(config: config),
    );
  }
}

class BoardScreen extends StatefulWidget {
  final LaunchConfig config;

  /// Tạo engine (mặc định theo nền tảng, [_makeEngine]); test truyền engine giả.
  final EngineService Function(LaunchConfig)? engineFactory;

  /// Xem lại nhiều ván: gọi trước khi mở nhật ký của một ván (Android: ghi nhật ký của ván đó khi cần).
  final void Function(ReplayEntry e)? prepareGame;

  /// Giao diện cho màn hình cảm ứng: thanh công cụ trên đầu (về, danh sách ván, tự chạy, bảng tìm kiếm), vuốt ngang
  /// trên bàn để lùi / tiến nước, bảng chọn ván và bảng tìm kiếm là ngăn kéo khi không đủ chỗ cạnh bàn.
  /// Null = tự nhận (Android).
  final bool? touchUi;

  /// Đời mạng đã sinh dữ liệu đang xem (Android): mạng mặc định cho prior thô / phân tích nếu đã tải về Kho mạng.
  final int? dataGen;

  /// Máy tính, mở từ màn hình chính: thanh công cụ trên đầu (về màn hình chính, tạm dừng / tiếp, ván mới, bảng tìm
  /// kiếm) với [title]; [onNewGame] = nút "Ván mới" (null = không có nút).
  final bool desktopBar;
  final String? title;
  final VoidCallback? onNewGame;

  /// Chơi tiếp một ván dở: các nước đã đi (từ thế xuất phát của [config]); bộ điều khiển nạp lại rồi ván đi tiếp.
  final List<String>? resumeMoves;

  /// Xem lại một ván chơi với máy chưa kết thúc: nút "Chơi tiếp" gọi hàm này (null = không có nút).
  final VoidCallback? onResume;

  /// Chơi với máy xong ván: nút "Phân tích ván" gọi hàm này với đường dẫn nhật ký của ván (mở lại ván ở chế độ xem lại + phân tích
  /// MCTS như app xem ván). Null = không có nút.
  final void Function(String logPath)? onAnalyze;

  /// Đời mạng dùng mặc định cho prior thô / phân tích (màn hình chính: mạng đang chọn); [dataGen] (đời của dữ liệu) ưu tiên hơn.
  final int? analysisNetGen;

  /// Xem lại: mở ván ở nước cuối (thay vì ở thế xuất phát), để lùi dần từ cuối ván vừa chơi.
  final bool startAtEnd;
  const BoardScreen({
    super.key,
    required this.config,
    this.engineFactory,
    this.prepareGame,
    this.touchUi,
    this.dataGen,
    this.desktopBar = false,
    this.title,
    this.onNewGame,
    this.resumeMoves,
    this.onResume,
    this.onAnalyze,
    this.analysisNetGen,
    this.startAtEnd = false,
  });

  @override
  State<BoardScreen> createState() => _BoardScreenState();
}

class _BoardScreenState extends State<BoardScreen> {
  late final GameController controller;

  /// Tự đấu / xem lại: hiện bảng tìm kiếm bên phải (phím L bật / tắt).
  bool _showSearch = true;

  /// Cột %N thứ hai của bảng tìm kiếm: luỹ thừa 1/T (1 = không hiện; 2 = T 0,5...). Rê chuột vào tiêu đề %N để chọn.
  double _pctExp = 1;

  /// Xem lại nhiều ván (--replay-dir): bảng các ván, ván đang mở, và bảng chọn ván bên trái (phím G bật / tắt).
  ReplayLibrary? _library;
  ReplayEntry? _current;
  bool _showPicker = true;
  final GlobalKey<GamePickerState> _pickerKey = GlobalKey<GamePickerState>();

  /// Chế độ xem lại (một ván: --replay, nhiều ván: --replay-dir).
  bool get _isReplay =>
      widget.config.replayPath != null || widget.config.replayDir != null;

  /// Bảng chọn ván chỉ hiện khi cửa sổ đủ rộng (bàn vuông + bảng này).
  static const _pickerWidth = 330.0;

  /// Bảng tìm kiếm chỉ hiện khi cửa sổ đủ rộng: phần rộng hơn chiều cao (bàn vuông) >= mức này.
  static const _minSearchWidth = 300.0;

  /// Màn hình dọc (cảm ứng): bàn rộng hết bề ngang; phần cao còn lại phía dưới bàn (sau thanh nước đi) từ mức này
  /// trở lên thì đặt bảng tìm kiếm ở đó thay vì ngăn kéo.
  static const _minSearchHeight = 170.0;

  /// Khu quân bị ăn cao chừng này; đặt dưới bảng tìm kiếm khi bảng còn nhiều chỗ, còn chỗ ít (màn hình dọc) thì đặt BÊN PHẢI bảng
  /// nếu đủ rộng ([_capturedBesideWidth]) để không lấy bớt chiều cao của bảng thống kê.
  static const _capturedHeight = 2 * (26 + 6) + 16.0;
  static const _capturedBesideWidth = 740.0;
  static const _maxSearchWidth = 520.0;

  /// Prior thô / phân tích bằng mạng của Kho mạng (chỉ khi xem lại ván trên Android).
  PhanTichCtl? _pt;

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid && _isReplay && widget.engineFactory == null) {
      _pt = PhanTichCtl(dataGen: widget.dataGen ?? widget.analysisNetGen)
        ..onNeedRefresh = _wantPrior
        ..init();
      _pt!.addListener(_onPt);
    }
    controller = GameController(
      engine: (widget.engineFactory ?? _makeEngine)(widget.config),
      humanIsWhite: widget.config.humanPlaysWhite,
      selfPlay: widget.config.selfPlay,
      replay: _isReplay,
      maxPlies: widget.config.selfPlay ? widget.config.maxPlies : 0,
      // Thế khởi đầu ngẫu nhiên (hoặc chơi tiếp ván dở): bàn trống tới khi engine báo thế thật, không vẽ thế chuẩn cũ.
      blankUntilLoaded: !_isReplay && widget.config.startFen != null,
    );
    _start();
  }

  Future<void> _start() async {
    final dir = widget.config.replayDir;
    if (dir != null) {
      try {
        final lib = ReplayLibrary.load(dir, prepare: widget.prepareGame);
        setState(() => _library = lib);
        final want = widget.config.replayGame;
        final first = lib.entries.firstWhere(
          (e) => e.id == want,
          orElse: () => lib.entries.first,
        );
        await _openEntry(first);
      } catch (e) {
        controller.status = 'Không đọc được thư mục xem lại $dir: $e';
        controller.notifyListeners();
      }
      return;
    }
    final path = widget.config.replayPath;
    if (path != null) {
      await _openFile(path);
      return;
    }
    await controller.init(resumeMoves: widget.resumeMoves ?? const []);
    final demo = widget.config.demoMove;
    if (demo != null) await controller.playHumanUci(demo);
  }

  /// Nạp một nhật ký ván vào bộ điều khiển (xem lại).
  Future<void> _openFile(String path) async {
    try {
      final g = readReplayFile(path);
      await controller.initReplay(
        g.moves,
        startFen: g.startFen,
        replaySearches: g.searches,
      );
      if (widget.startAtEnd) controller.goLive();
    } catch (e) {
      controller.status = 'Không đọc được biên bản $path: $e';
      controller.notifyListeners();
    }
  }

  /// Mở một ván trong bảng chọn.
  Future<void> _openEntry(ReplayEntry e) async {
    setState(() => _current = e);
    try {
      _library!.prepare?.call(e);
    } catch (err) {
      controller.status = 'Không dựng được nhật ký ván ${e.tag}: $err';
      controller.notifyListeners();
      return;
    }
    await _openFile(_library!.pathOf(e));
    // Ván của gói thế thiên tài: mở thẳng ở dấu hiệu đầu tiên của ván (cả ván vẫn xem được, các dấu hiệu còn lại có nút nhảy tới).
    final ms = e.marks;
    if (ms.isNotEmpty && mounted) controller.goToPly(ms.first.ply);
  }

  /// Dấu hiệu `!!` / `!` của ván đang mở (rỗng với ván thường).
  List<ThienTaiMark> get _marks => _current?.marks ?? const [];

  /// Dấu hiệu của thế đang hiện trên bàn (thế sau [GameController.shownPly] nửa nước), hoặc null.
  ThienTaiMark? get _markHere {
    final ply = controller.shownPly;
    for (final m in _marks) {
      if (m.ply == ply) return m;
    }
    return null;
  }

  /// Nhảy tới dấu hiệu kế tiếp ([dir] = 1) hoặc trước đó (-1) của ván; hết thì quay vòng.
  void _gotoMark(int dir) {
    final ms = _marks;
    if (ms.isEmpty) return;
    final ply = controller.shownPly;
    ThienTaiMark? pick;
    if (dir > 0) {
      for (final m in ms) {
        if (m.ply > ply) {
          pick = m;
          break;
        }
      }
      pick ??= ms.first;
    } else {
      for (final m in ms.reversed) {
        if (m.ply < ply) {
          pick = m;
          break;
        }
      }
      pick ??= ms.last;
    }
    controller.goToPly(pick.ply);
  }

  static const _markBarHeight = 80.0;

  /// Thanh dấu hiệu của ván thế thiên tài (trên thanh nước đi): nút nhảy tới dấu hiệu trước / sau, và khi bàn đang ở thế có dấu hiệu
  /// thì nói rõ nước nào được gắn `!!` / `!` (bàn tô nước đó màu xanh dương, bên cạnh màu của nước vừa đi). Null với ván thường.
  Widget? _markBar() {
    final ms = _marks;
    if (ms.isEmpty) return null;
    final here = _markHere;
    final idx = here == null ? -1 : ms.indexOf(here);
    final hai = ms.where((m) => m.brilliant).length;
    final head = here == null
        ? 'Ván có ${ms.length} thế được đánh dấu ($hai !!, ${ms.length - hai} !) · bấm ⏭ để tới thế đó (phím M)'
        : '${here.nhan}  dấu hiệu ${idx + 1}/${ms.length} · thế sau nửa nước ${here.ply} · '
              '${controller.shownBoard.whiteToMove ? 'Trắng' : 'Đen'} đi · hơn nước đối thủ '
              '${here.dq != null ? 'ΔQ ${here.dq!.toStringAsFixed(2)}' : '${here.g.toStringAsFixed(0)} Elo'}';
    final String? detail;
    if (here == null) {
      detail = null;
    } else if (here.brilliant) {
      detail =
          'Nước thiên tài: ${here.a8k} — tìm sâu chọn ${here.a8k} (khi tìm nông được ${here.n200A8k} lượt'
          '${here.tiNong == null ? '' : ', ${(here.tiNong! * 100).toStringAsFixed(0)}% lượt nông'}, '
          'prior thô ${(here.pA8k * 100).toStringAsFixed(1)}%), tìm nông chọn ${here.a200}, prior thô chọn ${here.a1}'
          '${here.dqNong == null ? '' : ' · tìm nông còn mù: Q sâu hơn Q nông của ${here.a200} ${here.dqNong!.toStringAsFixed(2)}'}';
    } else {
      detail =
          'Nước hay: ${here.a8k} — tìm sâu chọn ${here.a8k}, prior thô chọn ${here.a1} '
          '(prior thô của ${here.a8k}: ${(here.pA8k * 100).toStringAsFixed(1)}%), '
          '${here.a200 == here.a8k ? 'tìm nông cũng chọn ${here.a8k}' : 'tìm nông chọn ${here.a200}'}'
          '${here.tiNong == null ? '' : ' (${here.a8k} có ${(here.tiNong! * 100).toStringAsFixed(0)}% lượt nông)'}';
    }
    final color = here == null
        ? Colors.white70
        : (here.brilliant ? const Color(0xFFFFD54F) : const Color(0xFF4DD0E1));
    return Container(
      height: _markBarHeight,
      color: const Color(0xFF2B2A27),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Dấu hiệu trước',
            icon: const Icon(Icons.skip_previous),
            onPressed: () => _gotoMark(-1),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(head, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontSize: 13, fontWeight: here == null ? FontWeight.normal : FontWeight.bold)),
                if (detail != null)
                  Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dấu hiệu sau (M)',
            icon: const Icon(Icons.skip_next),
            onPressed: () => _gotoMark(1),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _pt?.removeListener(_onPt);
    _pt?.dispose();
    controller.dispose();
    super.dispose();
  }

  void _onPt() {
    if (mounted) setState(() {});
  }

  /// Bộ luật của engine xem ván (ván đời luật cũ dùng thư viện luật cũ): engine phân tích phải dùng cùng bộ luật.
  int get _ruleSet {
    final Object e = controller.engine;
    return e is NativeFfiEngine ? e.ruleSet : 0;
  }

  /// Khoá của thế mà bảng tìm kiếm đang nói tới: thế TRƯỚC nước thứ [shownPly] (nơi lần tìm của nước đó chạy).
  String? get _priorKey {
    final ply = controller.shownPly;
    if (ply == 0 || controller.fens.isEmpty) return null;
    return '${_current?.id ?? ''}|${ply - 1}';
  }

  void _wantPrior() {
    final pt = _pt, key = _priorKey;
    if (pt == null || key == null || !pt.priorOn) return;
    final ply = controller.shownPly;
    pt.want(key, controller.fens.first, controller.moves.sublist(0, ply - 1), _ruleSet);
  }

  void _openKho() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const KhoMangScreen()));
    _pt?.refreshNets();
  }

  /// Màn phân tích ở thế ĐANG HIỆN trên bàn (sau [shownPly] nửa nước); so với lần tìm của nước ván đi tiếp từ thế này.
  void _openAnalysis() {
    final ctl = _pt;
    if (ctl == null) return;
    final eng = ctl.engineFor(_ruleSet);
    if (eng == null) {
      _openKho();
      return;
    }
    final ply = controller.shownPly;
    final moves = controller.moves.sublist(0, ply);
    final cur = _current;
    final side = controller.shownBoard.whiteToMove ? 'Trắng' : 'Đen';
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PhanTichScreen(
        pt: eng,
        startFen: controller.fens.first,
        moves: moves,
        title: '${cur == null ? 'Ván' : 'Ván ${cur.tag}'} · thế sau nửa nước $ply · $side đi',
        record: controller.searches[ply],
        nextPlayed: ply < controller.moves.length ? controller.moves[ply] : null,
      ),
    ));
  }

  /// Nút chọn mạng trên thanh công cụ: các mạng đã tải + mở Kho mạng.
  Widget _netButton({bool compact = false}) {
    final ctl = _pt!;
    return PopupMenuButton<int>(
      tooltip: 'Mạng dùng cho prior thô và phân tích'
          '${compact && ctl.netGen != null ? ' (đang dùng gen${ctl.netGen}${ctl.dangDung == null ? '' : ' · ${ctl.dangDung}'})' : ''}',
      onSelected: (g) => g < 0 ? _openKho() : ctl.chooseNet(g),
      itemBuilder: (_) => [
        for (final m in ctl.nets)
          CheckedPopupMenuItem<int>(
            value: m.gen,
            checked: m.gen == ctl.netGen,
            child: Text('gen${m.gen}${m.gen == widget.dataGen ? '  (đời của dữ liệu)' : ''}'),
          ),
        const PopupMenuItem<int>(value: -1, child: Text('Kho mạng…')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: compact
            ? const Icon(Icons.memory, size: 22, color: Colors.white70)
            : Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.memory, size: 18, color: Colors.white70),
          const SizedBox(width: 2),
          Text(ctl.netGen == null ? 'chưa có mạng' : 'gen${ctl.netGen}${ctl.dangDung == null ? '' : ' · ${ctl.dangDung}'}',
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ]),
      ),
    );
  }

  String _resultText(GameResult r) {
    switch (r) {
      case GameResult.white:
        return 'Trắng thắng';
      case GameResult.black:
        return 'Đen thắng';
      case GameResult.draw:
        return 'Hòa';
      case GameResult.undecided:
        return '';
    }
  }

  /// Tự đấu: dòng trạng thái trên cùng (số nước, bên đang nghĩ, tạm dừng).
  String _selfPlayLine() {
    final c = controller;
    final ply = c.moves.length;
    final moveNo = ply ~/ 2 + 1;
    if (_isReplay) {
      final (w, b) = c.shownBoard.pieceCounts();
      final cur = _current;
      final game = cur == null ? '' : ' ${cur.tag}';
      final end = c.end;
      final fin = end == null
          ? ''
          : ' · kết cục: ${_resultText(end.result)}, ${end.reasonText}';
      return 'Xem lại ván$game: nửa nước ${c.shownPly}/$ply · quân T$w + Đ$b · '
          '${c.autoPlaying ? "đang tự chạy (Space = dừng)" : "Space = tự chạy"}$fin';
    }
    final side = c.board.whiteToMove ? 'Trắng' : 'Đen';
    if (c.gameOver) return 'Hết ván sau $ply nửa nước';
    if (c.inReview) {
      return 'Đang xem lại: sau nửa nước ${c.shownPly}/$ply · ván vẫn tiếp tục '
          '(End = về nước mới nhất, Space = tạm dừng)';
    }
    if (c.paused && !c.engineThinking) {
      return 'Nước $moveNo · $side · tạm dừng (Space để tiếp)';
    }
    if (c.paused) {
      return 'Nước $moveNo · $side đang nghĩ… (sẽ dừng sau nước này)';
    }
    return 'Nước $moveNo · $side đang nghĩ… (${widget.config.thinkSummary})';
  }

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<GamePickerState> _drawerPickerKey =
      GlobalKey<GamePickerState>();
  static const _toolbarHeight = 48.0;
  static const _stripHeight = 34.0; // chiều cao thanh nước đi (MoveStrip)

  /// Vuốt ngang trên bàn: sang trái = tiến một nước, sang phải = lùi một nước (màn hình cảm ứng).
  Widget _swipe(bool on, Widget child) {
    if (!on) return child;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -250) {
          controller.stepForward();
        } else if (v > 250) {
          controller.stepBack();
        }
      },
      child: child,
    );
  }

  // Quân bị ăn tới thế đang hiện: tính lại chỉ khi đổi thế / đổi ván (so FEN từng nửa nước, rẻ nhưng không cần làm mỗi khung hình).
  CapturedTally _tally = CapturedTally.empty;
  int _tallyPly = -1;
  String? _tallyFen, _tallyFirst;

  /// Lợi thế ước lượng (vật chất; vật chất + chiếu) của thế đang hiện, tính từ FEN của nó.
  Advantage? _advantageNow() {
    final n = controller.shownPly, fens = controller.fens;
    return n < fens.length ? Advantage.fromFen(fens[n]) : null;
  }

  CapturedTally _capturedTally() {
    final n = controller.shownPly, fens = controller.fens;
    final shown = n < fens.length ? fens[n] : null;
    final first = fens.isEmpty ? null : fens.first;
    if (n != _tallyPly || shown != _tallyFen || first != _tallyFirst) {
      _tally = CapturedTally.fromFens(fens, upTo: n);
      _tallyPly = n;
      _tallyFen = shown;
      _tallyFirst = first;
    }
    return _tally;
  }

  /// Bảng tìm kiếm cùng quân đã bị ăn của hai bên. [sideBySide]: quân bị ăn ở góc dưới bên phải, cạnh bảng (bảng giữ nguyên
  /// chiều cao); không thì nằm dưới bảng.
  Widget _searchArea({bool sideBySide = false}) {
    final captured = Padding(
      padding: const EdgeInsets.only(right: 6, bottom: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: CapturedPanel(tally: _capturedTally(), flipped: !widget.config.humanPlaysWhite, advantage: _advantageNow()),
      ),
    );
    if (sideBySide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _searchPanel()),
          Align(alignment: Alignment.bottomRight, child: captured),
        ],
      );
    }
    return Column(
      children: [
        Expanded(child: _searchPanel()),
        Align(alignment: Alignment.centerRight, child: captured),
      ],
    );
  }

  Widget _searchPanel() {
    final ply = controller.shownPly;
    final pt = _pt;
    if (pt != null && pt.priorOn) {
      // Sau khung hình này: bảng đang nói tới thế nào thì xin prior thô của thế đó (nếu chưa có).
      WidgetsBinding.instance.addPostFrameCallback((_) => _wantPrior());
    }
    return SearchPanel(
      rawPrior: pt != null && pt.priorOn ? pt.rawFor(_priorKey) : null,
      rawHeader: pt == null || ply == 0 ? null : _priorRow(pt),
      exponent: _pctExp,
      onExponentChanged: (e) => setState(() => _pctExp = e),
      record: controller.shownSearch,
      ply: ply,
      played: ply == 0 ? null : controller.moves[ply - 1],
      whiteMoved: ply == 0 || controller.whiteMovedAt(ply - 1),
      compact: widget.touchUi ?? Platform.isAndroid,
    );
  }

  /// Dòng bật / tắt prior thô ở đầu bảng tìm kiếm.
  Widget _priorRow(PhanTichCtl pt) {
    final net = pt.netGen;
    final String note;
    if (net == null) {
      note = 'chưa có mạng: mở Kho mạng để tải';
    } else if (pt.priorBusy) {
      note = 'đang tính bằng gen$net…';
    } else if (pt.priorError != null) {
      note = 'lỗi: ${pt.priorError}';
    } else {
      note = pt.priorOn ? 'cột Pnet = prior thô của gen$net' : 'bật để tính bằng gen$net';
    }
    return Row(children: [
      SizedBox(
        height: 28,
        child: FilterChip(
          label: const Text('Prior thô', style: TextStyle(fontSize: 12)),
          selected: pt.priorOn,
          visualDensity: VisualDensity.compact,
          onSelected: net == null ? (_) => _openKho() : (_) => pt.togglePrior(),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(note, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: pt.priorError != null ? Colors.orangeAccent : Colors.white54, fontSize: 11)),
      ),
    ]);
  }

  Widget _picker(ReplayLibrary lib, {Key? key, VoidCallback? afterSelect}) =>
      GamePicker(
        key: key,
        library: lib,
        selectedId: _current?.id,
        onSelect: (e) {
          _openEntry(e);
          afterSelect?.call();
        },
      );

  /// Thanh công cụ của màn hình cảm ứng: về danh sách đời, mở danh sách ván / bảng tìm kiếm (khi không đủ chỗ
  /// cạnh bàn), tự chạy.
  Widget _toolbar(ReplayLibrary? lib, bool pickerInline, bool searchInline) {
    final cur = _current;
    final title = cur == null
        ? 'Xem ván'
        : 'Ván ${cur.tag} · ${cur.resultText} · ${cur.plies} nửa nước';
    return Container(
      height: _toolbarHeight,
      color: const Color(0xFF262421),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Về danh sách đời dữ liệu',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          if (lib != null && !pickerInline)
            TextButton.icon(
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
              icon: const Icon(Icons.view_list),
              label: const Text('Ván'),
            ),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ),
          if (_pt != null) ...[
            _netButton(),
            IconButton(
              tooltip: 'Phân tích thế đang xem (MCTS + cây tìm kiếm)',
              icon: const Icon(Icons.account_tree_outlined),
              onPressed: _openAnalysis,
            ),
          ],
          IconButton(
            tooltip: controller.autoPlaying
                ? 'Dừng tự chạy'
                : 'Tự chạy (1 giây / nước)',
            icon: Icon(controller.autoPlaying ? Icons.pause : Icons.play_arrow),
            onPressed: controller.toggleAutoPlay,
          ),
          if (!searchInline)
            IconButton(
              tooltip: 'Bảng tìm kiếm của nước đang xem',
              icon: const Icon(Icons.analytics_outlined),
              onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            ),
        ],
      ),
    );
  }

  /// Thanh công cụ của màn chơi mở từ màn hình chính. [compact] (điện thoại): nút chỉ có biểu tượng, và dòng trạng thái
  /// (bên đang nghĩ, số nước) nằm dưới tiêu đề thay vì đè lên mép trên của bàn cờ (bàn rộng hết bề ngang).
  Widget _desktopToolbar(bool selfPlay, {bool compact = false}) {
    final c = controller;
    final live = selfPlay && !_isReplay;
    final status = !compact
        ? null
        : selfPlay && !c.gameOver && !(_isReplay && c.inReview)
        ? _selfPlayLine()
        : (c.engineThinking ? 'Máy đang nghĩ…' : null);
    final titleStyle = TextStyle(color: Colors.white70, fontSize: compact ? 13 : 14);
    return Container(
      height: _toolbarHeight,
      color: const Color(0xFF262421),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Về màn hình chính',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: status == null
                ? Text(widget.title ?? 'FairyZero', maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle)
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.title ?? 'FairyZero', maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white54, fontSize: 11)),
                      Text(status, maxLines: 1, overflow: TextOverflow.ellipsis, style: titleStyle),
                    ],
                  ),
          ),
          if (live && !c.gameOver)
            compact
                ? IconButton(
                    tooltip: c.paused ? 'Tiếp tục' : 'Tạm dừng',
                    icon: Icon(c.paused ? Icons.play_arrow : Icons.pause),
                    onPressed: c.togglePause,
                  )
                : TextButton.icon(
                    onPressed: c.togglePause,
                    icon: Icon(c.paused ? Icons.play_arrow : Icons.pause),
                    label: Text(c.paused ? 'Tiếp tục (Space)' : 'Tạm dừng (Space)'),
                  ),
          if (_isReplay)
            IconButton(
              tooltip: c.autoPlaying ? 'Dừng tự chạy (Space)' : 'Tự chạy 1 giây / nước (Space)',
              icon: Icon(c.autoPlaying ? Icons.pause : Icons.play_arrow),
              onPressed: c.toggleAutoPlay,
            ),
          if (_pt != null) ...[
            _netButton(compact: compact),
            IconButton(
              tooltip: 'Phân tích thế đang xem (MCTS + cây tìm kiếm)',
              icon: const Icon(Icons.account_tree_outlined),
              onPressed: _openAnalysis,
            ),
          ],
          if (!_isReplay && !selfPlay && c.gameOver && widget.onAnalyze != null && _logPath != null)
            compact
                ? IconButton(
                    tooltip: 'Phân tích ván này (MCTS + cây tìm kiếm, cả nước của bạn và của máy)',
                    icon: const Icon(Icons.account_tree_outlined),
                    onPressed: () => widget.onAnalyze!(_logPath!),
                  )
                : TextButton.icon(
                    onPressed: () => widget.onAnalyze!(_logPath!),
                    icon: const Icon(Icons.account_tree_outlined),
                    label: const Text('Phân tích ván'),
                  ),
          if (widget.onResume != null && _isReplay && c.end != null && !c.gameOver)
            compact
                ? IconButton(tooltip: 'Chơi tiếp ván này', icon: const Icon(Icons.play_circle_outline), onPressed: widget.onResume)
                : TextButton.icon(
                    onPressed: widget.onResume,
                    icon: const Icon(Icons.play_circle_outline),
                    label: const Text('Chơi tiếp'),
                  ),
          if (widget.onNewGame != null)
            compact
                ? IconButton(tooltip: 'Ván mới', icon: const Icon(Icons.restart_alt), onPressed: widget.onNewGame)
                : TextButton.icon(
                    onPressed: widget.onNewGame,
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Ván mới'),
                  ),
          if (selfPlay && !compact)
            IconButton(
              tooltip: _showSearch ? 'Ẩn bảng tìm kiếm (L)' : 'Hiện bảng tìm kiếm (L)',
              icon: Icon(_showSearch ? Icons.analytics : Icons.analytics_outlined),
              onPressed: () => setState(() => _showSearch = !_showSearch),
            ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  /// Tệp nhật ký của ván đang chơi (engine ghi từng nước); null nếu engine không ghi / chưa có nước nào.
  String? get _logPath {
    final Object e = controller.engine;
    return e is GameLogPath ? e.logPath : null;
  }

  void _back10() => controller.goToPly(controller.shownPly - 10);
  void _forward10() => controller.goToPly(controller.shownPly + 10);

  @override
  Widget build(BuildContext context) {
    final flipped = !widget.config.humanPlaysWhite;
    final replay = _isReplay;
    final selfPlay =
        widget.config.selfPlay ||
        replay; // giao diện xem lại nước đi dùng chung
    final touch = widget.touchUi ?? Platform.isAndroid;
    final bar = widget.desktopBar && !touch;
    // Điện thoại, màn chơi mở từ màn hình chính (app FairyZero): thanh công cụ gọn của màn hình chính, trạng thái nằm trong đó.
    final mobileBar = widget.desktopBar && touch;
    final drawerWidth = (MediaQuery.of(context).size.width * 0.9)
        .clamp(0.0, 380.0)
        .toDouble();
    final lib0 = _library;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: const Color(0xFF302E2B),
      drawer: touch && lib0 != null
          ? Drawer(
              width: drawerWidth,
              backgroundColor: const Color(0xFF262421),
              child: SafeArea(
                child: _picker(
                  lib0,
                  key: _drawerPickerKey,
                  afterSelect: () => _scaffoldKey.currentState?.closeDrawer(),
                ),
              ),
            )
          : null,
      endDrawer: touch && selfPlay
          ? Drawer(
              width: drawerWidth,
              backgroundColor: const Color(0xFF262421),
              child: SafeArea(
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) => _searchArea(),
                ),
              ),
            )
          : null,
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.space):
              controller.togglePause,
          // Tự đấu (và chơi với máy trên máy tính): xem lại các nước đã đi trong khi ván vẫn tiếp tục.
          if (selfPlay || bar) ...{
            const SingleActivator(LogicalKeyboardKey.arrowLeft):
                controller.stepBack,
            const SingleActivator(LogicalKeyboardKey.arrowRight):
                controller.stepForward,
            const SingleActivator(LogicalKeyboardKey.arrowUp):
                controller.stepBack,
            const SingleActivator(LogicalKeyboardKey.arrowDown):
                controller.stepForward,
            const SingleActivator(LogicalKeyboardKey.home): controller.goStart,
            const SingleActivator(LogicalKeyboardKey.end): controller.goLive,
            const SingleActivator(LogicalKeyboardKey.pageUp): _back10,
            const SingleActivator(LogicalKeyboardKey.pageDown): _forward10,
            const SingleActivator(LogicalKeyboardKey.keyL): () =>
                setState(() => _showSearch = !_showSearch),
            if (_library != null) ...{
              const SingleActivator(LogicalKeyboardKey.bracketLeft): () =>
                  _pickerKey.currentState?.selectRelative(-1),
              const SingleActivator(LogicalKeyboardKey.bracketRight): () =>
                  _pickerKey.currentState?.selectRelative(1),
              const SingleActivator(LogicalKeyboardKey.keyG): () =>
                  setState(() => _showPicker = !_showPicker),
              const SingleActivator(LogicalKeyboardKey.keyM): () => _gotoMark(1),
              const SingleActivator(LogicalKeyboardKey.keyM, shift: true): () => _gotoMark(-1),
            },
          },
        },
        child: Focus(
          autofocus: true,
          child: ListenableBuilder(
            listenable: controller,
            builder: (context, _) {
              final stack = Stack(
                children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      // Tự đấu: lăn chuột trên bàn = lùi / tiến từng nước.
                      child: Listener(
                        onPointerSignal: selfPlay
                            ? (e) {
                                if (e is PointerScrollEvent &&
                                    e.scrollDelta.dy != 0) {
                                  e.scrollDelta.dy > 0
                                      ? controller.stepForward()
                                      : controller.stepBack();
                                }
                              }
                            : null,
                        child: _swipe(
                          touch && selfPlay,
                          AspectRatio(
                            aspectRatio: 1,
                            child: BoardView(
                              board: controller.shownBoard,
                              flipped: flipped,
                              selectedFlat: controller.selected?.flat,
                              targetFlats: controller.targets,
                              // Mọi thế (kể cả thế có dấu hiệu) tô nước vừa đi của ván; thế có dấu hiệu tô THÊM nước thiên tài / nước hay bằng màu khác.
                              lastMoveFlats: controller.shownLastMoveFlats,
                              suggestFlats: _markHere?.a8kFlats ?? const {},
                              onTapSquare: controller.onTapSquare,
                              promoSquare: controller.promoSquare,
                              promoOptions: controller.promoOptions,
                              playerIsWhite: widget.config.humanPlaysWhite,
                              onPickPromotion: controller.choosePromotion,
                              onDragStart: replay ? null : controller.beginDrag,
                              onDragEnd: replay ? null : controller.endDrag,
                              onDragCancel: replay
                                  ? null
                                  : controller.cancelDrag,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (controller.engineThinking && !selfPlay && !mobileBar)
                    const Positioned(
                      top: 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Text(
                          'Máy đang nghĩ…',
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ),
                    ),
                  if (selfPlay &&
                      !mobileBar &&
                      (replay
                          ? !(controller.gameOver && !controller.inReview)
                          : !controller.gameOver))
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Text(
                          _selfPlayLine(),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  if (controller.gameOver && !(replay && controller.inReview))
                    Positioned(
                      top: 10,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            controller.plyCutoff
                                ? 'Hòa (đủ ${controller.maxPlies} nửa nước, như self-play)'
                                : (controller.end != null
                                      ? '${_resultText(controller.result)} · ${controller.end!.reasonText} · '
                                            'còn ${controller.end!.pieces} quân · ${controller.moves.length} nửa nước'
                                      : '${_resultText(controller.result)} · ${controller.moves.length} nửa nước'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (controller.status != null)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 8,
                      child: Center(
                        child: Text(
                          controller.status!,
                          style: const TextStyle(
                            color: Colors.orangeAccent,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                ],
              );
              final moveStrip = MoveStrip(
                moves: controller.moves,
                shownPly: controller.shownPly,
                live: !controller.inReview,
                checks: controller.checksGiven,
                marks: _marks.isEmpty ? null : {for (final m in _marks) m.ply: m.nhan},
                onSelect: controller.goToPly,
                onFirst: controller.goStart,
                onPrev: controller.stepBack,
                onNext: controller.stepForward,
                onLast: controller.goLive,
              );
              // Ván của gói thế thiên tài: thanh dấu hiệu nằm ngay trên thanh nước đi.
              final markBar = _markBar();
              final strip = markBar == null
                  ? moveStrip
                  : Column(mainAxisSize: MainAxisSize.min, children: [markBar, moveStrip]);
              final stripH = _stripHeight + (markBar == null ? 0.0 : _markBarHeight);
              if (!selfPlay) {
                // Chơi với máy: trên máy tính (mở từ màn hình chính) thêm thanh công cụ và thanh nước đi (bấm một nước để
                // xem lại thế đó; End = về thế hiện tại để đi tiếp).
                if (mobileBar) {
                  return SafeArea(
                    child: Column(
                      children: [
                        _desktopToolbar(false, compact: true),
                        Expanded(child: Center(child: stack)),
                        strip,
                      ],
                    ),
                  );
                }
                if (!bar) return stack;
                return Column(
                  children: [
                    _desktopToolbar(false),
                    Expanded(child: stack),
                    strip,
                  ],
                );
              }
              // Xem lại / tự đấu: bàn vuông chiếm hết chiều cao còn lại (trừ thanh nước đi và, trên cảm ứng, thanh công
              // cụ); phần rộng thừa là chỗ cho bảng chọn ván (trái) và bảng tìm kiếm (phải). Không đủ chỗ thì hai bảng
              // thành ngăn kéo (cảm ứng) hoặc ẩn (máy tính, phím G / L bật tắt).
              return LayoutBuilder(
                builder: (context, box) {
                  final lib = _library;
                  final tb = (touch || bar) ? _toolbarHeight : 0.0;
                  final boardSide = (box.maxHeight - tb - stripH)
                      .clamp(0.0, box.maxWidth)
                      .toDouble();
                  final spare = box.maxWidth - boardSide;
                  final pickerInline =
                      lib != null &&
                      _showPicker &&
                      spare - _minSearchWidth >= _pickerWidth;
                  final searchW = (spare - (pickerInline ? _pickerWidth : 0.0))
                      .clamp(0.0, _maxSearchWidth)
                      .toDouble();
                  final searchBeside =
                      _showSearch && searchW >= _minSearchWidth;
                  // Màn hình dọc: bàn vuông rộng hết bề ngang, bảng tìm kiếm ở khoảng trống phía dưới bàn.
                  final capturedBeside = box.maxWidth >= _capturedBesideWidth;
                  final searchBelow =
                      touch &&
                      !searchBeside &&
                      _showSearch &&
                      box.maxHeight - tb - stripH - box.maxWidth >=
                          _minSearchHeight + (capturedBeside ? 0 : _capturedHeight);
                  final searchInline = searchBeside || searchBelow;
                  final boardArea = searchBeside
                      ? Row(
                          children: [
                            Expanded(child: stack),
                            SizedBox(width: searchW, child: _searchArea()),
                          ],
                        )
                      : stack;
                  final main = searchBelow
                      ? Column(
                          children: [
                            SizedBox(height: box.maxWidth, child: stack),
                            strip,
                            Expanded(child: _searchArea(sideBySide: capturedBeside)),
                          ],
                        )
                      : Column(children: [Expanded(child: boardArea), strip]);
                  final body = pickerInline
                      ? Row(
                          children: [
                            SizedBox(
                              width: _pickerWidth,
                              child: ExcludeFocus(
                                child: _picker(lib, key: _pickerKey),
                              ),
                            ),
                            Expanded(child: main),
                          ],
                        )
                      : main;
                  if (bar) {
                    return Column(
                      children: [
                        _desktopToolbar(true),
                        Expanded(child: body),
                      ],
                    );
                  }
                  if (!touch) return body;
                  return SafeArea(
                    child: Column(
                      children: [
                        mobileBar
                            ? _desktopToolbar(true, compact: true)
                            : _toolbar(lib, pickerInline, searchInline),
                        Expanded(child: body),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}
