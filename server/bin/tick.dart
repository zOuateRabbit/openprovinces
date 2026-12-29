import 'dart:io';

import 'package:server/server.dart';

/// One tick: `dart run server:tick <matches folder> [--maps <maps folder>]`.
/// Advances every match in the folder and prints a line for each. Exits
/// with 1 if one failed, 64 on a wrong command line.
void main(List<String> args) {
  final rest = [...args];
  var maps = '../app/assets/maps';
  final at = rest.indexOf('--maps');
  if (at >= 0) {
    if (at + 1 >= rest.length) return _usage();
    maps = rest[at + 1];
    rest.removeRange(at, at + 2);
  }
  if (rest.length != 1) return _usage();
  final matches = Directory(rest.single);
  if (!matches.existsSync()) {
    stderr.writeln('No folder ${matches.path}');
    exitCode = 64;
    return;
  }
  final results = tickFolder(matches, Directory(maps), DateTime.now().toUtc());
  for (final r in results) {
    if (r.error != null) {
      stderr.writeln('${r.file}: ${r.error}');
      exitCode = 1;
    } else {
      stdout.writeln('${r.file}: ${_time(r.from!)} -> ${_time(r.to!)}');
    }
  }
}

void _usage() {
  stderr.writeln(
    'Usage: dart run server:tick <matches folder> '
    '[--maps <maps folder>]',
  );
  exitCode = 64;
}

/// "1914-06-03 08:12", a story time.
String _time(DateTime t) =>
    t.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
