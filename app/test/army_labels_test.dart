import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/map/army_labels.dart';
import 'package:openprovinces/map/map_layout.dart';
import 'package:openprovinces/map/unit_symbols.dart';

void main() {
  late GameMap map;
  const size = Size(272, 272); // 2 pixels per km at zoom 1

  setUpAll(() {
    final json = File('assets/maps/test_map.json').readAsStringSync();
    map = GameMap.fromJson(jsonDecode(json) as Map<String, dynamic>);
  });

  /// A new game: Westmark (p1) in A, Eastholm (p2) in E, each capital with
  /// its garrison and 1st Army; then [armies] instead of those two armies.
  GameState withArmies(List<Army> armies) {
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1),
    );
    return state.copyWith(armies: armies);
  }

  Army army(
    String id,
    String owner,
    String provinceId, {
    int men = 10000,
    String? roadId,
    double progress = 0,
  }) => Army(
    id: id,
    name: 'Test Army',
    ownerId: owner,
    units: {'infantry': men},
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
  );

  /// Throws unless no two boxes of [labels] overlap.
  void expectNoOverlap(List<ArmyLabel> labels) {
    for (var i = 0; i < labels.length; i++) {
      for (var j = i + 1; j < labels.length; j++) {
        expect(
          labels[i].box.overlaps(labels[j].box),
          isFalse,
          reason: '${labels[i].key} and ${labels[j].key} overlap',
        );
      }
    }
  }

  test('one box per army, clear of cities, names and garrisons', () {
    final state = withArmies([army('a', 'p1', 'A'), army('b', 'p2', 'E')]);
    final layout = MapLayout(map, size);
    final labels = placeLabels(layout, state);
    expect([for (final l in labels) l.text], ['10k', '10k']);
    for (final l in labels) {
      for (final o in obstacles(layout, state)) {
        expect(o.hits(l.box), isFalse);
      }
    }
  });

  test("one owner's armies in one city share a box", () {
    final state = withArmies([
      army('a', 'p1', 'C'),
      army('b', 'p1', 'C', men: 5000),
    ]);
    final labels = placeLabels(MapLayout(map, size), state);
    expect(labels, hasLength(1));
    expect(labels.single.text, '2 · 15k');
    expect(labels.single.isGroup, isTrue);
  });

  test("enemies never share a box, and their boxes don't overlap", () {
    final state = withArmies([
      for (var i = 1; i <= 6; i++) army('a$i', 'p$i', 'C'),
    ]);
    final labels = placeLabels(MapLayout(map, size), state);
    expect(labels, hasLength(6));
    expectNoOverlap(labels);
  });

  test('the selected army is placed first, in the first slot', () {
    final state = withArmies([
      army('a', 'p1', 'C', men: 20000), // bigger, but not selected
      army('b', 'p2', 'C'),
    ]);
    final layout = MapLayout(map, size);
    final first = placeLabels(layout, state).first;
    final selected = placeLabels(layout, state, selectedArmyId: 'b').first;
    expect(first.key, 'a');
    expect(selected.key, 'b');
    expect(selected.box, first.box); // b now gets the spot a had
  });

  test('with memory, a box keeps its spot after the one before it left', () {
    final memory = LabelMemory();
    final layout = MapLayout(map, size);
    final both = withArmies([army('a', 'p1', 'C'), army('b', 'p2', 'C')]);
    final before = placeLabels(
      layout,
      both,
      memory: memory,
    ).firstWhere((l) => l.key == 'b').box;
    // a leaves: b could take the first slot, but stays where it was.
    final alone = withArmies([army('b', 'p2', 'C')]);
    expect(placeLabels(layout, alone, memory: memory).single.box, before);
    // Without memory it would move.
    expect(placeLabels(layout, alone).single.box, isNot(before));
  });

  test('close armies on a road are grouped, then split when zoomed in', () {
    // r2 (Westmark - Midvale) is 50 km: 0.05 apart = 2.5 km = 5 px at
    // zoom 1, under the 12 px limit; 40 px at zoom 8, over 12 × √8 = 34.
    final state = withArmies([
      army('a', 'p1', 'A', roadId: 'r2', progress: 0.5),
      army('b', 'p1', 'A', roadId: 'r2', progress: 0.55),
    ]);
    expect(placeLabels(MapLayout(map, size), state), hasLength(1));
    final zoomed = MapLayout(map, size, zoom: 8);
    expect(placeLabels(zoomed, state), hasLength(2));
  });

  group('labelAt', () {
    test('finds a label by its box, or by its dot on a road', () {
      final state = withArmies([
        army('a', 'p1', 'A'),
        army('b', 'p2', 'E', roadId: 'r7', progress: 0.5),
      ]);
      final labels = placeLabels(MapLayout(map, size), state);
      final inCity = labels.firstWhere((l) => l.key == 'a');
      final onRoad = labels.firstWhere((l) => l.key == 'b');
      expect(labelAt(labels, inCity.box.center, 1)?.key, 'a');
      expect(labelAt(labels, onRoad.box.center, 1)?.key, 'b');
      expect(labelAt(labels, onRoad.anchor, 1)?.key, 'b'); // the dot
    });

    test("misses a city army's city centre: no dot there", () {
      final state = withArmies([army('a', 'p1', 'A')]);
      final labels = placeLabels(MapLayout(map, size), state);
      expect(labelAt(labels, labels.single.anchor, 1), isNull);
    });

    test('the memory keeps the labels drawn last, for clicks', () {
      final memory = LabelMemory();
      final state = withArmies([army('a', 'p1', 'A')]);
      final labels = placeLabels(MapLayout(map, size), state, memory: memory);
      expect(memory.labels, labels);
    });
  });

  test(
    'a box in a city starts its line at the circle, on a road at the dot',
    () {
      final state = withArmies([
        army('a', 'p1', 'A'),
        army('b', 'p2', 'E', roadId: 'r7', progress: 0.5),
      ]);
      final layout = MapLayout(map, size);
      final labels = placeLabels(layout, state);
      final inCity = labels.firstWhere((l) => l.key == 'a');
      final onRoad = labels.firstWhere((l) => l.key == 'b');
      expect(
        (inCity.lineStart - inCity.anchor).distance,
        closeTo(layout.radiusOf(map.province('A')), 1e-9),
      );
      expect(
        (onRoad.lineStart - onRoad.anchor).distance,
        closeTo(armyDotRadius, 1e-9),
      );
    },
  );

  test('a box near the edge of the view stays wholly on it', () {
    // Panned so Westmark's city is 6 px from the top of the view: a box
    // above it would be cut.
    final base = MapLayout(map, size).toScreen(map.province('A').city);
    final layout = MapLayout(map, size, pan: Offset(0, 6 - base.dy));
    final labels = placeLabels(layout, withArmies([army('a', 'p1', 'A')]));
    expect(layout.shows(labels.single.box), isTrue);
    expect(labels.single.box.top, greaterThanOrEqualTo(0));
  });

  test('the box shows what the army is made of, with room for it', () {
    final layout = MapLayout(map, size);
    final infantry = placeLabels(layout, withArmies([army('a', 'p1', 'A')]));
    final gunner = army('a', 'p1', 'A').copyWith(guns: 4);
    final withGuns = placeLabels(layout, withArmies([gunner]));
    expect(infantry.single.kind, UnitKind.infantry);
    expect(withGuns.single.kind, UnitKind.artillery);
    expect(withGuns.single.text, '10k'); // guns: by the symbol, not the text
    // The box holds the symbol before the text.
    final s = layout.symbolScale;
    expect(
      withGuns.single.box.width,
      closeTo(badgeSize('10k', s).width + 15 * s, 1e-6),
    );
    // App icons with guns: a walking person and a crosshair, wider.
    final icons = placeLabels(
      layout,
      withArmies([gunner]),
      symbols: UnitSymbolStyle.icons,
    );
    expect(icons.single.box.width, greaterThan(withGuns.single.box.width));
  });

  test('a group with guns in any of its armies shows artillery', () {
    expect(
      kindOf([army('a', 'p1', 'A'), army('b', 'p1', 'A').copyWith(guns: 1)]),
      UnitKind.artillery,
    );
    expect(kindOf([army('a', 'p1', 'A')]), UnitKind.infantry);
  });

  test('a saved style is read back; unknown is military', () {
    expect(unitSymbolStyleNamed('icons'), UnitSymbolStyle.icons);
    expect(unitSymbolStyleNamed(null), UnitSymbolStyle.military);
    expect(unitSymbolStyleNamed('tanks'), UnitSymbolStyle.military);
  });
}
