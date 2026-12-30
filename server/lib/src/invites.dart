import 'dart:math';

import 'package:postgres/postgres.dart';

/// The characters of an invite code: none that look alike (0 and O, 1, I
/// and L).
const _letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// A new invite code, impossible to guess: "K7RM-2XHD".
String newInviteCode([Random? random]) {
  final from = random ?? Random.secure();
  String four() =>
      [for (var i = 0; i < 4; i++) _letters[from.nextInt(_letters.length)]]
          .join();
  return '${four()}-${four()}';
}

/// Lets [code] make accounts (`openprovinces.invite_codes`); [note] says
/// whom it is for.
Future<void> addInvite(Connection db, String code, String note) => db.execute(
  Sql.named(
    'insert into openprovinces.invite_codes (code, note) values (@code, @note)',
  ),
  parameters: {
    'code': TypedValue(Type.text, code),
    'note': TypedValue(Type.text, note),
  },
);

/// Turns [code] off; false if there is no such code.
Future<bool> turnInviteOff(Connection db, String code) async {
  final changed = await db.execute(
    Sql.named(
      'update openprovinces.invite_codes set active = false where code = @code',
    ),
    parameters: {'code': TypedValue(Type.text, code.trim().toUpperCase())},
  );
  return changed.affectedRows > 0;
}
