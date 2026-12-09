import 'dart:math' as math;

/// Lợi thế ước lượng của một thế theo CÔNG THỨC hồi quy bình phương nhỏ nhất trên đánh giá của mạng (chủ dự án đề xuất 2026-11-25,
/// bỏ hệ số tự do và cho số mũ làm ẩn từ 2026-12-03; hệ số lấy lại bằng 4000 ván mới nhất mỗi lần cần, xem `custom_engine/scripts/
/// thu_gia_tri_quan_t4.py`):
///
///     atanh(q) = Σ_i b_i · (số quân loại i của ta − của địch) + g' · (c_địch^p − c_ta^p)
///
/// q = P(thắng) − P(thua) của mạng, góc nhìn bên "ta"; c = số lần chiếu MỖI BÊN CÒN PHẢI thực hiện để thắng (đọc từ trường "A+B" của FEN).
/// Công thức đối xứng (không có thiên lệch bên đi), nên tính từ góc nhìn Trắng rồi đổi dấu cho Đen là đủ.
/// Tính hai cách: chỉ vật chất (bỏ số hạng chiếu) và vật chất + chiếu. Đổi ra "Tốt" bằng cách chia cho hệ số của Tốt.
class AdvantageModel {
  const AdvantageModel(this.gen, this.coef, this.p, this.gPrime);

  /// Mạng đã dùng để lấy hệ số.
  final int gen;

  /// b_i theo atanh, mỗi loại quân FEN chữ thường (không có Hoàng gia).
  final Map<String, double> coef;

  /// Số mũ p và hệ số g' của số hạng chiếu.
  final double p, gPrime;

  /// Hệ số khớp trên 4020 ván mới nhất (ván của mạng gen706–710, 602.412 thế) bằng mạng gen710, 2026-12-09, R² = 0.7049
  /// (p = 0.048 ± 0.029: số mũ gần như không xác định, R² chỉ đổi 0,0005 khi ép p = 0,2; xem `thu_gia_tri_quan_t4.py`).
  /// Quy ra Tốt: Hậu 9,51, Xe 4,74, wildebeest 4,43, Pháo 4,19, Centaur 4,08, Grasshopper 4,06, Tượng 3,77, Alibaba 2,85, Mã 2,41, Sergeant 1,91.
  static const fitted = AdvantageModel(
    710,
    {'p': 0.16024091131516974, 'n': 0.385719899968084, 'r': 0.7589279218326033, 'q': 1.5232458378269744, 'b': 0.6039065686201892, 'm': 0.6538029784482546, 'v': 0.7094641257665993, 'y': 0.45734387768323, 's': 0.3060086456976963, 'c': 0.6717894871656234, 'g': 0.6506849554498456},
    0.047972873974872945,
    20.609170433258416,
  );
}

/// Lợi thế của một thế, góc nhìn TRẮNG (dương = Trắng hơn).
class Advantage {
  /// Chênh lệch tính bằng Tốt (hệ số loại quân chia cho hệ số Tốt), chỉ vật chất và vật chất + chiếu.
  final double materialPawns, withChecksPawns;

  /// q dự đoán = tanh(atanh q) của hai cách tính (−1..1, dương = Trắng hơn).
  final double materialScore, withChecksScore;
  const Advantage(this.materialPawns, this.withChecksPawns, this.materialScore, this.withChecksScore);

  /// Số quân mỗi loại trong trường bố trí của FEN (chữ HOA = Trắng, thường = Đen), và số chiếu "A+B" (A của Trắng, B của Đen).
  /// Trả null nếu thiếu số chiếu hoặc mô hình chưa có hệ số.
  static Advantage? fromFen(String fen, {AdvantageModel model = AdvantageModel.fitted}) {
    final pawn = model.coef['p'];
    if (pawn == null || pawn <= 0) return null;
    var material = 0.0;
    for (var k = 0; k < fen.length; k++) {
      final c = fen.codeUnitAt(k);
      if (c == 32) break;
      final isUpper = c >= 65 && c <= 90, isLower = c >= 97 && c <= 122;
      if (!isUpper && !isLower) continue;
      final b = model.coef[fen[k].toLowerCase()];
      if (b == null) continue; // vua (không có hệ số)
      material += isUpper ? b : -b;
    }
    double? checks;
    for (final t in fen.trim().split(RegExp(r'\s+'))) {
      final m = RegExp(r'^(\d+)\+(\d+)$').firstMatch(t);
      if (m == null) continue;
      final cw = int.parse(m.group(1)!), cb = int.parse(m.group(2)!);
      if (cw < 1 || cb < 1) return null; // ván đã phân thắng bại bằng số chiếu: không có thế để ước lượng
      checks = model.gPrime * (math.pow(cb, model.p) - math.pow(cw, model.p));
      break;
    }
    if (checks == null) return null;
    final both = material + checks;
    return Advantage(material / pawn, both / pawn, _tanh(material), _tanh(both));
  }

  static double _tanh(double y) {
    final e = math.exp(2 * y.clamp(-20.0, 20.0));
    return (e - 1) / (e + 1);
  }
}
