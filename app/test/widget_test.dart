import 'package:flutter_test/flutter_test.dart';

import 'package:openprovinces/main.dart';
import 'package:openprovinces/map/map_layout.dart';
import 'package:openprovinces/map/map_view.dart';

void main() {
  /// Starts the app and waits until the test map is loaded and drawn.
  Future<void> startApp(WidgetTester tester) async {
    // Widget tests run on a fake clock, where real file reading never
    // finishes; runAsync lets the asset load for real.
    await tester.runAsync(() async {
      await tester.pumpWidget(const OpenProvincesApp());
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(); // draw the frame with the loaded map
  }

  testWidgets('loads the test map and shows it', (tester) async {
    await startApp(tester);

    expect(find.text('OpenProvinces'), findsOneWidget);
    expect(find.byType(MapView), findsOneWidget);
    expect(find.text('1 June 1914, 00:00'), findsOneWidget); // the clock
  });

  testWidgets('tapping a city shows its card, tapping nothing hides it', (
    tester,
  ) async {
    await startApp(tester);

    // The same layout the map uses, to know where Midvale is drawn.
    final view = find.byType(MapView);
    final map = tester.widget<MapView>(view).map;
    final layout = MapLayout(map, tester.getSize(view));
    final topLeft = tester.getTopLeft(view);

    await tester.tapAt(topLeft + layout.toScreen(map.province('C').city));
    await tester.pump();
    expect(find.text('Production: 4/day'), findsOneWidget);
    expect(find.text('Neutral'), findsOneWidget);

    await tester.tapAt(topLeft + const Offset(2, 2)); // an empty corner
    await tester.pump();
    expect(find.text('Production: 4/day'), findsNothing);
  });
}
