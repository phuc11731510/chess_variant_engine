import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Gói ván "thế thiên tài" (`<gốc>/thien_tai/goi/tt_*.zip`) do cửa sổ Termux `fz` -> b tải về: mỗi gói là các VÁN CỜ ĐẦY ĐỦ
/// (tệp `<mã ván>.xz`, cùng định dạng ván tự đấu) mà engine quét thấy có thế hay, kèm `dau_hieu.jsonl` (mỗi dòng MỘT ván và
/// các dấu hiệu của nó: thế nào có nước thiên tài `!!` hoặc nước hay `!`). Tệp này đọc gói, gom gói, xoá gói / ván, và ghi
/// dấu hiệu cạnh bảng ván đã đổi để màn xem ván đánh dấu đúng thế.
///
/// Định nghĩa dấu hiệu (do `python/thien_tai.py` gắn, chỉ dùng kết quả tìm kiếm của mạng; từ 9/12/2026 theo Q thực nghiệm, mọi con số
/// chỉnh được khi chạy `fz` -> b): ở thế sau [ThienTaiMark.ply] nửa nước (tức TRƯỚC nước thứ ply+1 của ván), nước tìm sâu a8k (nhiều
/// lượt nhất khi tìm sâu) khác nước thô a1 (prior cao nhất), hơn nước đối thủ (nước có Q sâu cao nhất trong {nước nhiều lượt thứ hai khi
/// tìm sâu, a200 nếu khác a8k}) ít nhất `dq` về Q sâu, và prior(a8k)/prior(a1) <= `ti_prior` (điều kiện chung). Qua điều kiện chung và đủ
/// cả ba: a200 khác a8k, a8k chiếm < `ti_nong` lượt khi tìm nông, Q sâu(a8k) - Q nông(a200) >= `dq_nong` -> `!!` (nước thiên tài).
/// Không đủ ba điều đó nhưng a8k chiếm < `ti_nong_hay` lượt khi tìm nông -> `!` (nước hay); tìm nông dồn nhiều hơn thế thì không gắn.
/// Nước a8k KHÔNG nhất thiết là nước ván đã đi (ván chọn nước theo nhiệt độ).

const String thienTaiFolder = 'thien_tai';
const String marksInPack = 'dau_hieu.jsonl';
const String marksCacheName = 'dau_hieu.json';
const String tombstoneName = 'da_xoa.txt';

num? _n(Object? v) => v is num ? v : null;
String _s(Object? v) => v is String ? v : (v == null ? '' : '$v');

/// Một dấu hiệu: thế sau [ply] nửa nước có nước thiên tài (`!!`) hoặc nước hay (`!`). Giữ nguyên dòng JSON gốc ([raw]) để gom /
/// ghi lại gói không mất trường nào.
class ThienTaiMark {
  final Map<String, dynamic> raw;
  const ThienTaiMark(this.raw);

  static ThienTaiMark? fromJson(Object? j) {
    if (j is! Map) return null;
    final m = Map<String, dynamic>.from(j);
    final nhan = m['nhan'];
    final ply = _n(m['ply']);
    if ((nhan != '!!' && nhan != '!') || ply == null || ply < 0 || ply != ply.toInt()) return null;
    m['ply'] = ply.toInt();
    return ThienTaiMark(m);
  }

  int get ply => (raw['ply'] as num).toInt();

  /// `!!` hoặc `!`.
  String get nhan => raw['nhan'] as String;
  bool get brilliant => nhan == '!!';
  String get fen => _s(raw['fen']);

  /// Nước nhiều lượt nhất khi tìm sâu (nước thiên tài / nước hay), nước nhiều lượt nhất khi tìm nông, nước prior thô cao nhất.
  String get a8k => _s(raw['a8k']);
  String get a200 => _s(raw['a200']);
  String get a1 => _s(raw['a1']);

  /// Hơn nước đối thủ mạnh nhất bao nhiêu Elo (chỉ để xem; tiêu chí gắn nhãn là [dq]).
  double get g => (_n(raw['g']) ?? 0).toDouble();

  /// Q sâu(a8k) - Q sâu(đối thủ); null ở dấu hiệu quét trước 9/12/2026 (lúc đó gắn nhãn theo Elo).
  double? get dq => _n(raw['dq'])?.toDouble();

  /// Q sâu(a8k) - Q nông(a200); null nếu a200 = a8k hoặc dấu hiệu cũ.
  double? get dqNong => _n(raw['dq_nong'])?.toDouble();

