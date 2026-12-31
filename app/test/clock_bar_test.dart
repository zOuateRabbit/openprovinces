import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/game/clock_bar.dart';

void main() {
  test('what a speed is in real time', () {
    expect(speedMeaning(0.5), '1 story day every 2 real days');
    expect(speedMeaning(1), '1 story day every real day');
    expect(speedMeaning(10), '1 story day every 2.4 hours');
    expect(speedMeaning(24), '1 story day every hour');
    expect(speedMeaning(240), '1 story day every 6 minutes');
    expect(speedMeaning(1440), '1 story day every minute');
    expect(speedMeaning(24000), '1 story day every 3.6 seconds');
  });
}
