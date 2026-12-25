import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/main.dart';
import 'package:openprovinces/map/map_view.dart';

void main() {
  testWidgets('loads the test map and shows it', (tester) async {
    // Widget tests run on a fake clock, where real file reading never
    // finishes; runAsync lets the asset load for real.
    await tester.runAsync(() async {
      await tester.pumpWidget(const OpenProvincesApp());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(); // draw the frame with the loaded map

    expect(find.text('OpenProvinces'), findsOneWidget);
    expect(find.byType(MapView), findsOneWidget);
  });
}
