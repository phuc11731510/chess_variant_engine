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
    final o = _opts(LaunchConfig.playUciOptions);
    expect(o['Temperature'], '0');
    expect(o['noise-epsilon'], '0');
    expect(o['ReuseTree'], 'true');
    expect(o['cpuct'], '1.5');
    expect(o['PolicySoftmaxTemp'], '1.0');
    final c = DesktopSettings(plWhite: false, plMode: ThinkMode.time, plMs: 3000).playConfig(engine: 'e', model: 'm');
    expect((c.humanPlaysWhite, c.selfPlay, c.movetimeMs, c.visits), (false, false, 3000, null));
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
}
