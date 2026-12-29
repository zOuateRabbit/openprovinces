import 'dart:convert';
import 'dart:io';

import 'package:server/server.dart';
import 'package:server/src/command_line.dart';

/// Makes an account and puts it in a match as one of its nations, while
/// sign-up is off: `dart run server:player <match id> <player id> <email>`,
/// the password on stdin (typed, unseen, or piped). An account that exists
/// gets that password. Needs OPENPROVINCES_DATABASE_URL,
/// OPENPROVINCES_AUTH_URL and OPENPROVINCES_SERVICE_ROLE_KEY. Exits with 1
/// if it failed, 64 on a wrong command line.
Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      'Usage: dart run server:player <match id> <player id> <email> '
      '(the password on stdin)',
    );
    exitCode = 64;
    return;
  }
  final [matchId, playerId, email] = args;
  final authUrl = Platform.environment[authUrlVariable];
  final serviceKey = Platform.environment[serviceKeyVariable];
  if (authUrl == null || authUrl.isEmpty || serviceKey == null) {
    stderr.writeln('Set $authUrlVariable and $serviceKeyVariable');
    exitCode = 64;
    return;
  }
  final password = _readPassword();
  if (password.length < 8) {
    stderr.writeln('The password needs at least 8 characters');
    exitCode = 64;
    return;
  }
  final connection = await openDatabase();
  if (connection == null) {
    exitCode = 64;
    return;
  }
  final auth = AuthAdmin(Uri.parse(authUrl), serviceKey);
  try {
    final userId = await auth.ensureUser(email, password);
    await joinMatch(connection, matchId, playerId, userId);
    stdout.writeln('$email plays $playerId in match $matchId');
  } catch (e) {
    stderr.writeln('Player failed: $e');
    exitCode = 1;
  } finally {
    auth.close();
    await connection.close();
  }
}

/// The first line of stdin; not shown while typed in a terminal.
String _readPassword() {
  final terminal = stdin.hasTerminal;
  if (terminal) {
    stdout.write('Password: ');
    stdin.echoMode = false;
  }
  try {
    return stdin.readLineSync(encoding: utf8)?.trim() ?? '';
  } finally {
    if (terminal) {
      stdin.echoMode = true;
      stdout.writeln();
    }
  }
}