  /// prior(a8k) / prior(a1) và lượt nông của a8k / tổng lượt nông; null ở dấu hiệu cũ.
  double? get tiPrior => _n(raw['ti_prior'])?.toDouble();
  double? get tiNong => _n(raw['ti_nong'])?.toDouble();

  /// Prior thô của a8k, số lượt của a8k ở lần tìm nông và tìm sâu, giá trị thô của thế (góc nhìn bên đi).
  double get pA8k => (_n(raw['p_a8k']) ?? 0).toDouble();
  int get n200A8k => (_n(raw['n200_a8k']) ?? 0).toInt();
  int get n8kA8k => (_n(raw['n8k_a8k']) ?? 0).toInt();
  double? get v1 => _n(raw['v1'])?.toDouble();

  /// Hai ô của nước a8k (đã đổi chỉ số phẳng rank*10+file), để tô lên bàn; rỗng nếu không đọc được.
  Set<int> get a8kFlats {
    final mv = RegExp(r'^([a-j])(\d+)([a-j])(\d+)').firstMatch(a8k);
    if (mv == null) return const {};
    int flat(String f, String r) => (int.parse(r) - 1) * 10 + (f.codeUnitAt(0) - 0x61);
    return {flat(mv.group(1)!, mv.group(2)!), flat(mv.group(3)!, mv.group(4)!)};
  }
}

/// Một ván có dấu hiệu.
class ThienTaiGame {
  /// Mã ván = tên tệp `<id>.xz` trong gói.
  final String id;

  /// Các trường chung của ván (dòng JSON gốc bỏ `dau_hieu`): run, mang, che_do, nguong, loc, so_nuoc, da_quet, ket_qua, fen_dau, ...
  final Map<String, dynamic> info;
  final List<ThienTaiMark> marks;
  const ThienTaiGame(this.id, this.info, this.marks);

  static ThienTaiGame? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['van'];
    if (id is! String || id.isEmpty || id.contains('/') || id.contains('\\')) return null;
    final marks = <ThienTaiMark>[];
    final dh = j['dau_hieu'];
    if (dh is List) {
      for (final x in dh) {
        final m = ThienTaiMark.fromJson(x);
        if (m != null) marks.add(m);
      }
    }
    if (marks.isEmpty) return null;
    marks.sort((a, b) => a.ply.compareTo(b.ply));
    final info = Map<String, dynamic>.from(j)..remove('dau_hieu');
    return ThienTaiGame(id, info, marks);
  }

  Map<String, dynamic> toJson() => {
    ...info,
    'dau_hieu': [for (final m in marks) m.raw],
  };

  int get brilliantCount => marks.where((m) => m.brilliant).length;
  int get goodCount => marks.length - brilliantCount;
  int get plies => (_n(info['so_nuoc']) ?? 0).toInt();
  String get result => _s(info['ket_qua']);
  String get run => _s(info['run']);
  int? get netGen => _n(info['mang'])?.toInt();
  String get mode => _s(info['che_do']);
  double? get threshold => _n(info['nguong'])?.toDouble();

  /// Tiêu chí đã dùng để quét (ván quét từ 9/12/2026): dq, ti_prior, ti_nong, dq_nong, và `ti_nong_hay` (điều kiện riêng của `!`, từ
  /// 10/12/2026; ván quét trước đó không có); null nếu không có.
  Map<String, double>? get criteria {
    final t = info['tieu_chi'];
    if (t is! Map) return null;
    final r = <String, double>{};
    for (final k in const ['dq', 'ti_prior', 'ti_nong', 'dq_nong']) {
      final v = _n(t[k]);
      if (v == null) return null;
      r[k] = v.toDouble();
    }
    final hay = _n(t['ti_nong_hay']);
    if (hay != null) r['ti_nong_hay'] = hay.toDouble();
    return r;
  }

  /// Một dòng chữ mô tả cách gắn nhãn của lần quét ván này ("" nếu không biết).
  String get criteriaLabel {
    final c = criteria;
    String f(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2).replaceFirst(RegExp(r'0+$'), '');
    String pct(double v) => '${(v * 100).toStringAsFixed(v * 100 == (v * 100).roundToDouble() ? 0 : 1)}%';
    if (c != null) {
      final hay = c['ti_nong_hay'];
      return 'ΔQ ≥ ${f(c['dq']!)} · P ≤ ${pct(c['ti_prior']!)} P1 · !!: nông < ${pct(c['ti_nong']!)}, ΔQ nông ≥ ${f(c['dq_nong']!)}'
          '${hay == null || hay >= 1 ? '' : ' · !: nông < ${pct(hay)}'}';
    }
    final t = threshold;
    return t == null ? '' : 'G ≥ ${t.toStringAsFixed(t == t.roundToDouble() ? 0 : 2)}';
  }
}

