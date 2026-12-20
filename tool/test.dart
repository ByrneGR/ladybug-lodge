// Runs the tests quickly: `dart tool/test.dart` (any arguments go on to
// `flutter test`, so `dart tool/test.dart --name ball` works).
//
// `flutter test` compiles its test files one after another, about a second
// each, while it runs the ones compiled; with a hundred files the compiling
// is most of the wait. So this writes a few bundles (`test_bundles/`, not
// kept in git), each importing a share of `test/`'s files and running their
// `main`s, and runs those: a dozen compiles instead of a hundred, run side by
// side. It balances the bundles by how long each file took last time
// (`.dart_tool/test_times.json`, kept from each run), or by its size if it
// hasn't run yet.
//
// Each file in a bundle still starts as it would alone: every switch tests
// set is put back to its default before its `main` declares its tests, and
// what its `main` set is put back before its tests run, with fresh Flame
// image caches (`test/flutter_test_config.dart`'s `startTestFile`). Run a file by itself
// with `flutter test test/<file>_test.dart`, as ever.

import 'dart:convert';
import 'dart:io';

const bundleCount = 12;
const bundleDir = 'test_bundles';
const timesFile = '.dart_tool/test_times.json';

Future<void> main(List<String> args) async {
  final root = File.fromUri(Platform.script).parent.parent;
  Directory.current = root;
  final files =
      Directory('test')
          .listSync(recursive: true)
          .whereType<File>()
          .map((f) => f.path.replaceAll(r'\', '/'))
          .where((p) => p.endsWith('_test.dart'))
          .toList()
        ..sort();
  final times = _readTimes();
  final bundles = _balance(files, times);
  _write(bundles);

  final flutter = Platform.isWindows ? 'flutter.bat' : 'flutter';
  final run = await Process.start(flutter, [
    'test',
    '--reporter',
    'json',
    ...args,
    bundleDir,
  ]);
  stderr.addStream(run.stderr);
  final took = <String, int>{};
  final failed = <String>[];
  var passed = 0, skipped = 0;
  final names = <int, String>{}, starts = <int, int>{};
  await for (final line
      in run.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    final Map<String, dynamic> e;
    try {
      e = jsonDecode(line) as Map<String, dynamic>;
    } on FormatException {
      stdout.writeln(line);
      continue;
    }
    switch (e['type']) {
      case 'testStart':
        final test = e['test'] as Map<String, dynamic>;
        names[test['id'] as int] = test['name'] as String;
        starts[test['id'] as int] = e['time'] as int;
      case 'print':
        stdout.writeln(e['message']);
      case 'error':
        final name = names[e['testID']] ?? '';
        stdout
          ..writeln('\n✗ $name')
          ..writeln(e['error'])
          ..writeln(e['stackTrace']);
      case 'testDone':
        final id = e['testID'] as int;
        final name = names[id] ?? '';
        if (e['hidden'] == true) {
          if (e['result'] != 'success') failed.add(name);
          continue;
        }
        if (e['skipped'] == true) {
          skipped++;
        } else if (e['result'] == 'success') {
          passed++;
        } else {
          failed.add(name);
        }
        final file = name.split(' ').first;
        took[file] = (took[file] ?? 0) + (e['time'] as int) - (starts[id] ?? 0);
    }
  }
  final code = await run.exitCode;
  if (took.isNotEmpty && failed.isEmpty) {
    File(timesFile).writeAsStringSync(jsonEncode(took));
  }
  stdout.writeln(
    '\n$passed passed${skipped > 0 ? ', $skipped skipped' : ''}'
    '${failed.isEmpty ? '' : ', ${failed.length} failed:'}',
  );
  for (final f in failed) {
    stdout.writeln('  $f');
  }
  exit(code);
}

Map<String, int> _readTimes() {
  try {
    return (jsonDecode(File(timesFile).readAsStringSync()) as Map)
        .cast<String, int>();
  } on Object {
    return {};
  }
}

/// [files] split into [bundleCount] bundles of about the same time, the
/// slowest first into whichever bundle has the least so far.
List<List<String>> _balance(List<String> files, Map<String, int> times) {
  // A file with no time yet: about a second per 15 KB.
  int cost(String f) => times[_label(f)] ?? (File(f).lengthSync() / 15).round();
  final bundles = [for (var i = 0; i < bundleCount; i++) <String>[]];
  final load = List.filled(bundleCount, 0);
  for (final f in [...files]..sort((a, b) => cost(b) - cost(a))) {
    var least = 0;
    for (var i = 1; i < bundleCount; i++) {
      if (load[i] < load[least]) least = i;
    }
    bundles[least].add(f);
    load[least] += cost(f) + 1;
  }
  return [
    for (final b in bundles)
      if (b.isNotEmpty) b..sort(),
  ];
}

/// The group a test file's tests run in: its path under `test/`.
String _label(String file) => file.substring('test/'.length);

void _write(List<List<String>> bundles) {
  final dir = Directory(bundleDir);
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync();
  File('$bundleDir/flutter_test_config.dart').writeAsStringSync(
    "export '../test/flutter_test_config.dart' show testExecutable;\n",
  );
  for (final (i, files) in bundles.indexed) {
    final out = StringBuffer()
      ..writeln('// Written by tool/test.dart; not kept in git.')
      ..writeln('// ignore_for_file: directives_ordering')
      ..writeln("import 'package:flutter_test/flutter_test.dart';")
      ..writeln("import '../test/flutter_test_config.dart';");
    for (final (k, f) in files.indexed) {
      out.writeln("import '../$f' as t$k;");
    }
    out.writeln('\nvoid main() {');
    for (final (k, f) in files.indexed) {
      out
        ..writeln("  group('${_label(f)}', () {")
        ..writeln('    resetTestSwitches();')
        ..writeln('    t$k.main();')
        ..writeln('    final set = TestSwitches.now();')
        ..writeln('    setUpAll(() => startTestFile(set));')
        ..writeln('  });');
    }
    out.writeln('}');
    File('$bundleDir/bundle_${i}_test.dart').writeAsStringSync('$out');
  }
}
