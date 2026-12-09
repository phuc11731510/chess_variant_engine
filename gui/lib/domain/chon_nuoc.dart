import 'board_state.dart';
import 'uci_move.dart';

/// Chọn nước bằng tay trên một thế cờ cho một bên bất kỳ (bên đang tới lượt): chạm-chạm, kéo-thả, bảng phong cấp.
///
/// Cùng cách hoạt động với phần chọn nước của [GameController] (người chơi với máy), nhưng không gắn với một ván: dùng cho
/// màn Phân tích, nơi người xem đi thử một nước bất kỳ rồi chạy lại MCTS ở thế sau nước đó. Mỗi hàm trả về nước đi UCI khi
/// nước đã hoàn tất, ngược lại null (mới chọn quân, đang chờ chọn quân phong, hoặc bỏ chọn).
class ChonNuoc {
  BoardState? board;
  List<UciMove> _legal = const [];
  Sq? selected;
  Set<int> targets = {};
  List<UciMove> _promoCands = [];

  /// Đặt thế mới (bàn + danh sách nước hợp lệ dạng UCI); bỏ mọi lựa chọn đang dở.
  void reset(BoardState b, List<String> legalUci) {
    board = b;
    _legal = legalUci.map(UciMove.tryParse).whereType<UciMove>().toList();
    clear();
  }

  /// Bỏ chọn quân và bảng phong cấp (giữ thế).
  void clear() {
    selected = null;
    targets = {};
    _promoCands = [];
  }

  /// Thế hiện tại không còn nước hợp lệ nào (hết ván: chiếu hết / hết nước).
  bool get noMoves => board != null && _legal.isEmpty;

  /// Ô đích phong cấp (flat) khi đang chờ chọn quân; null nếu không.
  int? get promoSquare => _promoCands.isEmpty ? null : _promoCands.first.to.flat;

  /// Các ký tự quân được phép phong (mạnh đến yếu), kèm chính quân đang đi nếu có nước đứng lại không phong (hàng 8, tầng tuỳ chọn).
  List<String> get promoOptions {
    final stay = _stayLetter;
    return [..._orderPromos(_promoCands.map((m) => m.promo ?? '').toList()), ?stay];
  }

  String? get _stayLetter {
    if (!_promoCands.any((m) => m.promo == null)) return null;
    final from = _promoCands.first.from;
    return board?.at(from.rank, from.file)?.type;
  }

  static const _promoOrder = ['q', 'r', 'm', 'v', 'c', 'g', 'y', 'n', 'b'];

  static List<String> _orderPromos(List<String> letters) {
    final ls = letters.where((s) => s.isNotEmpty).toSet().toList();
    ls.sort((a, b) {
      var ia = _promoOrder.indexOf(a), ib = _promoOrder.indexOf(b);
      if (ia < 0) ia = 99;
      if (ib < 0) ib = 99;
      return ia.compareTo(ib);
    });
    return ls;
  }

  void _select(Sq sq) {
    final b = board;
    final piece = b?.at(sq.rank, sq.file);
    if (b == null || piece == null || piece.isWhite != b.whiteToMove) {
      clear();
      return;
    }
    final t = <int>{for (final m in _legal) if (m.from == sq) m.to.flat};
    if (t.isEmpty) {
      clear();
    } else {
      selected = sq;
      targets = t;
    }
  }

  /// Hoàn tất nước từ ô đang chọn tới [to]: một nước thì trả luôn, nhiều nước (phong cấp) thì hiện bảng chọn quân.
  String? _finish(Sq to) {
    final from = selected;
    if (from == null || !targets.contains(to.flat)) return null;
    final cands = _legal.where((m) => m.from == from && m.to == to).toList();
    clear();
    if (cands.length > 1) {
      _promoCands = cands;
      return null;
    }
    return cands.length == 1 ? cands.first.uci : null;
  }

  /// Chạm ô (r = hàng 0..9, f = cột 0..9).
  String? tap(int r, int f) {
    final b = board;
    if (b == null || _promoCands.isNotEmpty) return null;
    final sq = Sq(f, r);
    if (selected == null) {
      _select(sq);
      return null;
    }
    if (targets.contains(sq.flat)) return _finish(sq);
    final p = b.at(r, f);
    if (p != null && p.isWhite == b.whiteToMove) {
      _select(sq);
    } else {
      clear();
    }
    return null;
  }

  /// Nhấc quân ở (r,f) để kéo; true nếu nhấc được (quân của bên đang đi và có nước hợp lệ).
  bool beginDrag(int r, int f) {
    if (board == null || _promoCands.isNotEmpty) return false;
    _select(Sq(f, r));
    return selected == Sq(f, r);
  }

  /// Thả quân vào (r,f): hợp lệ thì đi (hoặc hiện bảng phong cấp), sai thì bỏ chọn.
  String? endDrag(int r, int f) {
    if (selected == null) return null;
    final uci = _finish(Sq(f, r));
    if (uci == null && _promoCands.isEmpty) clear();
    return uci;
  }

  /// Chọn quân phong cấp (letter rỗng = huỷ; chữ của chính quân đang đi = đi không phong).
  String? choosePromotion(String letter) {
    if (_promoCands.isEmpty) return null;
    final stay = letter == _stayLetter;
    final match = letter.isEmpty ? <UciMove>[] : _promoCands.where((m) => stay ? m.promo == null : m.promo == letter).toList();
    _promoCands = [];
    return match.isEmpty ? null : match.first.uci;
  }
}
