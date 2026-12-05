import 'dart:io';

import 'package:fairyzero_gui/config/desktop_settings.dart';
import 'package:fairyzero_gui/config/launch_config.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, String> _opts(List<(String, String)> l) => {for (final (k, v) in l) k: v};

void main() {
  test('mặc định xem tự đấu: 8000 lượt, T 0,5, bỏ nước kém quá 70,44 Elo, không nhiễu, thế ngẫu nhiên', () {
    final s = DesktopSettings();
    expect((s.spMode, s.spVisits, s.spTemperature, s.spEloCutoff, s.spNoise, s.spRandomStart),
        (ThinkMode.visits, 8000, 0.5, 70.44, false, true));
    final c = s.selfPlayConfig(engine: 'e.exe', model: 'm.onnx', startFen: 'F', logDir: 'L');
    final o = _opts(c.selfPlayUciOptions);
    expect(c.visits, 8000);
    expect(c.movetimeMs, isNull);
    expect(o['Temperature'], '500');
    expect(o['TempCutoffPly'], '0');
    expect(o['TempEloCutoff'], '70.44');
    expect(o['noise-epsilon'], '0', reason: 'nhiễu tắt');
    expect((c.startFen, c.logDir, c.provider), ('F', 'L', 'dml'));
  });

  test('bật nhiễu / theo thời gian / tắt ngưỡng Elo', () {
    final s = DesktopSettings(spNoise: true, spMode: ThinkMode.time, spMs: 2500, spEloCutoff: 0, spTemperature: 0);
    final c = s.selfPlayConfig(engine: 'e', model: 'm');
    final o = _opts(c.selfPlayUciOptions);
    expect(o['noise-epsilon'], '0.25');
    expect(o['TempEloCutoff'], '0.0');
    expect(o['Temperature'], '0');
    expect((c.visits, c.movetimeMs), (null, 2500));
  });

  test('chơi với máy: tham số như sinh dữ liệu, nhưng nhiệt độ 0, không nhiễu, giữ cây', () {
    final o = _opts(DesktopSettings().playConfig(engine: 'e', model: 'm').playUciOptions);
    expect(o['Temperature'], '0');
    expect(o['noise-epsilon'], '0');
    expect(o['ReuseTree'], 'true');
    expect(o['cpuct'], '1.5');
    expect(o['PolicySoftmaxTemp'], '1.0');
    final c = DesktopSettings(plWhite: false, plMode: ThinkMode.time, plMs: 3000).playConfig(engine: 'e', model: 'm');
    expect((c.humanPlaysWhite, c.selfPlay, c.movetimeMs, c.visits), (false, false, 3000, null));
    final legacy = _opts(LaunchConfig.fromArgs(['--visits', '50']).playUciOptions);
    expect((legacy['Temperature'], legacy['noise-epsilon']), ('0', '0'), reason: 'cờ dòng lệnh cũ: vẫn nước tốt nhất, không nhiễu');
  });

  test('chơi với máy: tự đặt nhiệt độ, ngưỡng Elo 50, nhiễu', () {
    final s = DesktopSettings(plTemperature: 0.3, plEloCutoff: 50, plNoise: true);
    final o = _opts(s.playConfig(engine: 'e', model: 'm').playUciOptions);
    expect((o['Temperature'], o['TempEloCutoff'], o['noise-epsilon'], o['ReuseTree']), ('300', '50.0', '0.25', 'true'));
    final r = DesktopSettings.fromJson(s.toJson());
    expect((r.plTemperature, r.plEloCutoff, r.plNoise), (0.3, 50.0, true));
    final d = DesktopSettings();
    expect((d.plTemperature, d.plEloCutoff, d.plNoise), (0.0, 70.44, false));
  });

  test('JSON: lưu rồi đọc lại; khoá thiếu / sai kiểu giữ mặc định', () {
    final dir = Directory.systemTemp.createTempSync('fz_cai_dat');
    final p = '${dir.path}${Platform.pathSeparator}cai_dat.json';
    DesktopSettings(provider: 'cpu', netGen: 249, spVisits: 3000, spEloCutoff: 50, plWhite: false).save(p);
    final r = DesktopSettings.load(p);
    expect((r.provider, r.netGen, r.spVisits, r.spEloCutoff, r.plWhite), ('cpu', 249, 3000, 50.0, false));
    final bad = DesktopSettings.fromJson({'provider': 'tpu', 'spVisits': -5, 'spMode': 'xyz', 'spNoise': 'co'});
    expect((bad.provider, bad.spVisits, bad.spMode, bad.spNoise), ('dml', 8000, ThinkMode.visits, false));
    File(p).writeAsStringSync('{hỏng');
    expect(DesktopSettings.load(p).spVisits, 8000);
    dir.deleteSync(recursive: true);
  });

  test('kiểu thế khởi đầu: 3 loại, đọc được cài đặt cũ chỉ có spStartCu/plStartCu', () {
    final s = DesktopSettings(spStartKind: StartKind.moiMa, plStartKind: StartKind.cu);
    final j = s.toJson();
    expect((j['spStartKind'], j['spStartCu'], j['plStartKind'], j['plStartCu']),
        ('moiMa', false, 'cu', true));
    final r = DesktopSettings.fromJson(j);
    expect((r.spStartKind, r.plStartKind), (StartKind.moiMa, StartKind.cu));
    final old = DesktopSettings.fromJson({'spStartCu': true, 'plStartCu': false});
    expect((old.spStartKind, old.plStartKind), (StartKind.cu, StartKind.moi));
  });

  test('cờ dòng lệnh --elo-cutoff / --no-noise / --log-dir', () {
    final c = LaunchConfig.fromArgs(['--self-play', '--elo-cutoff', '40', '--no-noise', '--log-dir', 'X']);
    final o = _opts(c.selfPlayUciOptions);
    expect((o['TempEloCutoff'], o['noise-epsilon'], c.logDir), ('40.0', '0', 'X'));
    final d = _opts(LaunchConfig.fromArgs(['--self-play']).selfPlayUciOptions);
    expect((d['TempEloCutoff'], d['noise-epsilon']), ('70.44', '0.25'), reason: 'mặc định như sinh dữ liệu');
  });

  test('RepoPaths.detect: đi ngược lên tới thư mục có custom_engine/ và gui/', () {
    final root = Directory.systemTemp.createTempSync('fz_repo');
    final sep = Platform.pathSeparator;
    Directory('${root.path}${sep}custom_engine').createSync();
    final deep = Directory('${root.path}${sep}gui${sep}build${sep}windows${sep}x64${sep}runner${sep}Release')
      ..createSync(recursive: true);
    final r = RepoPaths.detect(deep.path)!;
    expect(Directory(r.root).absolute.path, root.absolute.path);
    expect(r.engine.endsWith('custom_engine${sep}build-dml${sep}custom_engine.exe'), isTrue);
    expect(RepoPaths.detect(Directory.systemTemp.path), isNull);
    root.deleteSync(recursive: true);
  });

  test('nâng cao: mặc định = tham số lúc sinh dữ liệu; tự đấu không giữ cây, có giới hạn 400; chơi giữ cây', () {
    final sp = _opts(SearchParams.selfPlay().uciOptions(noise: true));
    final train = _opts(LaunchConfig.trainingUciOptions);
    for (final k in ['cpuct', 'cpuct-factor', 'PolicySoftmaxTemp', 'fpu-value', 'noise-epsilon', 'noise-alpha',
        'nn-cache-size', 'ReuseTree', 'two-fold-draws', 'sticky-endgames']) {
      expect(double.tryParse(sp[k]!) ?? sp[k], double.tryParse(train[k]!) ?? train[k], reason: k);
    }
    expect(sp.containsKey('minibatch-size') || sp.containsKey('FixedBatch'), isFalse, reason: 'trống = tự động');
    expect(_opts(SearchParams.selfPlay().uciOptions(noise: false))['noise-epsilon'], '0');
    expect(SearchParams.selfPlay().maxPlies, 400);
    expect((SearchParams.play().reuseTree, SearchParams.play().maxPlies), (true, 0));
  });

  test('nâng cao: lưu / đọc lại, tuỳ chọn UCI khác, đi vào cấu hình engine sau cùng', () {
    final s = DesktopSettings();
    s.spAdv
      ..cpuct = 2.0
      ..fpuValue = -0.3
      ..minibatch = 48
      ..maxPlies = 300
      ..extra = 'MovesLeftMaxEffect = 0.05\r\n# ghi chú\n\nsmart-pruning-factor=0';
    s.plAdv.nnCache = 500000;
    final r = DesktopSettings.fromJson(s.toJson());
    expect((r.spAdv.cpuct, r.spAdv.fpuValue, r.spAdv.minibatch, r.spAdv.maxPlies, r.spAdv.fixedBatch),
        (2.0, -0.3, 48, 300, null));
    expect(r.plAdv.nnCache, 500000);
    expect(r.spAdv.extraOptions, [('MovesLeftMaxEffect', '0.05'), ('smart-pruning-factor', '0')]);
    final c = r.selfPlayConfig(engine: 'e', model: 'm');
    final o = _opts(c.extraUciOptions);
    expect((o['cpuct'], o['fpu-value'], o['minibatch-size'], o['MovesLeftMaxEffect'], c.maxPlies),
        ('2.0', '-0.3', '48', '0.05', 300));
    expect(_opts(r.playConfig(engine: 'e', model: 'm').extraUciOptions)['nn-cache-size'], '500000');
    final old = DesktopSettings.fromJson({'spVisits': 100});
    expect((old.spAdv.cpuct, old.plAdv.reuseTree), (1.5, true), reason: 'tệp cũ chưa có phần nâng cao');
  });
}
