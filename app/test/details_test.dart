import 'package:flutter_test/flutter_test.dart';
import 'package:openprovinces/map/details.dart';

void main() {
  test('formatMen: short counts of men', () {
    expect(formatMen(850), '850');
    expect(formatMen(1000), '1k');
    expect(formatMen(9600), '9.6k');
    expect(formatMen(10000), '10k');
    expect(formatMen(11500), '11.5k');
    expect(formatMen(120000), '120k');
  });
}
