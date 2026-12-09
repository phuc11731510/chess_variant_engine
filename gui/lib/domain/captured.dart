/// Quân đã bị ăn của mỗi bên tới một thế của ván, đếm theo loại quân (ký tự FEN chữ thường: p n b r q m v y s c g).
///
/// Cách tính không cần biết luật: so hai FEN liền nhau. Một nước chỉ có thể làm quân của bên KHÔNG đi ít đi bằng cách ăn nó
/// (bên đi có thể đổi Tốt thành quân khác khi phong cấp, nhưng quân của bên đi không bị tính là bị ăn), nên số quân của bên
/// không đi giảm đi bao nhiêu thì bấy nhiêu quân bị ăn. Cách này đúng cả với nước ăn đặc biệt (ăn qua quân, Pháo, Grasshopper).
class CapturedTally {
  /// Số quân Trắng / Đen đã bị ăn, theo loại.
  final Map<String, int> white, black;
  const CapturedTally(this.white, this.black);

  static const empty = CapturedTally({}, {});

  int get totalWhite => white.values.fold(0, (a, b) => a + b);
  int get totalBlack => black.values.fold(0, (a, b) => a + b);

  /// [fens]: FEN sau mỗi nửa nước (fens[0] = thế xuất phát). [upTo]: chỉ tính tới thế fens[upTo] (mặc định: hết).
  static CapturedTally fromFens(List<String> fens, {int? upTo}) {
    final last = upTo == null ? fens.length - 1 : (upTo < fens.length - 1 ? upTo : fens.length - 1);
    if (last < 1) return empty;
    final w = <String, int>{}, b = <String, int>{};
    var prev = _count(fens[0]);
    for (var i = 1; i <= last; i++) {
      final cur = _count(fens[i]);
      final parts = fens[i - 1].split(' ');
      final whiteMoved = parts.length > 1 ? parts[1] != 'b' : (i - 1).isEven;
      prev.forEach((letter, n) {
        final isWhitePiece = letter == letter.toUpperCase();
        if (isWhitePiece == whiteMoved) return; // quân của bên vừa đi: đổi loại do phong cấp, không phải bị ăn
        final lost = n - (cur[letter] ?? 0);
        if (lost > 0) {
          final m = isWhitePiece ? w : b;
          final t = letter.toLowerCase();
          m[t] = (m[t] ?? 0) + lost;
        }
      });
      prev = cur;
    }
    return CapturedTally(w, b);
  }

  /// Số quân theo ký tự FEN trong trường bố trí (chữ HOA = Trắng, thường = Đen).
  static Map<String, int> _count(String fen) {
    final out = <String, int>{};
    for (var k = 0; k < fen.length; k++) {
      final c = fen.codeUnitAt(k);
      if (c == 32) break; // hết trường bố trí quân
      final isLetter = (c >= 65 && c <= 90) || (c >= 97 && c <= 122);
      if (isLetter) out[fen[k]] = (out[fen[k]] ?? 0) + 1;
    }
    return out;
  }
}
