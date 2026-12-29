import 'package:engine/engine.dart';
import 'package:server/src/command_line.dart';
import 'package:test/test.dart';

void main() {
  test('takeOption: the value taken out, the fallback, or null', () {
    final args = ['matches', '--maps', 'here'];
    expect(takeOption(args, '--maps', 'default'), 'here');
    expect(args, ['matches']);
    expect(takeOption(args, '--maps', 'default'), 'default');
    expect(takeOption(['--maps'], '--maps', 'default'), isNull);
  });

  test('takeFlag: there or not, taken out', () {
    final args = ['--db', '--maps', 'x'];
    expect(takeFlag(args, '--db'), isTrue);
    expect(args, ['--maps', 'x']);
    expect(takeFlag(args, '--db'), isFalse);
  });

  test('readOrder: an order, or a FormatException saying why', () {
    final order = readOrder(
      '{"kind": "march", "armyId": "army-1", "destination": "E"}',
    );
    expect(order, isA<MarchOrder>());
    expect(order.toJson()['destination'], 'E');
    expect(() => readOrder('{not json'), throwsFormatException);
    expect(() => readOrder('["march"]'), throwsFormatException);
    expect(() => readOrder('{"kind": "fly"}'), throwsFormatException);
  });

  test('storyTime: date and minutes', () {
    expect(storyTime(DateTime.utc(1914, 6, 3, 8, 12, 30)), '1914-06-03 08:12');
  });
}
