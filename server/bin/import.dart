import 'dart:convert';
import 'dart:io';

import 'package:server/server.dart';
import 'package:server/src/command_line.dart';

/// Puts a match file (a server match, or a save from the app) into the
/// database, running: `dart run server:import <file> [--maps <maps folder>]`
/// (the database's URL in OPENPROVINCES_DATABASE_URL). Its map must be in
/// the maps folder. Prints the new match's id. Exits with 1 if it failed,
/// 64 on a wrong command line.
Future<void> main(List<String> args) async {
  final rest = [...args];
  final maps = takeOption(rest, '--maps', defaultMaps);
  if (maps == null || rest.length != 1) {
    stderr.writeln(
      'Usage: dart run server:import <match file> [--maps <maps folder>]',
    );
    exitCode = 64;
    return;
  }
  final ServerMatch match;
  try {
    match = matchFromJson(
      jsonDecode(File(rest.single).readAsStringSync()) as Map<String, dynamic>,
    );
    mapReader(Directory(maps))(match.map); // its map must be there
  } catch (e) {
    stderr.writeln('${rest.single}: $e');
    exitCode = 1;
    return;
  }
  final connection = await openDatabase();
  if (connection == null) {
    exitCode = 64;
    return;
  }
  try {
    final id = await importMatch(connection, match);
    stdout.writeln(
      '$id: ${match.map}, ${storyTime(match.state.gameTime)}, '
      '${match.state.players.length} players',
    );
  } catch (e) {
    stderr.writeln('Import failed: $e');
    exitCode = 1;
  } finally {
    await connection.close();
  }
}
