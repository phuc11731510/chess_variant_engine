import 'dart:io';

import 'package:fairyzero_gui/config/desktop_settings.dart';
import 'package:fairyzero_gui/ui/desktop_home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Paths implements HomePaths {
  final String root;
  _Paths(this.root);
  @override
  String? get engine => null;
  @override
  String get logDir => '$root/tu_dau_log';
  @override
  String get playLogDir => '$root/choi_log';
  @override
  String? get layMang => null;
  @override
  String? get settingsPath => '$root/cai_dat.json';
  @override
  Future<String?> randomStartFen({StartKind kind = StartKind.moi}) async => null;
}

void main() {
  testWidgets('xoá lịch sử: từng ván, và xoá hết theo loại, có hỏi lại; không đụng tệp khác', (tester) async {
    final root = Directory.systemTemp.createTempSync('fz_xoa').path;
    final p = _Paths(root);
    Directory(p.logDir).createSync(recursive: true);
    Directory(p.playLogDir).createSync(recursive: true);
    for (final n in ['tu_dau_20261101_000001', 'tu_dau_20261101_000002', 'tu_dau_20261101_000003']) {
      File('${p.logDir}/$n.txt').writeAsStringSync('# x\n');
    }
    File('${p.playLogDir}/choi_20261101_000001.txt').writeAsStringSync('# chơi\n--- nửa nước 1\nposition startpos\n');
    File('${p.playLogDir}/choi_20261101_000002.txt').writeAsStringSync('# chơi\n# kết quả: Hoà\n');
    File('${p.logDir}/ghi_chu_cua_toi.txt').writeAsStringSync('giữ');

    tester.view.physicalSize = const Size(1000, 7000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Phông kiểm thử rộng hơn phông thật: các dòng cài đặt tràn ngang (không liên quan tới thẻ lịch sử), bỏ qua.
    final cu = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!d.toString().contains('overflowed')) cu?.call(d);
    };
    addTearDown(() => FlutterError.onError = cu);
    await tester.pumpWidget(MaterialApp(home: DesktopHome(paths: p)));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Icons.delete_outline), findsNWidgets(5));
    expect(find.textContaining('chưa xong'), findsOneWidget, reason: 'ván chơi chưa có dòng kết quả');

    // Xoá một ván: hỏi lại, Huỷ thì còn.
    await tester.ensureVisible(find.byIcon(Icons.delete_outline).first);
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('Xoá lịch sử?'), findsOneWidget);
    await tester.tap(find.text('Huỷ'));
    await tester.pumpAndSettle();
    expect(Directory(p.logDir).listSync().length + Directory(p.playLogDir).listSync().length, 6);

    // Xoá hết ván tự đấu: chỉ các tu_dau_*.txt biến mất.
    final btn = find.textContaining('Xoá hết ván tự đấu (3)');
    await tester.ensureVisible(btn);
    await tester.tap(btn);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    expect(Directory(p.logDir).listSync().map((f) => f.uri.pathSegments.last).toList(), ['ghi_chu_cua_toi.txt']);
    expect(Directory(p.playLogDir).listSync().length, 2);

    // Xoá hết ván chơi: cảnh báo có ván chưa xong.
    final btn2 = find.textContaining('Xoá hết ván chơi với máy (2)');
    await tester.ensureVisible(btn2);
    await tester.tap(btn2);
    await tester.pumpAndSettle();
    expect(find.textContaining('1 ván chơi chưa xong'), findsOneWidget);
    await tester.tap(find.text('Xoá'));
    await tester.pumpAndSettle();
    expect(Directory(p.playLogDir).listSync(), isEmpty);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
    Directory(root).deleteSync(recursive: true);
  });
}
