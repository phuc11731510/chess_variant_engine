import 'dart:io';

import 'package:flutter/material.dart';

import '../data/thien_tai.dart';

/// Màn hình quản lý các gói "thế thiên tài" tải về từ cửa sổ Termux `fz` -> b (`<gốc>/thien_tai/goi/tt_*.zip`): mỗi gói là các
/// ván cờ ĐẦY ĐỦ có thế `!!` (nước thiên tài) / `!` (nước hay). Ở đây xem tất cả hoặc một vài gói, mở một ván cụ thể, GOM các gói
/// thành một gói (gói mới ghi trên bộ nhớ, đọc lại kiểm đủ ván rồi mới xoá các gói cũ), xoá gói, xoá từng ván (ghi vào
/// `da_xoa.txt` để cửa sổ Termux không lưu lại ván đó nữa).
class ThienTaiScreen extends StatefulWidget {
  /// Thư mục dữ liệu (chứa `thien_tai/goi`).
  final String root;

  /// Mở các gói [files] ở màn xem ván; [gameId] (nếu có) là ván mở sẵn.
  final Future<void> Function(List<String> files, {String? gameId, required String title}) onOpen;

  /// Gọi sau mỗi lần đổi tệp (gom, xoá): màn hình đầu quét lại.
  final VoidCallback? onChanged;

  const ThienTaiScreen({super.key, required this.root, required this.onOpen, this.onChanged});

  @override
  State<ThienTaiScreen> createState() => _ThienTaiScreenState();
}

