import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../data/game_library.dart' show groupSource;
import '../data/generation_cache.dart';
import '../data/thien_tai.dart';
import '../platform/android_paths.dart';
import 'kho_mang_screen.dart';
import 'thien_tai_screen.dart';

/// Màn hình đầu của app Android: các đời dữ liệu huấn luyện tìm thấy trên máy, bấm một đời để xem các ván trong đó.
/// Có hai kiểu dữ liệu do vòng lặp Termux ghi vào `Download/FairyZero`:
///  - vòng lặp theo đời (menu `v`): thư mục (hoặc gói zip) `games_genN`;
///  - vòng lặp LIÊN TỤC (menu `w`): nhiều gói nhỏ `goi/goi_<số thứ tự>_n<đời mạng>_<ván>_<thế>.zip`, mỗi gói chứa ván của
///    MỘT đời mạng (do vài máy Colab sinh liên tục), nên app gom các gói cùng `n<đời>` thành một "Đời N".
/// Lần đầu mỗi đời được đổi sang bảng ván (vài chục giây, có thanh tiến độ); các lần sau mở ngay.
class AndroidHome extends StatefulWidget {
  /// Màn hình xem ván của một đời dữ liệu đã đổi trong [cacheDir] (main.dart dựng BoardScreen); [gen] = đời mạng đã sinh
  /// dữ liệu đó (null nếu không biết), để màn xem chọn sẵn mạng cùng đời trong Kho mạng.
  /// [game] = số ván mở sẵn (thứ tự trong bảng ván của [cacheDir]); null = ván đầu.
  final Widget Function(String cacheDir, int? gen, {int? game}) openViewer;
  const AndroidHome({super.key, required this.openViewer});

  @override
  State<AndroidHome> createState() => _AndroidHomeState();
}

class _Source {
  final String name;
  final String path;
  final bool isZip;
  final int? games; // số ván (thư mục / nhóm gói); null với gói zip
  final DateTime modified;
  final int? gen;
  bool cached;
  final int? packages; // số gói của một đời trong goi/ (nhóm); null với nguồn khác
  _Source(
    this.name,
    this.path,
    this.isZip,
    this.games,
    this.modified,
    this.gen,
    this.cached, {
    this.packages,
  });

  String get title => gen != null && !isZip ? 'Đời $gen' : name;
}

class _AndroidHomeState extends State<AndroidHome> with WidgetsBindingObserver {
  String? _root; // thư mục chứa games_gen*
  String? _filesDir;
  bool _access = true;
  bool _loading = true;
  String? _error;
  List<_Source> _sources = [];

  /// Gói "thế thiên tài" (cửa sổ Termux fz -> b) đang có trong [_root]/thien_tai/goi; null = chưa có gì.
  ({int games, int hai, int mot, int packs})? _tt;

