import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'armies.dart';
import 'battle.dart';
import 'buildings.dart';
import 'capture.dart';
import 'economy.dart';
import 'forced_march.dart';
import 'gather.dart';
import 'guns.dart';
import 'history.dart';
import 'morale.dart';
import 'movement.dart';
import 'railways.dart';
import 'range_fire.dart';
import 'recruitment.dart';
import 'road_control.dart';
import 'road_meetings.dart';
import 'trenches.dart';
import 'upkeep.dart';
import 'victory.dart';

/// The longest slice of story time [advance] handles in one go. A long
/// advance (a big frame at high speed, a server catching up) is cut into
/// slices, so what happens in it keeps its order: two armies can't pass
/// each other unseen, a city taken early in the advance recruits for the
/// rest of it.
const maxSlice = Duration(hours: 1);

/// The match after [elapsed] story time: every army has marched, the cities
/// they entered are taken if free (armies stop at defended ones), battles
/// have started and fought, provinces have recruited, and the clock has
/// moved on. The state given is left unchanged.
///
/// Worked out in slices of at most [maxSlice], one after the other. A match
/// that is won stops there, whatever time is left: over, it stays as it is.
GameState advance(GameState state, GameMap map, Duration elapsed) {
  if (map.id != state.mapId) {
    throw ArgumentError('State is for map ${state.mapId}, not ${map.id}');
  }
  if (state.victory != null) return state;
  var next = withRoadControl(state, map);
  var left = elapsed;
  // At least one slice, even for 0: it starts the battles due now.
  do {
    var slice = left < maxSlice ? left : maxSlice;
    // Up to the moment a victory is due, so the match ends right then.
    final untilWon = nextVictory(next)?.difference(next.gameTime);
    if (untilWon != null && untilWon > Duration.zero && untilWon < slice) {
      slice = untilWon;
    }
    next = _advanceSlice(next, map, slice);
    left -= slice;
  } while (left > Duration.zero && next.victory == null);
  return next;
}

/// One slice of [advance]: [elapsed] is at most [maxSlice].
GameState _advanceSlice(GameState state, GameMap map, Duration elapsed) {
  // 0. Enemy armies that will meet on a road during the slice stop where
  //    they meet, and their battle starts at that moment.
  final before = meetOnRoads(state, map, elapsed);

  // 1. Every army marches.
  final moves = [
    for (final a in before.armies) advanceArmy(a, before, map, elapsed),
  ];
  var next = before.copyWith(
    gameTime: before.gameTime.add(elapsed),
    armies: [for (final m in moves) m.army],
  );

  // 2. Cities entered, army by army in list order, each army's in the order
  //    it entered them: a defended city halts the army there (it keeps its
  //    route for after the battle); a free one is taken. (Within a slice,
  //    army by army; between slices, in time order.) The road it walked is
  //    its owner's from now on, right behind it.
  final cornered = <String>{}; // broken armies an enemy city stopped
  for (final (i, m) in moves.indexed) {
    var walked = m.walked;
    for (final (n, provinceId) in m.entered.indexed) {
      if (hasEnemiesIn(next, provinceId, m.army.ownerId)) {
        next = _halt(next, map, before.armies[i], provinceId);
        if (isBroken(m.army)) cornered.add(m.army.id);
        walked = walked.sublist(0, n + 1);
        break; // the cities after this one were never reached
      }
      next = captureIfFree(next, m.army, provinceId);
      // Passing through one of its owner's cities: it refills there.
      next = refillArmy(next, m.army.id, provinceId);
    }
    for (final w in walked) {
      next = takeRoad(next, w.road, m.army, w.fromKm, w.toKm);
    }
  }

  // 2b. The line of a road battle stays at its spot, and every city's owner
  //     takes over a little more of its roads, where no enemy army stands.
  //     Railways are cut where their road changed hands.
  next = spreadRoadControl(holdRoadBattles(next, map), map, elapsed);
  next = cutRailways(before, next, map);

  // 3. A battle starts wherever enemies now stand together, and every
  //    battle fights the hourly steps that are due (a new one: its first
  //    at once). A broken army can't pass a defended city either: it fights
  //    there to the end.
  next = fightBattles(cornerArmies(startBattles(next), cornered), map);

  // 3a. Armies that have reached the place they gather at merge.
  next = mergeGathered(next, map);

  // 3b. Armies with guns, standing (not marching nor fighting), fire at the
  //     nearest enemy within range their fire mode allows (range_fire.dart).
  next = fireGuns(next, map);

  // 4. Every owned province's morale drifts toward its target, armies
  //    resting in their owner's cities regain morale, and armies on a
  //    forced march lose some. If the slice crossed
  //    story midnight (at most one: slices are short), low-morale provinces
  //    may rebel.
  next = restArmies(driftMorale(next, map, elapsed), elapsed);
  // Armies on a forced march tire, and stop forcing at their route's end.
  next = tireForcedMarches(
    next,
    elapsed,
    {
      for (final a in before.armies)
        if (a.moving) a.id,
    },
    byTrain: {
      for (final a in [...before.armies, ...next.armies])
        if (a.train != null) a.id,
    },
  );
  // Armies standing still on a road dig in; the others have no trenches.
  next = digIn(next, elapsed);
  final midnight = nextMidnight(before.gameTime);
  if (!midnight.isAfter(next.gameTime)) next = rebel(next, map, midnight);

  // 5. Constructions due are finished, and factories make guns up to now
  //    (toward their city's gun target). Every owned province recruits (and
  //    the armies standing in their owner's cities refill from it), and
  //    produces for its owner's stock; then the armies eat from it, the
  //    buildings and guns take their upkeep (unpaid buildings stop
  //    working), and free cities start their next queued building if it
  //    can be paid. Last, railway stations repair and lay track.
  next = makeGuns(finishConstructions(next));
  next = refillArmies(recruit(next, map, elapsed));
  next = produce(next, map, elapsed);
  next = startQueued(payUpkeep(feedArmies(next, elapsed), elapsed));
  next = workOnRailways(next, map, elapsed);

  // 6. If the slice crossed story midnight: each player's snapshot, for
  //    the History sheet.
  if (!midnight.isAfter(next.gameTime)) next = takeSnapshot(next, midnight);

  // 7. Who is out of the match, and whether it is won.
  return checkVictory(next, map);
}

/// [state] with [before] (the army as it was before marching) stopped in
/// [provinceId]'s city, still holding the rest of its route (and its stop
/// on the last road).
GameState _halt(GameState state, GameMap map, Army before, String provinceId) {
  // Its roads, walked from where it was until the city it stops in.
  final roads = [before.roadId!, ...before.path];
  var at = before.provinceId;
  var taken = 0;
  while (at != provinceId) {
    at = map.road(roads[taken]).otherEnd(at);
    taken++;
  }
  final halted = before
      .enterCity(provinceId, by: taken == 0 ? null : roads[taken - 1])
      .copyWith(path: roads.sublist(taken));
  return state.copyWith(
    armies: [for (final a in state.armies) a.id == before.id ? halted : a],
  );
}