class _ThienTaiScreenState extends State<ThienTaiScreen> {
  List<ThienTaiPack> _packs = [];
  List<String> _broken = [];
  final Set<String> _sel = {};
  bool _loading = true;
  bool _busy = false;
  String? _msg;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    // Nhường một khung hình để vòng quay hiện ra trước khi đọc các gói.
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final broken = <String>[];
    final packs = listPacks(widget.root, broken: broken);
    if (!mounted) return;
    setState(() {
      _packs = packs;
      _broken = broken;
      final keep = {for (final k in packs) if (_sel.any((p) => _same(k.path, p))) k.path};
      _sel
        ..clear()
        ..addAll(keep);
      _loading = false;
    });
  }

  /// Hai đường dẫn cùng một tệp (dấu gạch chéo xuôi / ngược của Windows không tính là khác).
  static bool _same(String a, String b) => a.replaceAll(r'\', '/') == b.replaceAll(r'\', '/');

  int get _games => _packs.fold(0, (a, p) => a + p.games.length);
  int get _hai => _packs.fold(0, (a, p) => a + p.brilliantCount);
  int get _mot => _packs.fold(0, (a, p) => a + p.goodCount);

  String _when(DateTime t) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}';
  }

  String _size(int b) => b >= 1 << 20 ? '${(b / (1 << 20)).toStringAsFixed(1)} MB' : '${(b / 1024).toStringAsFixed(0)} KB';

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _run(String doing, void Function() job) async {
    setState(() {
      _busy = true;
      _msg = doing;
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    try {
      job();
    } on Object catch (e) {
      _msg = 'Lỗi: $e';
    }
    widget.onChanged?.call();
    await _reload();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _merge() async {
    final files = _sel.toList()..sort();
    final games = _packs.where((p) => _sel.contains(p.path)).fold(0, (a, p) => a + p.games.length);
    final ok = await _confirm(
      'Gom ${files.length} gói?',
      'Tạo MỘT gói mới chứa $games ván của các gói đã chọn (ván trùng chỉ giữ một bản). Gói mới được ghi và đọc lại kiểm đủ ván; '
      'chỉ khi đó ${files.length} gói cũ mới bị xoá khỏi bộ nhớ.',
      'Gom',
    );
    if (!ok) return;
    await _run('Đang gom ${files.length} gói…', () {
      final r = mergePacks(widget.root, files);
      _sel.clear();
      if (r.path == null) {
        _msg = 'Không gom được: cần ít nhất hai gói đọc được${r.skipped.isEmpty ? '' : ' (${r.skipped.length} gói để nguyên)'}.';
      } else {
        _sel.add(r.path!);
        _msg =
            'Đã gom ${r.packs} gói thành ${r.path!.split(RegExp(r'[\\/]')).last}: ${r.games} ván, ${r.marks} dấu hiệu'
            '${r.skipped.isEmpty ? '' : ' · ${r.skipped.length} gói không gom được, để nguyên'}.';
      }
    });
  }

  Future<void> _deleteSelected() async {
    final files = _sel.toList();
    final games = _packs.where((p) => _sel.contains(p.path)).fold(0, (a, p) => a + p.games.length);
    final ok = await _confirm(
      'Xoá ${files.length} gói?',
      'Xoá hẳn $games ván của các gói đã chọn khỏi bộ nhớ (không khôi phục được). Cửa sổ Termux sẽ không lưu lại các ván này nữa.',
      'Xoá',
    );
    if (!ok) return;
    await _run('Đang xoá…', () {
      for (final p in files) {
        deletePack(widget.root, p);
      }
      _sel.clear();
      _msg = 'Đã xoá ${files.length} gói.';
    });
  }

  Future<void> _deleteGame(ThienTaiPack p, ThienTaiGame g) async {
    final ok = await _confirm(
      'Xoá ván ${gameLabel(g.id)}?',
      'Xoá hẳn ván này (${g.marks.length} dấu hiệu) khỏi gói ${p.name}. Không khôi phục được.',
      'Xoá',
    );
    if (!ok) return;
    await _run('Đang xoá ván…', () {
      final left = deleteGames(widget.root, p.path, {g.id});
      _msg = left < 0
          ? 'Không đọc được gói ${p.name}: chưa xoá gì.'
          : left == 0
          ? 'Đã xoá ván; gói ${p.name} hết ván nên đã bị xoá.'
          : 'Đã xoá ván ${gameLabel(g.id)}.';
    });
  }

  Future<void> _open(List<String> files, {String? gameId, required String title}) async {
    await widget.onOpen(files, gameId: gameId, title: title);
    if (mounted) _reload();
  }

  Widget _gameRow(ThienTaiPack p, ThienTaiGame g) {
    final hai = g.brilliantCount, mot = g.goodCount;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.only(left: 56, right: 4),
      title: Row(
        children: [
          Text(gameLabel(g.id), style: const TextStyle(fontFamily: 'Consolas', fontSize: 13)),
          const SizedBox(width: 8),
          if (hai > 0)
            Text('!!×$hai', style: const TextStyle(color: Color(0xFFFFD54F), fontWeight: FontWeight.bold, fontSize: 13)),
          if (hai > 0 && mot > 0) const SizedBox(width: 4),
          if (mot > 0)
            Text('!×$mot', style: const TextStyle(color: Color(0xFF4DD0E1), fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
      subtitle: Text(
        '${g.result.isEmpty ? '' : '${g.result} · '}${g.plies} nửa nước'
        '${g.netGen == null ? '' : ' · mạng gen${g.netGen}'}${g.mode.isEmpty ? '' : ' · bộ ${g.mode}'}'
        '${g.threshold == null ? '' : ' · G ≥ ${g.threshold!.toStringAsFixed(g.threshold! == g.threshold!.roundToDouble() ? 0 : 2)}'}',
        style: const TextStyle(fontSize: 11, color: Colors.white54),
      ),
      trailing: IconButton(
        tooltip: 'Xoá ván này',
        icon: const Icon(Icons.delete_outline, size: 20),
        onPressed: _busy ? null : () => _deleteGame(p, g),
      ),
      onTap: _busy ? null : () => _open([p.path], gameId: g.id, title: 'Ván ${gameLabel(g.id)}'),
    );
  }

  Widget _packCard(ThienTaiPack p) {
    final checked = _sel.contains(p.path);
    return Card(
      color: const Color(0xFF3A3835),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Checkbox(
          value: checked,
          onChanged: _busy ? null : (v) => setState(() => v == true ? _sel.add(p.path) : _sel.remove(p.path)),
        ),
        title: Text(p.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        subtitle: Text(
          '${p.games.length} ván · ${p.brilliantCount} !! · ${p.goodCount} ! · ${_size(p.size)} · ${_when(p.modified)}',
          style: const TextStyle(fontSize: 12),
        ),
        children: [
          for (final g in p.games) _gameRow(p, g),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _busy ? null : () => _open([p.path], title: p.name),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Xem cả gói'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _packs.map((p) => p.path).toList();
    final sel = _packs.where((p) => _sel.contains(p.path)).toList();
    return Scaffold(
      backgroundColor: const Color(0xFF302E2B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262421),
        title: const Text('Thế thiên tài'),
        actions: [
          IconButton(tooltip: 'Đọc lại', icon: const Icon(Icons.refresh), onPressed: _busy ? null : _reload),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  '${widget.root}/$thienTaiFolder/goi',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 6),
                Text(
                  _packs.isEmpty
                      ? 'Chưa có gói nào. Cửa sổ Termux `fz` -> b tìm ván có thế thiên tài / nước hay rồi tải về đây.'
                      : '${_packs.length} gói · $_games ván · $_hai thế !! (nước thiên tài) · $_mot thế ! (nước hay)',
                  style: const TextStyle(fontSize: 14),
                ),
                if (_packs.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Mở một ván để xem cả ván; thế có dấu hiệu được viền vàng (!!) hoặc xanh (!) trên thanh nước đi, nước được gắn dấu hiệu '
                    'được ghi bằng chữ ngay dưới bàn.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _open(all, title: 'Thế thiên tài'),
                        icon: const Icon(Icons.play_arrow),
                        label: Text('Xem tất cả ($_games ván)'),
                      ),
                      OutlinedButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                if (_sel.length == _packs.length) {
                                  _sel.clear();
                                } else {
                                  _sel.addAll(all);
                                }
                              }),
                        child: Text(_sel.length == _packs.length ? 'Bỏ chọn hết' : 'Chọn hết'),
                      ),
                      if (sel.isNotEmpty)
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () => _open(
                                  sel.map((p) => p.path).toList(),
                                  title: sel.length == 1 ? sel.first.name : '${sel.length} gói đã chọn',
                                ),
                          child: Text('Xem ${sel.length} gói đã chọn'),
                        ),
                      if (sel.length >= 2)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _merge,
                          icon: const Icon(Icons.merge_type),
                          label: Text('Gom ${sel.length} gói'),
                        ),
                      if (sel.isNotEmpty)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _deleteSelected,
                          icon: const Icon(Icons.delete_outline),
                          label: Text('Xoá ${sel.length} gói'),
                        ),
                    ],
                  ),
                ],
                if (_busy) const Padding(padding: EdgeInsets.only(top: 10), child: LinearProgressIndicator()),
                if (_msg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_msg!, style: const TextStyle(color: Colors.lightGreenAccent, fontSize: 13)),
                  ),
                if (_broken.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '${_broken.length} gói đọc lỗi (đang ghi dở hoặc hỏng): ${_broken.map((p) => p.split(RegExp(r'[\\/]')).last).join(', ')}',
                      style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 10),
                for (final p in _packs) _packCard(p),
              ],
            ),
    );
  }
}

/// Tên ngắn của một ván thế thiên tài: mã ván `<MMDDhhmmss>-<số>` -> `MMDD-số`; mã lạ giữ nguyên.
String gameLabel(String id) {
  final m = RegExp(r'^(\d{4})\d{6}-(\d+)$').firstMatch(id);
  return m == null ? id : '${m.group(1)}-${int.parse(m.group(2)!)}';
}

/// Số thế thiên tài / nước hay và số ván của các gói trong [root] (null nếu thư mục chưa có gì): cho thẻ ở màn hình đầu.
({int games, int hai, int mot, int packs})? thienTaiSummary(String root) {
  if (!Directory(packDir(root)).existsSync()) return null;
  final ps = listPacks(root);
  if (ps.isEmpty) return null;
  return (
    games: ps.fold(0, (a, p) => a + p.games.length),
    hai: ps.fold(0, (a, p) => a + p.brilliantCount),
    mot: ps.fold(0, (a, p) => a + p.goodCount),
    packs: ps.length,
  );
}
