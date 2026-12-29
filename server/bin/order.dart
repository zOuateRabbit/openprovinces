import 'dart:io';

import 'package:engine/engine.dart';
import 'package:server/server.dart';
import 'package:server/src/command_line.dart';

/// Gives an order in a match of the database, as one of its players:
/// `dart run server:order <match id> <player id> '<order JSON>'` (the
/// database's URL in OPENPROVINCES_DATABASE_URL), e.g.
/// `... p1 '{"kind": "march", "armyId": "army-1", "destination": "E"}'`.
/// The order is checked, then waits, pending, for the next tick. Prints its
/// id. Exits with 1 if it failed, 64 on a wrong command line.
Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      "Usage: dart run server:order <match id> <player id> '<order JSON>'",
    );
    exitCode = 64;
    return;
  }
  final [matchId, playerId, text] = args;
  final Order order;
  try {
    order = readOrder(text);
  } on FormatException catch (e) {
    stderr.writeln('Not an order: ${e.message}');
    exitCode = 1;
    return;
  }
  final connection = await openDatabase();
  if (connection == null) {
    exitCode = 64;
    return;
  }
  try {
    final id = await giveOrder(connection, matchId, playerId, order);
    stdout.writeln('Order $id: ${order.kind}, pending until the next tick');
  } catch (e) {
    stderr.writeln('Order failed: $e');
    exitCode = 1;
  } finally {
    await connection.close();
  }
}
