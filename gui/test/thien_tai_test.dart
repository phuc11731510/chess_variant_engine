// Gói "thế thiên tài" (<gốc>/thien_tai/goi/tt_*.zip): đọc gói, gom gói, xoá gói / ván (da_xoa.txt), ghi dấu hiệu cạnh bảng ván đã đổi,
// nhãn ván, dấu hiệu trên mục ván của bảng chọn, bộ lọc / sắp xếp của bảng chọn và dải nước đi có viền dấu hiệu.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:fairyzero_gui/config/replay_library.dart';
import 'package:fairyzero_gui/data/game_library.dart';
import 'package:fairyzero_gui/data/generation_cache.dart';
import 'package:fairyzero_gui/data/thien_tai.dart';
import 'package:fairyzero_gui/ui/game_picker.dart';
import 'package:fairyzero_gui/ui/move_strip.dart';
import 'package:fairyzero_gui/ui/thien_tai_screen.dart' show ThienTaiScreen, gameLabel, thienTaiSummary;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixtures =
      Directory('test/fixtures/v6').listSync().whereType<File>().where((f) => f.path.endsWith('.xz')).toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  late Directory tmp;
  late String root;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('thien_tai_');
    root = tmp.path;
    Directory('$root/thien_tai/goi').createSync(recursive: true);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Map<String, dynamic> mark(int ply, [String nhan = '!!']) => {
    'v': 1,
    'nhan': nhan,
    'ply': ply,
    'fen': 'fen-$ply',
    'a8k': 'e2e4',
    'a200': 'd2d4',
    'a1': 'c2c3',
    'g': 100.5 + ply,
    'dq': 0.31,
    'dq_nong': 0.12,
    'ti_prior': 0.05,
    'ti_nong': 0.02,
    'p_a8k': 0.0123,
    'n200_a8k': 4,
    'n8k_a8k': 5000,
    'v1': -0.1,
  };

  Map<String, dynamic> line(String id, List<Map<String, dynamic>> marks, {int soNuoc = 80}) => {
    'v': 2,
    'id': 'r-$id',
    'van': id,
    'che_do': 'G3',
    'mang': 7,
    'run': '1209111531',
    'tieu_chi': {'dq': 0.2, 'ti_prior': 0.25, 'ti_nong': 0.25, 'dq_nong': 0.1},
    'loc': [200, 8000],
    'so_nuoc': soNuoc,
    'da_quet': soNuoc,
    'ket_qua': 'Trắng thắng',
    'fen_dau': 'startfen',
    'dau_hieu': marks,
  };

  /// Ghi một gói `tt_<name>.zip` gồm các ván `ids` (nội dung = ván mẫu số k) và [lines] (mặc định: mỗi ván một dấu hiệu !! ở nửa nước 10).
  String writePack(String name, Map<String, int> ids, {List<Map<String, dynamic>>? lines, List<String> extra = const []}) {
    final arch = Archive();
    ids.forEach((id, k) {
      final b = fixtures[k % fixtures.length].readAsBytesSync();
      arch.addFile(ArchiveFile('$id.xz', b.length, b));
    });
    for (final x in extra) {
      final b = fixtures[0].readAsBytesSync();
      arch.addFile(ArchiveFile('$x.xz', b.length, b));
    }
    final ls = lines ?? [for (final id in ids.keys) line(id, [mark(10)])];
    final j = utf8.encode('${ls.map(jsonEncode).join('\n')}\n');
    arch.addFile(ArchiveFile('dau_hieu.jsonl', j.length, j));
    final f = File('$root/thien_tai/goi/$name')..writeAsBytesSync(ZipEncoder().encode(arch));
    return f.path;
  }

  List<int> bytesIn(String zip, String member) =>
      ZipDecoder().decodeBytes(File(zip).readAsBytesSync()).findFile(member)!.content as List<int>;

  test('có đủ ván mẫu', () => expect(fixtures.length, greaterThanOrEqualTo(4)));

  group('đọc gói', () {
    test('đọc ván + dấu hiệu, sắp dấu hiệu theo thế, bỏ dấu hiệu sai và dòng không có tệp ván', () {
      final p = writePack(
        'tt_a_0000000000.zip',
        {'1209111531-00001': 0, '1209111531-00002': 1},
        lines: [
          line('1209111531-00001', [mark(40, '!'), mark(7), {'nhan': '?', 'ply': 3}, {'nhan': '!!', 'ply': -2}, {'nhan': '!!'}]),
          line('1209111531-00002', []), // không còn dấu hiệu hợp lệ: bỏ
          line('1209111531-00003', [mark(5)]), // không có tệp ván
        ],
      );
      final r = readPack(p)!;
      expect(r.games.length, 1);
      final g = r.games.single;
      expect(g.id, '1209111531-00001');
      expect(g.marks.map((m) => m.ply).toList(), [7, 40]);
      expect(g.marks.map((m) => m.nhan).toList(), ['!!', '!']);
      expect((g.brilliantCount, g.goodCount), (1, 1));
      expect(g.marks.first.a8k, 'e2e4');
      expect(g.marks.first.a200, 'd2d4');
      expect(g.marks.first.g, closeTo(107.5, 1e-9));
      expect(g.marks.first.n200A8k, 4);
      expect(g.result, 'Trắng thắng');
      expect(g.plies, 80);
      expect(g.netGen, 7);
      expect(g.threshold, isNull);
      expect(g.criteria, {'dq': 0.2, 'ti_prior': 0.25, 'ti_nong': 0.25, 'dq_nong': 0.1});
      expect(g.criteriaLabel, 'ΔQ ≥ 0.2 · P ≤ 25% P1 · !!: nông < 25%, ΔQ nông ≥ 0.1');
      expect(g.marks.first.dq, 0.31);
      expect(g.marks.first.dqNong, 0.12);
      expect(g.marks.first.tiPrior, 0.05);
      expect(g.marks.first.tiNong, 0.02);
      expect(r.brilliantCount, 1);
      expect(r.goodCount, 1);
    });

    test('tiêu chí có điều kiện riêng của ! (ti_nong_hay): hiện trong nhãn; 100% = tắt thì không hiện', () {
      String nhan(double hay) {
        final g = line('1209111531-00001', [mark(10)])
          ..['tieu_chi'] = {'dq': 0.2, 'ti_prior': 0.25, 'ti_nong': 0.25, 'dq_nong': 0.1, 'ti_nong_hay': hay};
        final p = writePack('tt_hay_${(hay * 100).round()}.zip', {'1209111531-00001': 0}, lines: [g]);
        return readPack(p)!.games.single.criteriaLabel;
      }

      expect(nhan(0.75), 'ΔQ ≥ 0.2 · P ≤ 25% P1 · !!: nông < 25%, ΔQ nông ≥ 0.1 · !: nông < 75%');
      expect(nhan(1), 'ΔQ ≥ 0.2 · P ≤ 25% P1 · !!: nông < 25%, ΔQ nông ≥ 0.1');
    });

    test('ván quét theo ngưỡng Elo cũ (trước 9/12/2026) vẫn đọc được: nhãn G, không có dq', () {
      final cu = line('1209111531-00001', [
        {...mark(10)..remove('dq')..remove('dq_nong')..remove('ti_prior')..remove('ti_nong')},
      ])
        ..remove('tieu_chi')
        ..['nguong'] = 70.44;
      final p = writePack('tt_cu_0000000000.zip', {'1209111531-00001': 0}, lines: [cu]);
      final g = readPack(p)!.games.single;
      expect(g.criteria, isNull);
      expect(g.threshold, 70.44);
      expect(g.criteriaLabel, 'G ≥ 70.44');
      expect(g.marks.single.dq, isNull);
      expect(g.marks.single.dqNong, isNull);
    });

    test('hai ô của nước a8k đổi ra chỉ số phẳng (hàng hai chữ số cũng được)', () {
      expect(ThienTaiMark.fromJson({...mark(1), 'a8k': 'e2e4'})!.a8kFlats, {1 * 10 + 4, 3 * 10 + 4});
      expect(ThienTaiMark.fromJson({...mark(1), 'a8k': 'a9j10'})!.a8kFlats, {8 * 10 + 0, 9 * 10 + 9});
      expect(ThienTaiMark.fromJson({...mark(1), 'a8k': 'h8h9q'})!.a8kFlats, {7 * 10 + 7, 8 * 10 + 7});
      expect(ThienTaiMark.fromJson({...mark(1), 'a8k': ''})!.a8kFlats, isEmpty);
    });

    test('gói hỏng / không có dau_hieu.jsonl: không đọc được, không sập', () {
      final bad = File('$root/thien_tai/goi/tt_bad.zip')..writeAsBytesSync(List<int>.filled(300, 7));
      expect(readPack(bad.path), isNull);
      final arch = Archive()..addFile(ArchiveFile('x.xz', 3, [1, 2, 3]));
      final nomark = File('$root/thien_tai/goi/tt_nomark.zip')..writeAsBytesSync(ZipEncoder().encode(arch));
      expect(readPack(nomark.path), isNull);
      expect(readPack('$root/khong_co.zip'), isNull);
    });

    test('liệt kê gói theo tên, bỏ tệp tạm / tệp lạ, gói hỏng vào danh sách lỗi', () {
      writePack('tt_b_0000000300.zip', {'b1': 1});
      writePack('tt_a_0000000000.zip', {'a1': 0});
      File('$root/thien_tai/goi/tt_c.zip.tmp').writeAsBytesSync([1, 2, 3]);
      File('$root/thien_tai/goi/ghi_chu.txt').writeAsStringSync('x');
      writePack('khong_phai_tt.zip', {'z1': 0});
      File('$root/thien_tai/goi/tt_hong.zip').writeAsBytesSync(List<int>.filled(100, 1));
      final broken = <String>[];
      final ps = listPacks(root, broken: broken);
      expect(ps.map((p) => p.name).toList(), ['tt_a_0000000000.zip', 'tt_b_0000000300.zip']);
      expect(broken.map((p) => p.split(RegExp(r'[\\/]')).last).toList(), ['tt_hong.zip']);
      expect(listPacks('$root/khong_co'), isEmpty);
    });
  });

  group('gom gói', () {
    test('gom ba gói thành một: đủ ván, byte nguyên, dấu hiệu hợp lại, gói cũ bị xoá', () {
      final a = writePack('tt_a_0000000000.zip', {'a1': 0, 'a2': 1});
      final b = writePack('tt_a_0000000300.zip', {'b1': 2});
      final c = writePack(
        'tt_b_0000000000.zip',
        {'a2': 1, 'c1': 3}, // a2 trùng gói a, kèm thêm một dấu hiệu khác thế
        lines: [
          line('a2', [mark(10), mark(33, '!')]),
          line('c1', [mark(5)]),
        ],
      );
      final before = {for (final id in ['a1', 'a2']) id: bytesIn(a, '$id.xz')};
      final r = mergePacks(root, [c, a, b], now: DateTime(2026, 12, 9, 14, 5, 7));
      expect(r.path, endsWith('/tt_gop_20261209140507.zip'));
      expect((r.packs, r.games, r.marks), (3, 4, 5)); // a1, a2, b1, c1; dấu hiệu: 1 + (1 + 1) + 1 + 1
      expect(r.skipped, isEmpty);
      expect(File(a).existsSync() || File(b).existsSync() || File(c).existsSync(), isFalse);
      final m = readPack(r.path!)!;
      expect(m.games.map((g) => g.id).toSet(), {'a1', 'a2', 'b1', 'c1'});
      expect(m.games.firstWhere((g) => g.id == 'a2').marks.map((x) => '${x.ply}${x.nhan}').toList(), ['10!!', '33!']);
      for (final id in ['a1', 'a2']) {
        expect(bytesIn(r.path!, '$id.xz'), before[id], reason: 'tệp ván $id phải nguyên byte');
      }
      expect(listPacks(root).map((p) => p.name).toList(), ['tt_gop_20261209140507.zip']);
      expect(Directory('$root/thien_tai/goi').listSync().whereType<File>().where((f) => f.path.contains('.tmp')), isEmpty);
    });

    test('gói hỏng hoặc có tệp ván lạ được để nguyên; ít hơn hai gói dùng được thì không làm gì', () {
      final a = writePack('tt_a_0000000000.zip', {'a1': 0});
      final bad = File('$root/thien_tai/goi/tt_bad.zip')..writeAsBytesSync(List<int>.filled(200, 3));
      final orphan = writePack('tt_o_0000000000.zip', {'o1': 1}, extra: ['mo_coi']);
      var r = mergePacks(root, [a, bad.path, orphan]);
      expect(r.path, isNull);
      expect(r.skipped.length, 2);
      expect(File(a).existsSync() && bad.existsSync() && File(orphan).existsSync(), isTrue);
      final b = writePack('tt_b_0000000000.zip', {'b1': 2});
      r = mergePacks(root, [a, b, bad.path, orphan]);
      expect(r.path, isNotNull);
      expect((r.packs, r.games), (2, 2));
      expect(r.skipped.map((p) => p.split(RegExp(r'[\\/]')).last).toSet(), {'tt_bad.zip', 'tt_o_0000000000.zip'});
      expect(bad.existsSync() && File(orphan).existsSync(), isTrue);
      expect(File(a).existsSync() || File(b).existsSync(), isFalse);
    });

    test('hai lần gom cùng giây không ghi đè nhau', () {
      final t = DateTime(2026, 12, 9, 1, 2, 3);
      final a = writePack('tt_a_0.zip', {'a1': 0}), b = writePack('tt_b_0.zip', {'b1': 1});
      final r1 = mergePacks(root, [a, b], now: t);
      final c = writePack('tt_c_0.zip', {'c1': 2});
      final r2 = mergePacks(root, [r1.path!, c], now: t);
      expect(r2.path, isNot(r1.path));
      expect(readPack(r2.path!)!.games.length, 3);
    });
  });

  group('xoá', () {
    test('xoá ván: gói ghi lại không còn ván đó, da_xoa.txt có mã; hết ván thì gói bị xoá', () {
      final a = writePack('tt_a_0000000000.zip', {'a1': 0, 'a2': 1, 'a3': 2});
      expect(deleteGames(root, a, {'a2'}), 2);
      expect(readPack(a)!.games.map((g) => g.id).toList(), ['a1', 'a3']);
      expect(ZipDecoder().decodeBytes(File(a).readAsBytesSync()).findFile('a2.xz'), isNull);
      expect(deletedIds(root), {'a2'});
      expect(deleteGames(root, a, {'khong_co'}), 2); // không có gì để xoá: không đổi
      expect(deleteGames(root, a, {'a1', 'a3'}), 0);
      expect(File(a).existsSync(), isFalse);
      expect(deletedIds(root), {'a1', 'a2', 'a3'});
      expect(deleteGames(root, a, {'a1'}), -1); // gói không còn
    });

    test('xoá gói: mã các ván của nó vào da_xoa.txt; gói hỏng chỉ xoá tệp', () {
      final a = writePack('tt_a_0000000000.zip', {'a1': 0, 'a2': 1});
      deletePack(root, a);
      expect(File(a).existsSync(), isFalse);
      expect(deletedIds(root), {'a1', 'a2'});
      final bad = File('$root/thien_tai/goi/tt_bad.zip')..writeAsBytesSync(List<int>.filled(50, 1));
      deletePack(root, bad.path);
      expect(bad.existsSync(), isFalse);
      expect(deletedIds(root), {'a1', 'a2'});
    });

    test('da_xoa.txt cùng định dạng với bên Termux: mỗi dòng một mã, bỏ dòng trống', () {
      File('$root/thien_tai/da_xoa.txt').writeAsStringSync('x1\n\n  x2  \n');
      expect(deletedIds(root), {'x1', 'x2'});
      expect(deletedIds('$root/khong_co'), isEmpty);
    });
  });

  group('xem ván', () {
    Future<void> convertAll(String src, String cache) async {
      await for (final e in convert(src, cache, oracle: 'none')) {
        expect(e.error, isNull, reason: e.error);
      }
    }

    test('đổi gói sang bảng ván, ghi dấu hiệu theo số ván, nhãn ván, mở lại bằng ReplayLibrary', () async {
      final a = writePack(
        'tt_a_0000000000.zip',
        {'1209111531-00007': 0, '1209111531-00012': 1},
        lines: [
          line('1209111531-00007', [mark(10), mark(21, '!')]),
          line('1209111531-00012', [mark(3)]),
        ],
      );
      final b = writePack('tt_a_0000000300.zip', {'1209111531-00020': 2});
      final cache = '$root/xem/thien_tai';
      await convertAll(groupSource([b, a]), cache);
      writeMarksCache(cache);
      final lib = ReplayLibrary.load(cache);
      expect(lib.entries.length, 3);
      // nguồn đổi theo thứ tự tên gói rồi thứ tự trong gói
      expect(lib.entries.map((e) => e.tag).toList(), ['1209-7', '1209-12', '1209-20']);
      expect(lib.entries[0].marks.map((m) => '${m.ply}${m.nhan}').toList(), ['10!!', '21!']);
      expect(lib.entries[1].marks.map((m) => m.ply).toList(), [3]);
      expect(lib.entries[2].marks.single.ply, 10);
      expect(lib.entries.every((e) => e.tt != null), isTrue);
      expect(gameIndexIn(cache, '1209111531-00012'), 1);
      expect(gameIndexIn(cache, '1209111531-00020'), 2);
      expect(gameIndexIn(cache, 'khong_co'), isNull);
      expect(readMarksCache(cache).keys.toSet(), {0, 1, 2});
      // ván thường: không dấu hiệu, không tt
      final plain = Directory('$root/xem/thuong')..createSync(recursive: true);
      File('${plain.path}/chi_muc.tsv').writeAsStringSync(
        'so\ttep\tnua_nuoc\tket_qua\tquan_trang\tquan_den\tly_do\tghi_chu\n0\tvan_0000.txt\t3\tW\t30\t30\tno_moves\t\n',
      );
      final l2 = ReplayLibrary.load(plain.path);
      expect(l2.entries.single.marks, isEmpty);
      expect(l2.entries.single.tt, isNull);
    });

    test('gom gói xong thì đổi lại bảng ván: dấu hiệu vẫn khớp từng ván', () async {
      final a = writePack('tt_a_0.zip', {'1209111531-00001': 0}, lines: [line('1209111531-00001', [mark(4)])]);
      final b = writePack('tt_b_0.zip', {'1209111531-00002': 1}, lines: [line('1209111531-00002', [mark(8, '!')])]);
      final cache = '$root/xem/thien_tai';
      await convertAll(groupSource([a, b]), cache);
      writeMarksCache(cache);
      expect(ReplayLibrary.load(cache).entries.map((e) => e.marks.single.ply).toList(), [4, 8]);
      final r = mergePacks(root, [a, b]);
      expect(isCurrent(groupSource([a, b]), cache), isFalse, reason: 'gói đã mất: dấu vân tay cũ không còn đúng');
      final src = groupSource([r.path!]);
      expect(isCurrent(src, cache), isFalse);
      await convertAll(src, cache);
      writeMarksCache(cache);
      final lib = ReplayLibrary.load(cache);
      expect(lib.entries.length, 2);
      expect(lib.entries.map((e) => e.marks.single.ply).toSet(), {4, 8});
      expect(lib.entries.map((e) => e.tt!.id).toSet(), {'1209111531-00001', '1209111531-00002'});
    });

    test('nhãn ván: gói tt_ cho <tháng ngày>-<số>, mã lạ thì #id, gói goi_ vẫn như cũ', () {
      const d = '/x/thien_tai/goi';
      final m = ReplayLibrary.labelsFromSources([
        '$d/tt_a_0000000000.zip\t1209111531-00007.xz',
        '$d/tt_a_0000000000.zip\tlạ.xz',
        '/x/goi/goi_00992_n7_2_100.zip\tgames_gen7/c.xz',
      ]);
      expect(m, {0: '1209-7', 2: '992.1'});
      expect(gameLabel('1209111531-00007'), '1209-7');
      expect(gameLabel('abc'), 'abc');
    });
  });

  group('gói do Python (thien_tai.py lay + fz_thien_tai.py nhan) ghi', () {
    // test/fixtures/thien_tai/tt_demo_0000000000.zip: 3 ván THẬT (v6) đi qua đúng đường ống Colab -> máy bảng:
    // lay_ket_qua (khối base64) -> fz_thien_tai.nhan -> zip. Dart đọc được, đổi sang bảng ván được, xem được từng ván.
    test('đọc gói mẫu: 3 ván, 5 dấu hiệu (3 !!, 2 !), đổi sang bảng ván và mở được từng ván', () async {
      final dst = File('$root/thien_tai/goi/tt_demo_0000000000.zip')
        ..writeAsBytesSync(File('test/fixtures/thien_tai/tt_demo_0000000000.zip').readAsBytesSync());
      final p = readPack(dst.path)!;
      expect(p.games.map((g) => g.id).toList(), ['1209111531-00003', '1209111531-00011', '1209111531-00012']);
      expect((p.brilliantCount, p.goodCount), (3, 2));
      expect(p.games[2].marks.map((m) => '${m.ply}${m.nhan}').toList(), ['11!!', '40!']);
      expect(p.games[0].result, 'Trắng thắng');
      final sum = thienTaiSummary(root);
      expect(sum, (games: 3, hai: 3, mot: 2, packs: 1));
      final cache = '$root/xem/thien_tai';
      await for (final e in convert(groupSource([dst.path]), cache, oracle: 'none')) {
        expect(e.error, isNull, reason: e.error);
      }
      writeMarksCache(cache);
      final lib = ReplayLibrary.load(cache);
      expect(lib.entries.map((e) => e.tag).toList(), ['1209-3', '1209-11', '1209-12']);
      expect(lib.entries.map((e) => e.marks.length).toList(), [2, 1, 2]);
      final prep = GameFilePreparer(cache);
      for (final e in lib.entries) {
        prep.ensure(e.id);
        expect(File('$cache/${e.file}').readAsStringSync(), isNotEmpty);
      }
      // gom (cần >= 2 gói) rồi mở lại: vẫn 3 ván, cùng dấu hiệu
      final copy = File('$root/thien_tai/goi/tt_demo_0000000300.zip')..writeAsBytesSync(dst.readAsBytesSync());
      final r = mergePacks(root, [dst.path, copy.path]);
      expect((r.packs, r.games, r.marks), (2, 3, 5));
      expect(bytesIn(r.path!, '1209111531-00003.xz'), File('test/fixtures/v6/1016_game_29.xz').readAsBytesSync());
    });
  });

  group('màn quản lý gói', () {
    testWidgets('liệt kê gói, gom hai gói (có hỏi lại), xoá một ván, xoá gói; gọi onChanged mỗi lần đổi tệp', (tester) async {
      tester.view.physicalSize = const Size(800, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      writePack('tt_a_0000000000.zip', {'1209111531-00001': 0, '1209111531-00002': 1});
      writePack('tt_a_0000000300.zip', {'1209111531-00003': 2});
      var changed = 0;
      List<String>? opened;
      String? openedGame;
      await tester.pumpWidget(
        MaterialApp(
          home: ThienTaiScreen(
            root: root,
            onChanged: () => changed++,
            onOpen: (files, {gameId, required title}) async {
              opened = files;
              openedGame = gameId;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2 gói · 3 ván · 3 thế !! (nước thiên tài) · 0 thế ! (nước hay)'), findsOneWidget);
      expect(find.text('Xem tất cả (3 ván)'), findsOneWidget);
      expect(find.textContaining('Gom'), findsNothing, reason: 'chưa chọn gói nào');
      await tester.tap(find.text('Xem tất cả (3 ván)'));
      await tester.pumpAndSettle();
      expect(opened!.length, 2);
      expect(openedGame, isNull);

      // mở rộng gói đầu, bấm ván 2 để xem đúng ván đó
      await tester.tap(find.text('tt_a_0000000000.zip'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('1209-2'));
      await tester.pumpAndSettle();
      expect(openedGame, '1209111531-00002');
      expect(opened!.single, endsWith('tt_a_0000000000.zip'));

      // xoá ván 1209-1: hỏi lại, đồng ý
      await tester.tap(find.byTooltip('Xoá ván này').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Xoá ván 1209-1?'), findsOneWidget);
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      expect(changed, 1);
      expect(readPack('$root/thien_tai/goi/tt_a_0000000000.zip')!.games.map((g) => g.id).toList(), ['1209111531-00002']);
      expect(deletedIds(root), {'1209111531-00001'});

      // chọn cả hai gói rồi gom
      final boxes = find.byType(Checkbox);
      expect(boxes, findsNWidgets(2));
      await tester.tap(boxes.at(0));
      await tester.tap(boxes.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gom 2 gói'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Gom 2 gói?'), findsOneWidget);
      await tester.tap(find.text('Huỷ'));
      await tester.pumpAndSettle();
      expect(listPacks(root).length, 2, reason: 'huỷ thì không đụng tệp');
      await tester.tap(find.text('Gom 2 gói'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gom'));
      await tester.pumpAndSettle();
      expect(changed, 2);
      final ps = listPacks(root);
      expect(ps.length, 1);
      expect(ps.single.games.map((g) => g.id).toSet(), {'1209111531-00002', '1209111531-00003'});
      expect(find.textContaining('Đã gom 2 gói'), findsOneWidget);

      // xoá gói vừa gom (đang được chọn sau khi gom)
      await tester.tap(find.textContaining('Xoá 1 gói'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xoá'));
      await tester.pumpAndSettle();
      expect(listPacks(root), isEmpty);
      expect(deletedIds(root), {'1209111531-00001', '1209111531-00002', '1209111531-00003'});
      expect(find.textContaining('Chưa có gói nào'), findsOneWidget);
      expect(changed, 3);
    });
  });

  group('bảng chọn ván + dải nước đi', () {
    ReplayEntry entry(int id, String res, {ThienTaiGame? tt}) => ReplayEntry(
      id: id,
      file: 'van_$id.txt',
      plies: 60,
      result: res,
      whitePieces: 20,
      blackPieces: 20,
      reason: 'checks',
      note: '',
      tt: tt,
    );
    ThienTaiGame game(String id, List<Map<String, dynamic>> ms) => ThienTaiGame.fromJson(line(id, ms))!;

    Widget host(ReplayLibrary lib, void Function(ReplayEntry) onSelect) => MaterialApp(
      home: Scaffold(
        body: SizedBox(width: 340, height: 900, child: GamePicker(library: lib, selectedId: null, onSelect: onSelect)),
      ),
    );

    testWidgets('mỗi ván hiện số thế !! / !, lọc "Có thế !!", sắp "Nhiều thế !! / ! nhất"', (tester) async {
      tester.view.physicalSize = const Size(340, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lib = ReplayLibrary('/x', [
        entry(0, 'W', tt: game('1209111531-00001', [mark(5, '!')])),
        entry(1, 'B', tt: game('1209111531-00002', [mark(5), mark(9), mark(15, '!')])),
        entry(2, 'D', tt: game('1209111531-00003', [mark(5), mark(9, '!'), mark(12, '!')])),
      ]);
      ReplayEntry? picked;
      await tester.pumpWidget(host(lib, (e) => picked = e));
      expect(find.text('!!×2'), findsOneWidget);
      expect(find.text('!×1'), findsNWidgets(2));
      expect(find.text('!!×1'), findsOneWidget);
      expect(find.text('!×2'), findsOneWidget);
      expect(find.text('Có thế !!'), findsOneWidget);
      expect(find.textContaining('Số ván = <tháng><ngày>'), findsOneWidget);
      await tester.tap(find.text('Có thế !!'));
      await tester.pump();
      expect(find.textContaining('Chọn ván · 2/3'), findsOneWidget);
      await tester.tap(find.text('Mọi thế'));
      await tester.pump();
      expect(find.textContaining('Chọn ván · 3/3'), findsOneWidget);
      // sắp xếp "Nhiều thế !! / ! nhất": ván có nhiều !! trước (#1: 2 !!, #2: 1 !!), ván không có !! sau cùng (#0)
      await tester.tap(find.byType(DropdownButton<GameSort>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nhiều thế !! / ! nhất').last);
      await tester.pumpAndSettle();
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('#1') < y('#2') && y('#2') < y('#0'), isTrue);
      // chọn ván bằng bấm dòng (nhãn trống -> #id)
      await tester.tap(find.text('#0'));
      expect(picked?.id, 0);
    });

    testWidgets('bảng chọn ván thường không có bộ lọc / sắp xếp dấu hiệu', (tester) async {
      tester.view.physicalSize = const Size(340, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lib = ReplayLibrary('/x', [entry(0, 'W'), entry(1, 'B')]);
      await tester.pumpWidget(host(lib, (_) {}));
      expect(find.text('Có thế !!'), findsNothing);
      expect(find.textContaining('!!×'), findsNothing);
    });

    testWidgets('dải nước đi: ô của nước đi từ thế có dấu hiệu có viền vàng (!!) / xanh (!)', (tester) async {
      Color? borderOf(String text) {
        final box = tester.widget<Container>(
          find.ancestor(of: find.textContaining(text), matching: find.byType(Container)).first,
        );
        final d = box.decoration;
        return d is BoxDecoration ? (d.border as Border?)?.top.color : null;
      }

      final moves = ['a2a3', 'a9a8', 'b2b3', 'b9b8', 'c2c3'];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoveStrip(
              moves: moves,
              shownPly: 2,
              live: false,
              marks: const {2: '!!', 3: '!'},
              onSelect: (_) {},
              onFirst: () {},
              onPrev: () {},
              onNext: () {},
              onLast: () {},
            ),
          ),
        ),
      );
      expect(borderOf('b2b3'), const Color(0xFFFFD54F));
      expect(borderOf('b9b8'), const Color(0xFF4DD0E1));
      expect(borderOf('a2a3'), isNull);
      expect(borderOf('c2c3'), isNull);
    });
  });
}
