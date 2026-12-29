import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PictureRecorder, Canvas, Size;

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show AlwaysStoppedAnimation, Icons, TransformationController;
import 'package:openprovinces/game/building_status.dart';
import 'package:openprovinces/map/fire_floats.dart';
import 'package:openprovinces/map/map_painter.dart';

void main() {
  late GameMap map;
  late GameState state;

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
    state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1'},
    );
  });

  test('a capital shows its working office, green', () {
    final icons = cityIcons(state, 'A', playerId: 'p1');
    expect([for (final i in icons) i.icon], [Icons.badge]);
    expect(icons.single.color, statusColors[BuildingStatus.built]);
    expect(icons.single.progress, isNull);
  });

  test('the building being built: orange, with its progress', () {
    final next = orderBuild(state, 'p1', 'A', Building.farm);
    final farm = cityIcons(next, 'A', playerId: 'p1').last;
    expect(farm.icon, Icons.agriculture);
    expect(farm.color, statusColors[BuildingStatus.building]);
    expect(farm.progress, 0);
  });

  test('queued or missing buildings are not on the map', () {
    final both = orderBuild(
      orderBuild(state, 'p1', 'A', Building.farm),
      'p1',
      'A',
      Building.market,
    );
    expect(
      [for (final i in cityIcons(both, 'A')) i.icon],
      [Icons.badge, Icons.agriculture],
    );
  });

  testWidgets('guns firing: range disc, arc and mark paint', (tester) async {
    // Westmark's 1st Army, 5 guns, firing at will 7 km from Midvale's
    // neutral garrison.
    var firing = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
      cityGarrison: 1000,
      startingGuns: 5,
    );
    firing = firing.copyWith(
      armies: [
        for (final a in firing.armies)
          a.id == 'army-1'
              ? a
                    .startRoad('r2', const [])
                    .copyWith(
                      progress: 8 / 15,
                      moving: false,
                      fireMode: FireMode.atWill,
                    )
              : a,
      ],
    );
    firing = advance(firing, map, const Duration(hours: 2)); // some dead
    expect(firing.barrages.single.provinceId, 'C');

    // Its dead rising from Midvale.
    final floats = FireFloats()
      ..tick(firing.copyWith(barrages: const []), map, Duration.zero)
      ..tick(firing, map, Duration.zero);
    addTearDown(floats.dispose);
    expect(floats.visible.single.men, firing.barrages.single.lost);

    final transform = TransformationController();
    addTearDown(transform.dispose);
    final painter = MapPainter(
      map,
      firing,
      transform,
      selectedArmyId: 'army-1',
      hoveredArmyIds: const {'army-2'},
      playerId: 'p1',
      fire: const AlwaysStoppedAnimation(0.3),
      floats: floats,
    );
    final recorder = PictureRecorder();
    painter.paint(Canvas(recorder), const Size(800, 600));
    recorder.endRecording().dispose();
    expect(atWillIcon.icon, Icons.gps_fixed);
    expect(holdFireIcon.icon, Icons.block);
  });

  test('a captured city shows a damaged office, grey', () {
    final taken = state.copyWith(
      provinces: {
        ...state.provinces,
        'A': state.provinces['A']!.takenBy(
          ownerId: 'p2',
          previousOwnerId: 'p1',
          morale: 40,
        ),
      },
    );
    final office = cityIcons(taken, 'A').first;
    expect(office.icon, Icons.badge);
    expect(office.color, statusColors[BuildingStatus.damaged]);
  });
}
