import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/main.dart';

void main() {
  testWidgets('loads the test map and says what is in it', (tester) async {
    // Widget tests run on a fake clock, where real file reading never
    // finishes; runAsync lets the asset load for real.
    await tester.runAsync(() async {
      await tester.pumpWidget(const OpenProvincesApp());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(); // draw the frame with the loaded map

    expect(find.text('OpenProvinces'), findsOneWidget);
    expect(
      find.text('Test map (5 provinces): 5 provinces, 8 roads'),
      findsOneWidget,
    );
  });
}
