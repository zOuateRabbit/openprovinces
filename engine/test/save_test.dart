import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final map = loadTestMap();

  /// A match played [hours] story hours by two bots, with guns, city
  /// garrisons and a night pause in its settings: battles, shelling,
  /// buildings, guns, events and history to save.
  GameState played(int hours) {
    var state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A', isBot: true),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
      ],
      start: DateTime.utc(1914, 6, 1),
      extraOwners: {'B': 'p1', 'D': 'p2'},
      settings: const MatchSettings(
        speed: 2,
        nightPause: NightPause(
          start: Duration(hours: 22),
          end: Duration(hours: 6),
        ),
        victory: VictoryRules(provincePercent: 60, pointsPercent: 70),
      ),
      startingGuns: 50,
      cityGarrison: 1000,
      randomSeed: 7,
    );
    for (var h = 0; h < hours; h++) {
      final from = state.gameTime;
      state = advance(state, map, const Duration(hours: 1));
      if (botsDue(from, state.gameTime)) state = runBots(state, map);
    }
    return state;
  }

  /// [state] written to a JSON string and read back, like a save file.
  GameState saveAndLoad(GameState state) => gameStateFromJson(
    jsonDecode(jsonEncode(gameStateToJson(state))) as Map<String, dynamic>,
  );

  test('a saved match reads back the same', () {
    final state = played(4 * 24);
    // It has something of everything worth saving.
    expect(
      state.finishedBattles.isNotEmpty || state.battles.isNotEmpty,
      isTrue,
    );
    expect(state.events, isNotEmpty);
    expect(state.history, isNotEmpty);
    final loaded = saveAndLoad(state);
    expect(
      jsonEncode(gameStateToJson(loaded)),
      jsonEncode(gameStateToJson(state)),
    );
    expect(loaded.gameTime, state.gameTime);
    expect(loaded.settings.nightPause!.start, const Duration(hours: 22));
  });

  test("an older save's speed, in 24ths, keeps its pace", () {
    final json = gameStateToJson(played(1));
    final settings = {...json['settings'] as Map<String, dynamic>};
    expect(settings.remove('pace'), 2);
    settings['speed'] = 60;
    final loaded = gameStateFromJson({...json, 'settings': settings});
    expect(loaded.settings.speed, 1440);
  });

  test('a loaded match goes on exactly as the saved one would', () {
    final state = played(2 * 24);
    var saved = state;
    var loaded = saveAndLoad(state);
    for (var h = 0; h < 2 * 24; h++) {
      final from = saved.gameTime;
      saved = advance(saved, map, const Duration(hours: 1));
      loaded = advance(loaded, map, const Duration(hours: 1));
      if (botsDue(from, saved.gameTime)) {
        saved = runBots(saved, map);
        loaded = runBots(loaded, map);
      }
    }
    expect(
      jsonEncode(gameStateToJson(loaded)),
      jsonEncode(gameStateToJson(saved)),
    );
  });

  test('every kind of event reads back', () {
    final t = DateTime.utc(1914, 6, 2, 3);
    final events = <GameEvent>[
      BattleStarted(t, 'C', ['p1', 'p2'], roadId: 'r7', battleNumber: 3),
      BattleDay(t, 'C', 2, {'p1': 10, 'p2': 20}, battleNumber: 3),
      BattleEnded(t, 'C', null, {'p1': 1}, battleNumber: 3),
      ProvinceCaptured(t, 'C', 'p1', null),
      ProvinceRebelled(t, 'C', 'p1', 'p2', fledMen: 300, fledToId: 'A'),
      BuildingFinished(
        t,
        'C',
        'p1',
        Building.factory,
        repaired: true,
        level: 2,
      ),
      RailwayFinished(t, 'C', 'p1', roadId: 'r7', repaired: true),
      RailwayFinished(t, 'C', 'p1', roadId: 'r7', converted: true),
      RailwayCut(t, 'C', 'p1', roadId: 'r7'),
      ArmyBroke(t, 'C', 'p1', '1st Army', 'A', roadId: 'r7', battleNumber: 3),
      ArmySurrendered(t, 'C', 'p1', '1st Army', 500, battleNumber: 3),
      ArmyDestroyed(t, 'C', 'p1', '1st Army', roadId: 'r7'),
      ArmyExhausted(t, 'C', 'p1', '1st Army', roadId: 'r7'),
      ShellingStarted(t, 'C', 'p1', '1st Army', 'p2', null, roadId: 'r7'),
      ShellingEnded(t, 'C', 'p1', '1st Army', 'p2', '2nd Army', 40, t),
      GunTargetReached(t, 'C', 'p1', 4),
      BuildingsStopped(t, 'A', 'p1'),
      BuildingsRestarted(t, 'A', 'p1'),
      NationDefeated(t, 'E', 'p2'),
      VictoryNear(t, 'A', 'p1', VictoryCondition.allCapitals, t),
      VictoryPrevented(t, 'A', 'p1', VictoryCondition.provinceShare),
      MatchWon(t, 'A', null, VictoryCondition.enemiesDefeated),
    ];
    final state = played(0).copyWith(events: events);
    final loaded = saveAndLoad(state);
    expect(
      [for (final e in loaded.events) e.runtimeType],
      [for (final e in events) e.runtimeType],
    );
    expect(
      jsonEncode(gameStateToJson(loaded)),
      jsonEncode(gameStateToJson(state)),
    );
  });

  test('a save from a newer format is refused', () {
    final json = gameStateToJson(played(0))..['format'] = saveFormatVersion + 1;
    expect(() => gameStateFromJson(json), throwsFormatException);
  });
}
