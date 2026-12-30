import 'dart:io';

import 'package:server/server.dart';
import 'package:server/src/command_line.dart';

/// Makes an invite code, which people need to create an account:
/// `dart run server:invite <note>` prints it (the note says whom it is
/// for). `dart run server:invite --off <code>` turns one off: the accounts
/// made with it stay. Needs OPENPROVINCES_DATABASE_URL. Exits with 1 if it
/// failed, 64 on a wrong command line.
Future<void> main(List<String> args) async {
  final rest = [...args];
  final off = takeFlag(rest, '--off');
  if (rest.length != 1 || rest.single.startsWith('--')) {
    stderr.writeln('Usage: dart run server:invite <note> | --off <code>');
    exitCode = 64;
    return;
  }
  final connection = await openDatabase();
  if (connection == null) {
    exitCode = 64;
    return;
  }
  try {
    if (off) {
      final found = await turnInviteOff(connection, rest.single);
      if (!found) throw StateError('No such code: ${rest.single}');
      stdout.writeln('${rest.single} is off');
    } else {
      final code = newInviteCode();
      await addInvite(connection, code, rest.single);
      stdout.writeln(code);
    }
  } catch (e) {
    stderr.writeln('Invite failed: $e');
    exitCode = 1;
  } finally {
    await connection.close();
  }
}