  /// Tên thư mục đệm của bảng ván các gói thế thiên tài đang mở (một thư mục dùng chung cho mọi lần mở).
  static const _ttCache = 'thien_tai';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Người dùng vừa gạt công tắc quyền trong Cài đặt rồi quay lại: quét lại.
    if (state == AppLifecycleState.resumed) _scan();
  }

  Future<void> _init() async {
    _filesDir = await AndroidPaths.externalFilesDir();
    final saved = _readSetting();
    final dl = await AndroidPaths.downloadDir();
    _root = saved ?? '${dl ?? '/storage/emulated/0/Download'}/FairyZero';
    await _scan();
  }

  File get _settingFile => File('$_filesDir/cau_hinh.txt');

  String? _readSetting() {
    try {
      final f = _settingFile;
      if (!f.existsSync()) return null;
      for (final l in f.readAsLinesSync()) {
        if (l.startsWith('goc=') && l.length > 4) return l.substring(4);
      }
    } on Exception {
      // dùng mặc định
    }
    return null;
  }

  String _cacheDirOf(String name) => '$_filesDir/xem/${cacheNameOf(name)}';

  /// Thư mục đệm của đời đang mở trong màn hình xem ván: không dọn dù nguồn vừa đổi (đang đọc nhật ký từ đó).
  String? _viewing;

  Future<void> _scan() async {
    final root = _root;
    if (root == null) return;
    // Thư mục nằm trong chỗ riêng của app (Android/data/<gói>) thì đọc được không cần quyền gì; ngoài đó (Download)
    // cần "Truy cập mọi tệp".
    final appDir = _filesDir == null ? null : File(_filesDir!).parent.path;
    final access =
        (appDir != null && root.startsWith(appDir)) ||
        await AndroidPaths.hasAllFilesAccess();
    final out = <_Source>[];
    String? err;
    ({int games, int hai, int mot, int packs})? tt;
    if (access) {
      try {
        tt = thienTaiSummary(root);
      } on Object {
        tt = null; // gói đang ghi dở / không đọc được: thẻ thế thiên tài lần quét sau
      }
      try {
        final dir = Directory(root);
        if (!dir.existsSync()) {
          err = 'Không có thư mục $root';
        } else {
          for (final e in dir.listSync(followLinks: false)) {
            final name = e.path.split('/').last;
            final m = RegExp(r'^games_gen(\d+)').firstMatch(name);
            final gen = m == null ? null : int.parse(m.group(1)!);
            if (e is Directory && gen != null) {
              final n = e
                  .listSync(followLinks: false)
                  .where((f) => f.path.endsWith('.xz'))
                  .length;
              if (n == 0) continue;
              out.add(
                _Source(
                  name,
                  e.path,
                  false,
                  n,
                  e.statSync().modified,
                  gen,
                  false,
                ),
              );
            } else if (e is File && e.path.endsWith('.zip') && gen != null) {
              out.add(
                _Source(
                  name,
                  e.path,
                  true,
                  null,
                  e.statSync().modified,
                  gen,
                  false,
                ),
              );
            }
          }
          _scanPackages(root, out);
        }
      } on Exception catch (e) {
        err = 'Không đọc được $root: $e';
      }
    }
    // Mới nhất trước: đời lớn hơn lên trên; cùng đời thì thư mục trước gói zip.
    out.sort((a, b) {
      final c = (b.gen ?? 0).compareTo(a.gen ?? 0);
      if (c != 0) return c;
      if (a.isZip != b.isZip) return a.isZip ? 1 : -1;
      return b.name.compareTo(a.name);
    });
    for (final s in out) {
      if (!s.isZip) s.cached = isCurrent(s.path, _cacheDirOf(s.name));
    }
    // Dọn bộ nhớ đệm của app: chỉ giữ đời còn nguồn và còn khớp nguồn (gói zip đơn không đo dấu vân tay nên giữ khi còn),
    // cộng đời đang xem. Chỉ dọn khi quét thành công: thư mục dữ liệu tạm không đọc được thì KHÔNG xoá gì.
    if (access && err == null && _filesDir != null) {
      final keep = <String>{
        for (final s in out)
          if (s.cached || s.isZip) cacheNameOf(s.name),
        if (_viewing != null) _viewing!.split('/').last,
        _ttCache, // bảng ván của các gói thế thiên tài (màn xem đang đọc từ đó)
      };
      purgeStaleCaches('$_filesDir/xem', keep);
    }
    if (!mounted) return;
    setState(() {
      _access = access;
      _sources = out;
      _tt = tt;
      _error = err;
      _loading = false;
    });
  }

  /// Màn quản lý gói "thế thiên tài": xem, gom, xoá gói / ván.
  Future<void> _openThienTaiScreen() async {
    final root = _root;
    if (root == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ThienTaiScreen(root: root, onOpen: _openThienTai, onChanged: _scan),
      ),
    );
    if (mounted) _scan();
  }

  /// Mở các gói thế thiên tài [files] ở màn xem ván: đổi sang bảng ván (có tiến độ), ghi dấu hiệu cạnh bảng, rồi mở [gameId] (hoặc
  /// ván đầu). Cả ván được xem, các thế có dấu hiệu được đánh dấu trên thanh nước đi.
  Future<void> _openThienTai(List<String> files, {String? gameId, required String title}) async {
    if (files.isEmpty) return;
    final cacheDir = _cacheDirOf(_ttCache);
    _viewing = cacheDir;
    try {
      final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ConvertDialog(source: groupSource(files), cacheDir: cacheDir, title: title),
      );
      if (ok != true || !mounted) return;
      writeMarksCache(cacheDir);
      int? gen;
      for (final f in files) {
        final gs = readPack(f)?.games;
        if (gs != null && gs.isNotEmpty) gen = gs.first.netGen;
        if (gen != null) break;
      }
      final game = gameId == null ? null : gameIndexIn(cacheDir, gameId);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => widget.openViewer(cacheDir, gen, game: game)),
      );
    } finally {
      _viewing = null;
    }
  }

  /// Gói của vòng lặp liên tục: `goi/goi_<số thứ tự>_n<đời mạng>_<số ván>_<số thế>.zip` (hoặc nằm thẳng trong [root] nếu
  /// người dùng trỏ app vào chính thư mục `goi`). Gom các gói cùng đời mạng thành một nguồn (nhóm tệp, xem
  /// [groupSource]); số ván lấy từ tên gói nên không phải mở gói để đếm.
  void _scanPackages(String root, List<_Source> out) {
    final re = RegExp(r'^goi_(\d+)_n(\d+)_(\d+)_(\d+)\.zip$');
    final byNet = <int, List<File>>{};
    final games = <int, int>{};
    final newest = <int, DateTime>{};
    for (final d in [Directory('$root/goi'), Directory(root)]) {
      if (!d.existsSync()) continue;
      for (final e in d.listSync(followLinks: false)) {
        if (e is! File) continue;
        final m = re.firstMatch(e.path.split('/').last);
        if (m == null) continue;
        final net = int.parse(m.group(2)!);
        byNet.putIfAbsent(net, () => []).add(e);
        games[net] = (games[net] ?? 0) + int.parse(m.group(3)!);
        final t = e.statSync().modified;
        if (newest[net] == null || t.isAfter(newest[net]!)) newest[net] = t;
      }
    }
    for (final net in byNet.keys) {
      final files = byNet[net]!.map((f) => f.path).toList()..sort();
      out.add(
        _Source(
          'goi_n$net',
          groupSource(files),
          false,
          games[net],
          newest[net]!,
          net,
          false,
          packages: files.length,
        ),
      );
    }
  }

  Future<void> _open(_Source s) async {
    final cacheDir = _cacheDirOf(s.name);
    // Từ lúc bắt đầu đổi đến lúc rời màn hình xem: một lần quét (vd khi app vừa quay lại) không được dọn thư mục đang dựng / đang đọc.
    _viewing = cacheDir;
    try {
      final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            _ConvertDialog(source: s.path, cacheDir: cacheDir, title: s.title),
      );
      if (ok != true || !mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => widget.openViewer(cacheDir, s.gen)),
      );
    } finally {
      _viewing = null;
    }
    if (mounted) _scan();
  }

  Future<void> _changeRoot() async {
    final ctl = TextEditingController(text: _root);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thư mục dữ liệu huấn luyện'),
        content: TextField(
          controller: ctl,
          decoration: const InputDecoration(
            helperText: 'Thư mục chứa các games_genN',
          ),
          autocorrect: false,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (v == null || v.isEmpty) return;
    try {
      _settingFile.writeAsStringSync('goc=$v\n');
    } on Exception {
      // vẫn dùng cho lần chạy này
    }
    setState(() {
      _root = v;
      _loading = true;
    });
    await _scan();
  }

  Future<void> _clearCache() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá bộ nhớ đệm?'),
        content: const Text(
          'Xoá bảng ván đã đổi của mọi đời (dữ liệu huấn luyện không bị động tới). Lần mở sau sẽ đổi lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final d = Directory('$_filesDir/xem');
      if (d.existsSync()) d.deleteSync(recursive: true);
    } on Exception {
      // bỏ qua
    }
    await _scan();
  }

  String _when(DateTime t) {
    String two(int x) => x.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF302E2B),
      appBar: AppBar(
        backgroundColor: const Color(0xFF262421),
        title: const Text('Xem ván huấn luyện'),
        actions: [
          IconButton(
            tooltip: 'Kho mạng',
            icon: const Icon(Icons.memory),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const KhoMangScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Quét lại',
            icon: const Icon(Icons.refresh),
            onPressed: _scan,
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'goc' ? _changeRoot() : _clearCache(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'goc', child: Text('Đổi thư mục dữ liệu')),
              PopupMenuItem(value: 'xoa', child: Text('Xoá bộ nhớ đệm')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Text(
                  _root ?? '',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
                const SizedBox(height: 8),
                if (!_access) _permissionCard(),
                if (_access && _error != null) _note(_error!),
                if (_access && _tt != null) _thienTaiTile(_tt!),
                if (_access && _error == null && _sources.isEmpty && _tt == null)
                  _note(
                    'Chưa thấy đời dữ liệu nào (games_genN, hoặc các gói goi/goi_*.zip của vòng lặp liên tục) '
                    'trong thư mục này. Vòng lặp Termux ghi vào Download/FairyZero; có thể đổi thư mục ở menu ⋮.',
                  ),
                for (final s in _sources) _tile(s),
              ],
            ),
    );
  }

  Widget _note(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(text, style: const TextStyle(color: Colors.orangeAccent)),
  );

  Widget _permissionCard() => Card(
    color: const Color(0xFF4A3B1A),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cần quyền truy cập tệp',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 6),
          const Text(
            'Dữ liệu huấn luyện do Termux ghi trong bộ nhớ chung; Android chỉ cho app đọc khi bạn bật '
            '"Cho phép truy cập mọi tệp" cho app này (một lần). Bật xong, quay lại app.',
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: AndroidPaths.requestAllFilesAccess,
            child: const Text('Mở cài đặt quyền'),
          ),
        ],
      ),
    ),
  );

  /// Thẻ "Thế thiên tài": các ván có nước thiên tài (!!) / nước hay (!) do cửa sổ Termux fz -> b tải về.
  Widget _thienTaiTile(({int games, int hai, int mot, int packs}) t) => Card(
    color: const Color(0xFF3F3A2A),
    child: ListTile(
      leading: const Icon(Icons.auto_awesome, size: 32, color: Color(0xFFFFD54F)),
      title: const Text('Thế thiên tài', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      subtitle: Text('${t.games} ván · ${t.hai} !! · ${t.mot} ! · ${t.packs} gói'),
      trailing: const Icon(Icons.chevron_right),
      onTap: _openThienTaiScreen,
    ),
  );

  Widget _tile(_Source s) {
    final sub = s.isZip
        ? 'gói zip · ${_when(s.modified)}'
        : '${s.games} ván${s.packages != null ? ' · ${s.packages} gói' : ''} · ${_when(s.modified)}${s.cached ? ' · đã đổi' : ''}';
    return Card(
      color: const Color(0xFF3A3835),
      child: ListTile(
        leading: Icon(
          s.isZip ? Icons.folder_zip_outlined : Icons.folder_outlined,
          size: 32,
        ),
        title: Text(
          s.title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(sub),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(s),
      ),
    );
  }
}

/// Hộp thoại tiến độ: đổi nguồn sang bảng ván (nếu chưa có hoặc nguồn đã đổi), rồi đóng với `true`.
class _ConvertDialog extends StatefulWidget {
  final String source;
  final String cacheDir;
  final String title;
  const _ConvertDialog({
    required this.source,
    required this.cacheDir,
    required this.title,
  });

  @override
  State<_ConvertDialog> createState() => _ConvertDialogState();
}

class _ConvertDialogState extends State<_ConvertDialog> {
  StreamSubscription<ConvertEvent>? _sub;
  int _done = 0;
  int _total = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sub = convert(widget.source, widget.cacheDir).listen((e) {
      if (!mounted) return;
      if (e.error != null) {
        setState(() => _error = e.error);
      } else if (e.finished) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _done = e.done;
          _total = e.total;
        });
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _total > 0 ? _done / _total : null;
    return AlertDialog(
      title: Text(widget.title),
      content: _error != null
          ? SingleChildScrollView(
              child: Text(
                _error!,
                style: const TextStyle(color: Colors.orangeAccent),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _total == 0
                      ? 'Đang đọc danh sách ván…'
                      : 'Đang đổi sang bảng ván: $_done / $_total',
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: p),
                const SizedBox(height: 8),
                const Text(
                  'Chỉ làm một lần cho mỗi đời dữ liệu.',
                  style: TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(_error != null ? 'Đóng' : 'Huỷ'),
        ),
      ],
    );
  }
}
