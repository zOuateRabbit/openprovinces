import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/main.dart';

void main() {
  testWidgets('shows the title and the placeholder text', (tester) async {
    // Build the app and draw its first frame.
    await tester.pumpWidget(const OpenProvincesApp());

    expect(find.text('OpenProvinces'), findsOneWidget);
    expect(find.text('Nothing to play yet'), findsOneWidget);
  });
}