/// Một gói zip đã đọc.
class ThienTaiPack {
  final String path;
  final int size;
  final DateTime modified;
  final List<ThienTaiGame> games;
  const ThienTaiPack(this.path, this.size, this.modified, this.games);

  String get name => path.split(RegExp(r'[\\/]')).last;
  int get brilliantCount => games.fold(0, (a, g) => a + g.brilliantCount);
  int get goodCount => games.fold(0, (a, g) => a + g.goodCount);
}

class _Zip {
  final Archive archive;
  final List<ThienTaiGame> games;

  /// Tên (không đuôi .xz) các tệp ván trong gói mà dau_hieu.jsonl KHÔNG nhắc tới.
  final List<String> orphans;
  _Zip(this.archive, this.games, this.orphans);
}

String _stem(String member) {
  final base = member.split('/').last;
  return base.endsWith('.xz') ? base.substring(0, base.length - 3) : base;
}

/// Đọc một gói; null nếu hỏng / không phải gói thế thiên tài. Dòng dấu hiệu không có tệp ván tương ứng bị bỏ.
_Zip? _readZip(String path) {
  try {
    final arch = ZipDecoder().decodeBytes(File(path).readAsBytesSync());
    final marks = arch.findFile(marksInPack);
    if (marks == null) return null;
    final have = <String>{
      for (final f in arch)
        if (f.isFile && f.name.endsWith('.xz')) _stem(f.name),
    };
    final games = <ThienTaiGame>[];
    final seen = <String>{};
    for (final l in utf8.decode(marks.content as List<int>, allowMalformed: true).split('\n')) {
      if (l.trim().isEmpty) continue;
      Object? j;
      try {
        j = jsonDecode(l);
      } on FormatException {
        continue;
      }
      final g = ThienTaiGame.fromJson(j);
      if (g != null && have.contains(g.id) && seen.add(g.id)) games.add(g);
    }
    return _Zip(arch, games, [for (final s in have) if (!seen.contains(s)) s]..sort());
  } on Object {
    return null;
  }
}

final Map<String, ThienTaiPack> _packCache = {};

/// Đọc một gói (có nhớ theo tên + kích thước + giờ sửa, nên mở lại màn hình không phải giải nén lại). Null nếu hỏng.
ThienTaiPack? readPack(String path) {
  final f = File(path);
  final FileStat st;
  try {
    st = f.statSync();
  } on Object {
    return null;
  }
  if (st.type == FileSystemEntityType.notFound) return null;
  final hit = _packCache[path];
  if (hit != null && hit.size == st.size && hit.modified == st.modified) return hit;
  final z = _readZip(path);
  if (z == null) return null;
  final p = ThienTaiPack(path, st.size, st.modified, z.games);
  _packCache[path] = p;
  return p;
}

/// Thư mục chứa các gói của [root] (thư mục dữ liệu, thường `Download/FairyZero`).
String packDir(String root) => '$root/$thienTaiFolder/goi';

/// Các gói của [root], theo tên; gói hỏng (đang ghi dở, không đọc được) bị bỏ qua, tên của chúng vào [broken] nếu có.
List<ThienTaiPack> listPacks(String root, {List<String>? broken}) {
  final d = Directory(packDir(root));
  if (!d.existsSync()) return [];
  final files = <String>[
    for (final e in d.listSync(followLinks: false))
      if (e is File && e.path.split(RegExp(r'[\\/]')).last.startsWith('tt_') && e.path.endsWith('.zip')) e.path,
  ]..sort();
  final out = <ThienTaiPack>[];
  for (final p in files) {
    final r = readPack(p);
    if (r == null) {
      broken?.add(p);
    } else {
      out.add(r);
    }
  }
  return out;
}

Uint8List _zipBytes(Map<String, List<int>> files) {
  final arch = Archive();
  files.forEach((name, data) {
    final f = ArchiveFile.bytes(name, data);
    if (name.endsWith('.xz')) f.compression = CompressionType.none; // đã nén sẵn
    arch.addFile(f);
  });
  return Uint8List.fromList(ZipEncoder().encode(arch));
}

String _marksLines(Iterable<ThienTaiGame> games) =>
    '${games.map((g) => jsonEncode(g.toJson())).join('\n')}\n';

