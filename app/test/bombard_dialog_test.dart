import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/bombard_dialog.dart';

void main() {
  Army guns(String id) => Army(
    id: id,
    name: id,
    ownerId: 'p1',
    units: const {'infantry': 1000},
    guns: 5,
    provinceId: 'A',
  );

  Future<void> show(
    WidgetTester tester, {
    required double km,
    List<String> armies = const ['a'],
    double maxKm = BombardDialog.flatMaxKm,
    BombardSpotOf? spotOf,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: BombardDialog(
          targetName: 'Midvale',
          gunners: [for (final id in armies) guns(id)],
          initialKm: km,
          maxKm: maxKm,
          spotOf: spotOf,
        ),
      ),
    ),
  );

  testWidgets('on the flat: half damage at 6 km, 11.5 km at most', (
    tester,
  ) async {
    await show(tester, km: 6);
    expect(
      find.text('6.0 km · 50 % damage · ~250 men a day (5 guns)'),
      findsOneWidget,
    );
    expect(find.textContaining('would fire from'), findsNothing);
    expect(tester.widget<Slider>(find.byType(Slider)).max, 11.5);
  });

  testWidgets('from above: further, and harder', (tester) async {
    await show(
      tester,
      km: 12,
      maxKm: 14,
      spotOf: (army, km) => (km: km, range: 15),
    );
    expect(
      find.text('12.0 km · 20 % damage · ~100 men a day (5 guns)'),
      findsOneWidget,
    );
    expect(tester.widget<Slider>(find.byType(Slider)).max, 14);
  });

  testWidgets('says from where they would really fire', (tester) async {
    await show(tester, km: 10, spotOf: (army, km) => (km: 5, range: 10));
    expect(find.textContaining('50 % damage'), findsOneWidget);
    expect(find.textContaining('They would fire from 5.0 km'), findsOneWidget);

    await show(
      tester,
      km: 10,
      armies: const ['a', 'b'],
      spotOf: (army, km) => (km: army.id == 'a' ? 5 : km, range: 10),
    );
    expect(find.textContaining('Some would fire from 5.0 km'), findsOneWidget);
  });
}
