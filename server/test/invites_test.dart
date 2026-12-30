import 'package:server/server.dart';
import 'package:test/test.dart';

void main() {
  test('invite codes: as the database wants them, never the same', () {
    final codes = {for (var i = 0; i < 1000; i++) newInviteCode()};
    expect(codes, hasLength(1000));
    expect(codes, everyElement(matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}$'))));
    expect(codes.join(), isNot(matches(RegExp('[ILO01]')))); // look alike
  });
}
