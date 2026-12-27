import 'package:engine/engine.dart';
import 'package:test/test.dart';

void main() {
  test('always between luckMin and luckMax', () {
    for (var i = 0; i < 1000; i++) {
      final roll = luck(42, 'C|$i|p1');
      expect(roll, inInclusiveRange(luckMin, luckMax));
    }
  });

  test('the same seed and key always give the same luck', () {
    expect(luck(42, 'C|1|p1'), luck(42, 'C|1|p1'));
  });

  test('another key or seed gives other luck', () {
    final roll = luck(42, 'C|1|p1');
    expect(luck(42, 'C|1|p2'), isNot(roll));
    expect(luck(42, 'C|2|p1'), isNot(roll));
    expect(luck(43, 'C|1|p1'), isNot(roll));
  });

  test('spread over the whole range, not bunched up', () {
    final rolls = [for (var i = 0; i < 1000; i++) luck(7, 'step $i')];
    final average = rolls.reduce((a, b) => a + b) / rolls.length;
    expect(average, closeTo(1.0, 0.02));
    expect(rolls.where((r) => r < 0.9), isNotEmpty);
    expect(rolls.where((r) => r > 1.1), isNotEmpty);
  });
}
