import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fairyzero_gui/domain/captured.dart';
import 'package:fairyzero_gui/domain/advantage.dart';
import 'package:fairyzero_gui/domain/board_state.dart';
import 'package:fairyzero_gui/ui/captured_panel.dart';

void main() {
  // Mô hình thử: Tốt 0,1; Mã 0,3; Hậu 1,0; mỗi lần chiếu g' = 0,2 với p = 0,5.
  const m = AdvantageModel(1, {'p': 0.1, 'n': 0.3, 'q': 1.0}, 0.5, 0.2);

  test('thế xuất phát cân bằng, cả hai cách tính', () {
    final a = Advantage.fromFen(kVariantStartposFen, model: m)!;
    expect(a.materialPawns, closeTo(0, 1e-12));
    expect(a.withChecksPawns, closeTo(0, 1e-12));
    expect(a.materialScore, closeTo(0, 1e-12));
  });

  test('vật chất: Trắng hơn một Hậu = 10 Tốt; đảo màu thì đổi dấu', () {
    final a = Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4KQ4 w - - 8+8 0 1', model: m)!;
    expect(a.materialPawns, closeTo(10, 1e-9));
    expect(a.materialScore, closeTo((math.exp(2) - 1) / (math.exp(2) + 1), 1e-9));
    final b = Advantage.fromFen('4kq4/10/10/10/10/10/10/10/10/4K5 w - - 8+8 0 1', model: m)!;
    expect(b.materialPawns, closeTo(-10, 1e-9));
    expect(b.materialScore, closeTo(-a.materialScore, 1e-12));
  });

  test('chiếu: Trắng còn 2 lần phải chiếu, Đen còn 8 -> Trắng có lợi, vật chất không đổi', () {
    final a = Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4K5 w - - 2+8 0 1', model: m)!;
    expect(a.materialPawns, 0);
    expect(a.withChecksPawns, closeTo(0.2 * (math.pow(8, 0.5) - math.pow(2, 0.5)) / 0.1, 1e-9));
    expect(a.withChecksPawns, greaterThan(0));
    final b = Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4K5 b - - 8+2 0 1', model: m)!;
    expect(b.withChecksPawns, closeTo(-a.withChecksPawns, 1e-9));
  });

  test('thiếu số chiếu, số chiếu 0, hoặc mô hình chưa có hệ số Tốt -> null', () {
    expect(Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4K5 w - - 0 1', model: m), isNull);
    expect(Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4K5 w - - 0+8 0 1', model: m), isNull);
    expect(Advantage.fromFen(kVariantStartposFen, model: const AdvantageModel(0, {}, 1, 0)), isNull);
  });

  test('mô hình đã khớp: thế xuất phát cân bằng và Hậu hơn nhiều Tốt', () {
    final s = Advantage.fromFen(kVariantStartposFen)!;
    expect(s.materialPawns, closeTo(0, 1e-9));
    expect(s.withChecksPawns, closeTo(0, 1e-9));
    final up = Advantage.fromFen('4k5/10/10/10/10/10/10/10/10/4KQ4 w - - 8+8 0 1')!;
    expect(up.materialPawns, greaterThan(5));
  });

  test('chữ mô tả', () {
    expect(CapturedPanel.describe(3.24, 0.431), 'Trắng hơn 3,2 Tốt (q +0,43)');
    expect(CapturedPanel.describe(-1.06, -0.151), 'Đen hơn 1,1 Tốt (q −0,15)');
    expect(CapturedPanel.describe(0.01, 0.001), 'cân bằng (q 0,00)');
  });

  testWidgets('bảng quân bị ăn hiện hai dòng lợi thế khi có, và không khi không có', (t) async {
    const adv = Advantage(3.2, -1.1, 0.43, -0.15);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: CapturedPanel(tally: const CapturedTally({}, {}), advantage: adv))));
    expect(find.byKey(const ValueKey('loi_the_vat_chat')), findsOneWidget);
    expect((t.widget(find.byKey(const ValueKey('loi_the_vat_chat'))) as Text).data, 'Trắng hơn 3,2 Tốt (q +0,43)');
    expect((t.widget(find.byKey(const ValueKey('loi_the_chieu'))) as Text).data, 'Đen hơn 1,1 Tốt (q −0,15)');
    await t.pumpWidget(MaterialApp(home: Scaffold(body: CapturedPanel(tally: const CapturedTally({}, {})))));
    expect(find.byKey(const ValueKey('loi_the_vat_chat')), findsNothing);
  });
}
