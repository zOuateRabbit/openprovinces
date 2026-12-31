import '../model/events.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'battle.dart';

/// Morale an army loses per story day of forced marching. (placeholder)
const forcedMarchMoralePerDay = 15.0;

/// A forced march never takes an army's morale below this: there it is
/// exhausted, and marches on at a normal pace. (placeholder)
const forcedMarchMinMorale = 30.0;

/// [state] with army [armyId]'s forced march turned [on] or off. Only its
/// owner, [playerId], may. An army at [forcedMarchMinMorale] or below is
/// too tired to start one: nothing changes.
///
/// It may be turned on before the army is given a route: it then lasts
/// until the end of the next one.
GameState setForcedMarch(
  GameState state,
  String playerId,
  String armyId,
  bool on,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  if (on && army.morale <= forcedMarchMinMorale) return state;
  return state.copyWith(
    armies: [
      for (final a in state.armies)
        a.id == armyId ? a.copyWith(forcedMarch: on) : a,
    ],
  );
}

/// [state] after a slice of [elapsed] story time in which the armies whose
/// ids are in [marched] were marching (at the slice's start), those in
/// [byTrain] on a train or boarding one. Each of them on a forced march:
/// - loses [forcedMarchMoralePerDay] (nothing by train); at
///   [forcedMarchMinMorale] it is exhausted ([ArmyExhausted]) and stops
///   forcing;
/// - stops forcing if it reached the end of its route (no road left, no
///   stop to come, not held up by a battle).
GameState tireForcedMarches(
  GameState state,
  Duration elapsed,
  Set<String> marched, {
  Set<String> byTrain = const {},
}) {
  final cost =
      forcedMarchMoralePerDay *
      elapsed.inMicroseconds /
      Duration.microsecondsPerDay;
  final events = <GameEvent>[];
  Army tired(Army a) {
    if (!a.forcedMarch || !marched.contains(a.id)) return a;
    final rides = byTrain.contains(a.id);
    final morale = rides ? a.morale : a.morale - cost;
    if (!rides && morale <= forcedMarchMinMorale) {
      events.add(
        ArmyExhausted(
          state.gameTime,
          a.provinceId,
          a.ownerId,
          a.name,
          roadId: a.roadId,
        ),
      );
      // (Never raised to the floor: a battle may have taken it lower.)
      return a.copyWith(
        morale: a.morale < forcedMarchMinMorale
            ? a.morale
            : forcedMarchMinMorale,
        forcedMarch: false,
      );
    }
    final arrived =
        !a.moving &&
        a.path.isEmpty &&
        a.waypoints.isEmpty &&
        battleOf(state, a) == null;
    return a.copyWith(morale: morale, forcedMarch: !arrived);
  }

  return state
      .copyWith(armies: [for (final a in state.armies) tired(a)])
      .withEvents(events);
}