/// Ghi gói [path] gồm [games] (kèm tệp ván lấy từ [bytes]) NGUYÊN TỬ (ghi tệp tạm cùng thư mục rồi đổi tên), rồi đọc lại kiểm.
/// Ném [StateError] nếu đọc lại không khớp (khi đó tệp đích cũ, nếu có, vẫn nguyên).
void _writePack(String path, List<ThienTaiGame> games, Map<String, List<int>> bytes) {
  final files = <String, List<int>>{
    for (final g in games) '${g.id}.xz': bytes[g.id]!,
    marksInPack: utf8.encode(_marksLines(games)),
  };
  final tmp = File('$path.tmp');
  tmp.writeAsBytesSync(_zipBytes(files), flush: true);
  final back = _readZip(tmp.path);
  var ok = back != null && back.games.length == games.length && back.orphans.isEmpty;
  if (ok) {
    for (final g in games) {
      final f = back.archive.findFile('${g.id}.xz');
      if (f == null || (f.content as List<int>).length != bytes[g.id]!.length) ok = false;
    }
  }
  if (!ok) {
    try {
      tmp.deleteSync();
    } on Object {
      // bỏ qua
    }
    throw StateError('ghi lại gói $path không khớp');
  }
  tmp.renameSync(path);
  _packCache.remove(path);
}

/// Kết quả [mergePacks].
class MergeResult {
  /// Gói mới (null nếu không gom được gì).
  final String? path;

  /// Số gói đã gom (và đã xoá khỏi bộ nhớ), số ván và số dấu hiệu trong gói mới.
  final int packs, games, marks;

  /// Các gói KHÔNG gom và còn nguyên (hỏng, hoặc có tệp ván không có dấu hiệu).
  final List<String> skipped;
  const MergeResult(this.path, this.packs, this.games, this.marks, this.skipped);
}

String _stamp(DateTime t) {
  String two(int x) => x.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}${two(t.hour)}${two(t.minute)}${two(t.second)}';
}

/// GOM các gói [paths] (cùng thư mục `goi/` của [root]) thành MỘT gói mới `tt_gop_<giờ>.zip`: ván trùng mã chỉ giữ một bản (dấu
/// hiệu hợp lại, bỏ dấu hiệu trùng thế), rồi, SAU KHI đọc lại gói mới thấy đủ ván, mới xoá các gói cũ. Gói hỏng hoặc có tệp ván lạ
/// (không có dấu hiệu) được để nguyên và liệt vào [MergeResult.skipped]. Ít hơn hai gói dùng được thì không làm gì.
MergeResult mergePacks(String root, List<String> paths, {DateTime? now}) {
  final order = <String>[];
  final byId = <String, ThienTaiGame>{};
  final bytes = <String, List<int>>{};
  final used = <String>[];
  final skipped = <String>[];
  for (final p in paths) {
    final z = _readZip(p);
    if (z == null || z.orphans.isNotEmpty) {
      skipped.add(p);
      continue;
    }
    for (final g in z.games) {
      final data = z.archive.findFile('${g.id}.xz')!.content as List<int>;
      final old = byId[g.id];
      if (old == null) {
        order.add(g.id);
        byId[g.id] = g;
        bytes[g.id] = data;
      } else {
        final have = <String>{for (final m in old.marks) '${m.ply}|${m.nhan}'};
        final more = [for (final m in g.marks) if (have.add('${m.ply}|${m.nhan}')) m];
        if (more.isNotEmpty) {
          final all = [...old.marks, ...more]..sort((a, b) => a.ply.compareTo(b.ply));
          byId[g.id] = ThienTaiGame(g.id, old.info, all);
        }
      }
    }
    used.add(p);
  }
  if (used.length < 2) return MergeResult(null, 0, 0, 0, skipped);
  final dir = packDir(root);
  var out = '$dir/tt_gop_${_stamp(now ?? DateTime.now())}.zip';
  for (var k = 2; File(out).existsSync(); k++) {
    out = '$dir/tt_gop_${_stamp(now ?? DateTime.now())}_$k.zip';
  }
  final games = [for (final id in order) byId[id]!];
  _writePack(out, games, bytes);
  for (final p in used) {
    try {
      File(p).deleteSync();
    } on Object {
      // gói cũ còn lại (ván trùng với gói mới): lần gom sau gộp tiếp
    }
    _packCache.remove(p);
  }
  return MergeResult(out, used.length, games.length, games.fold(0, (a, g) => a + g.marks.length), skipped);
}

/// Ghi [ids] vào `da_xoa.txt` (mỗi dòng một mã): cửa sổ Termux không lưu lại các ván này nữa nếu chúng còn trên đường về.
void _tombstone(String root, Iterable<String> ids) {
  if (ids.isEmpty) return;
  final f = File('$root/$thienTaiFolder/$tombstoneName');
  f.parent.createSync(recursive: true);
  f.writeAsStringSync('${ids.join('\n')}\n', mode: FileMode.append, flush: true);
}

