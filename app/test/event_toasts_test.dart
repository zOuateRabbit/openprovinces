import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/event_toasts.dart';

void main() {
  final t = DateTime.utc(1914, 6, 1);

  test('battle days are never toasted', () {
    expect(toastWorthy(BattleDay(t, 'C', 1, const {'p1': 10}), 'p1'), isFalse);
  });

  test('a capture is toasted to the taker and the loser only', () {
    final e = ProvinceCaptured(t, 'C', 'p2', 'p1');
    expect(toastWorthy(e, 'p1'), isTrue);
    expect(toastWorthy(e, 'p2'), isTrue);
    expect(toastWorthy(e, 'p3'), isFalse);
  });

  test("someone else's building is not toasted", () {
    final e = BuildingFinished(t, 'E', 'p2', Building.farm);
    expect(toastWorthy(e, 'p1'), isFalse);
    expect(toastWorthy(e, 'p2'), isTrue);
  });
}
