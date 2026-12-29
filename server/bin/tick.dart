import 'dart:io';

import 'package:server/server.dart';
import 'package:server/src/command_line.dart';

/// One tick, of the matches in the database or in a folder:
/// `dart run server:tick --db [--maps <maps folder>]` (the database's URL
/// in OPENPROVINCES_DATABASE_URL) or
/// `dart run server:tick <matches folder> [--maps <maps folder>]`.
/// Advances every running match and prints a line for each. Exits with 1
/// if one failed, 64 on a wrong command line.
Future<void> main(List<String> args) async {
  final rest = [...args];
  final maps = takeOption(rest, '--maps', defaultMaps);
  final db = takeFlag(rest, '--db');
  if (maps == null || rest.length != (db ? 0 : 1)) return _usage();
  final now = DateTime.now().toUtc();

  final List<TickResult> results;
  if (db) {
    final connection = await openDatabase();
    if (connection == null) {
      exitCode = 64;
      return;
    }
    try {
      results = await tickDatabase(connection, mapReader(Directory(maps)), now);
    } finally {
      await connection.close();
    }
  } else {
    final matches = Directory(rest.single);
    if (!matches.existsSync()) {
      stderr.writeln('No folder ${matches.path}');
      exitCode = 64;
      return;
    }
    results = tickFolder(matches, Directory(maps), now);
  }

  for (final r in results) {
    if (r.error != null) {
      stderr.writeln('${r.name}: ${r.error}');
      exitCode = 1;
    } else {
      final orders = r.applied + r.rejected;
      stdout.writeln(
        '${r.name}: ${storyTime(r.from!)} -> ${storyTime(r.to!)}'
        '${orders == 0 ? '' : ', $orders order${orders == 1 ? '' : 's'}'}'
        '${r.rejected == 0 ? '' : ', ${r.rejected} rejected'}',
      );
    }
  }
}

void _usage() {
  stderr.writeln(
    'Usage: dart run server:tick (--db | <matches folder>) '
    '[--maps <maps folder>]',
  );
  exitCode = 64;
}
