import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../domain/advantage.dart';
import '../domain/captured.dart';
import 'piece_assets.dart';

/// Quân đã bị ăn của hai bên, mỗi LOẠI quân một cột cố định (cột không dịch khi có loại mới bị ăn, nên nhìn là so được hai bên).
/// Mỗi ô là một biểu tượng quân; từ 2 quân trở lên thì ghi số lượng làm chỉ số dưới ở góc phải dưới, không xếp chồng. Loại chưa
/// bị ăn thì để ô trống (cột vẫn giữ chỗ). Cả hai hàng chung MỘT nền xám trung tính và MỘT kiểu số, để quân Trắng lẫn quân Đen
/// đều rõ và không có màu nào khác ngoài màu quân. Hàng trên là bên ở phía trên bàn (Đen, trừ khi bàn lật).
class CapturedPanel extends StatelessWidget {
  final CapturedTally tally;
  final bool flipped;
  final double icon;

  /// Lợi thế ước lượng của thế đang hiện (hai dòng dưới hai hàng quân bị ăn); null = không hiện.
  final Advantage? advantage;
  const CapturedPanel({super.key, required this.tally, this.flipped = false, this.icon = 26, this.advantage});

  /// Thứ tự cột: quân mạnh trước, Tốt sau cùng (Hoàng gia không bao giờ bị ăn nên không có cột).
  static const columns = ['q', 'r', 'm', 'v', 'c', 'g', 'b', 'n', 'y', 's', 'p'];

  static const _labelWidth = 62.0;
  static const _background = Color(0xFF9B978C);

  /// Bề rộng / cao tự nhiên của bảng với cỡ biểu tượng [icon].
  static double widthFor(double icon) => _labelWidth + columns.length * (icon + 6);
  static double heightFor(double icon, {bool withAdvantage = false}) => 2 * (icon + 6) + 8 + (withAdvantage ? 2 * 16.0 : 0);

  /// "Trắng hơn 3,2 Tốt (q +0,43)" / "Đen hơn 1,1 Tốt (q −0,15)" / "cân bằng (q 0,00)". [pawns] > 0 là Trắng hơn.
  static String describe(double pawns, double score) {
    String num(double v, int d) => v.abs().toStringAsFixed(d).replaceAll('.', ',');
    final q = score.abs() < 0.005 ? '0,00' : '${score > 0 ? '+' : '−'}${num(score, 2)}';
    if (pawns.abs() < 0.05) return 'cân bằng (q $q)';
    return '${pawns > 0 ? 'Trắng' : 'Đen'} hơn ${num(pawns, 1)} Tốt (q $q)';
  }

  @override
  Widget build(BuildContext context) {
    final rows = flipped ? [true, false] : [false, true]; // true = hàng của Trắng
    return Container(
      key: const ValueKey('quan_bi_an'),
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      decoration: BoxDecoration(color: _background, borderRadius: BorderRadius.circular(8)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final white in rows) _row(white),
          if (advantage != null) ...[
            _advRow('Vật chất', describe(advantage!.materialPawns, advantage!.materialScore), 'loi_the_vat_chat'),
            _advRow('+ chiếu', describe(advantage!.withChecksPawns, advantage!.withChecksScore), 'loi_the_chieu'),
          ],
        ],
      ),
    );
  }

  Widget _advRow(String label, String text, String key) {
    return SizedBox(
      height: 16,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(width: _labelWidth, child: Text(label, style: const TextStyle(color: Color(0xFF26231F), fontSize: 11))),
          Text(text, key: ValueKey(key), style: const TextStyle(color: Color(0xFF14110E), fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _row(bool white) {
    final m = white ? tally.white : tally.black;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: _labelWidth,
          child: Text(white ? 'Trắng mất' : 'Đen mất', style: const TextStyle(color: Color(0xFF26231F), fontSize: 11)),
        ),
        for (final t in columns) _cell(white, t, m[t] ?? 0),
      ],
    );
  }

  Widget _cell(bool white, String type, int n) {
    final letter = white ? type.toUpperCase() : type;
    return SizedBox(
      key: ValueKey('o_${white ? 'T' : 'D'}_$type'),
      width: icon + 6,
      height: icon + 6,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(3),
            // Loại chưa bị ăn: không vẽ gì (Opacity 0 giữ nguyên bố cục ô).
            child: Opacity(opacity: n == 0 ? 0 : 1, child: SvgPicture.asset(PieceAssets.assetFor(letter), fit: BoxFit.contain)),
          ),
          if (n >= 2)
            Positioned(
              right: 0,
              bottom: 0,
              child: Text(
                '$n',
                style: TextStyle(
                  color: const Color(0xFF14110E),
                  fontSize: icon * 0.46,
                  fontWeight: FontWeight.bold,
                  height: 1,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