/// Mã các ván đã xoá trong app.
Set<String> deletedIds(String root) {
  try {
    return File(
      '$root/$thienTaiFolder/$tombstoneName',
    ).readAsLinesSync().map((l) => l.trim()).where((l) => l.isNotEmpty).toSet();
  } on Object {
    return {};
  }
}

/// XOÁ các ván [ids] khỏi gói [packPath] (ghi lại gói không có chúng; hết ván thì xoá luôn gói) và ghi vào da_xoa.txt. Trả số ván còn lại
/// trong gói (0 = gói đã bị xoá), hoặc -1 nếu không đọc được gói (khi đó không đổi gì).
int deleteGames(String root, String packPath, Set<String> ids) {
  final z = _readZip(packPath);
  if (z == null) return -1;
  final keep = [for (final g in z.games) if (!ids.contains(g.id)) g];
  final gone = [for (final g in z.games) if (ids.contains(g.id)) g.id];
  if (gone.isEmpty) return z.games.length;
  _tombstone(root, gone);
  if (keep.isEmpty) {
    File(packPath).deleteSync();
    _packCache.remove(packPath);
    return 0;
  }
  _writePack(packPath, keep, {for (final g in keep) g.id: z.archive.findFile('${g.id}.xz')!.content as List<int>});
  return keep.length;
}

/// XOÁ cả gói [packPath] (ghi mã các ván của nó vào da_xoa.txt). Gói không đọc được thì chỉ xoá tệp.
void deletePack(String root, String packPath) {
  final z = _readZip(packPath);
  if (z != null) _tombstone(root, z.games.map((g) => g.id));
  File(packPath).deleteSync();
  _packCache.remove(packPath);
}

/// Ghi `dau_hieu.json` vào [cacheDir] (thư mục bảng ván đã đổi): ván số i của `nguon.txt` -> dấu hiệu của nó. Màn xem ván đọc tệp này
/// ([readMarksCache]) để đánh dấu thế. Gọi sau khi đổi nguồn (ván trong bảng khớp `nguon.txt`).
void writeMarksCache(String cacheDir) {
  final src = File('$cacheDir/nguon.txt');
  if (!src.existsSync()) return;
  final packs = <String, Map<String, ThienTaiGame>>{};
  Map<String, ThienTaiGame> of(String path) => packs.putIfAbsent(path, () {
    final z = _readZip(path);
    return {if (z != null) for (final g in z.games) g.id: g};
  });
  final out = <String, dynamic>{};
  var i = 0;
  for (final l in src.readAsLinesSync().skip(1)) {
    if (l.isEmpty) continue;
    final k = l.lastIndexOf('\t');
    final path = l.substring(0, k), member = l.substring(k + 1);
    final g = member.isEmpty ? null : of(path)[_stem(member)];
    if (g != null) out['$i'] = g.toJson();
    i++;
  }
  final tmp = File('$cacheDir/$marksCacheName.tmp')..writeAsStringSync(jsonEncode(out), flush: true);
  tmp.renameSync('$cacheDir/$marksCacheName');
}

/// Dấu hiệu từng ván của bảng ván trong [dir] (số ván -> ván); rỗng nếu không có `dau_hieu.json`.
Map<int, ThienTaiGame> readMarksCache(String dir) {
  try {
    final f = File('$dir/$marksCacheName');
    if (!f.existsSync()) return const {};
    final j = jsonDecode(f.readAsStringSync());
    if (j is! Map) return const {};
    final out = <int, ThienTaiGame>{};
    j.forEach((k, v) {
      final i = int.tryParse('$k');
      final g = ThienTaiGame.fromJson(v);
      if (i != null && g != null) out[i] = g;
    });
    return out;
  } on Object {
    return const {};
  }
}

/// Số ván (thứ tự dòng của `nguon.txt`) của ván mã [id] trong bảng ván [cacheDir]; null nếu không có.
int? gameIndexIn(String cacheDir, String id) {
  try {
    var i = 0;
    for (final l in File('$cacheDir/nguon.txt').readAsLinesSync().skip(1)) {
      if (l.isEmpty) continue;
      final k = l.lastIndexOf('\t');
      if (k >= 0 && _stem(l.substring(k + 1)) == id) return i;
      i++;
    }
  } on Object {
    // không đọc được: mở ván đầu
  }
  return null;
}
