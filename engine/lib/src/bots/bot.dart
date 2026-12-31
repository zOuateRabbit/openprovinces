import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import '../rules/advance.dart';
import '../rules/guns.dart';
import '../rules/armies.dart';
import '../rules/battle.dart';
import '../rules/buildings.dart';
import '../rules/economy.dart';
import '../rules/high_ground.dart';
import '../rules/upkeep.dart';
import '../rules/movement.dart';
import '../rules/orders.dart';
import '../rules/pathfinding.dart';
import '../rules/railways.dart';
import '../rules/range_fire.dart';

/// A city whose garrison has this many men turns most of them into an army.
/// (placeholder)
const botRaiseAt = 2000;

/// The share of a garrison a bot keeps in the city when it raises an army.
/// (placeholder)
const botReserve = 0.2;

/// A bot attacks a city only if its army is this many times stronger than
/// the defenders. (placeholder)
const botAttackRatio = 1.5;

/// A bot army rests until its morale is back to this before it sets out
/// again. (placeholder)
const botReadyMorale = 50.0;

/// How often bots look at the game and give orders, in story time: at
/// every multiple of it (00:00, 06:00...). (placeholder)
const botInterval = Duration(hours: 6);

/// Whether bots are due to think between story times [from] (included)
/// and [to] (not included): a multiple of [botInterval] falls in between.
/// So a match's first advance, from 00:00, counts.
bool botsDue(DateTime from, DateTime to) => firstBotTime(from).isBefore(to);

/// The first time bots think at or after story time [from]: [from] itself
/// if it is a multiple of [botInterval].
DateTime firstBotTime(DateTime from) {
  final step = botInterval.inMicroseconds;
  final start = from.microsecondsSinceEpoch;
  // Story dates are before 1970 (negative), and Dart's % is never
  // negative, unlike ~/ which rounds toward zero.
  return DateTime.fromMicrosecondsSinceEpoch(
    start + (step - start % step) % step,
    isUtc: true,
  );
}

/// [state] after [elapsed] story time, the bots thinking at each bot time
/// on the way (see [botsDue]: the start counts, the end doesn't), however
/// long [elapsed] is: time stops there, the bots give their orders, then
/// time goes on. For a server's tick, which can cover many story hours.
GameState advanceWithBots(GameState state, GameMap map, Duration elapsed) {
  final end = state.gameTime.add(elapsed);
  GameState to(GameState s, DateTime t) =>
      t.isAfter(s.gameTime) ? advance(s, map, t.difference(s.gameTime)) : s;
  var next = state;
  while (true) {
    if (next.victory != null) return next; // over: its time stands still
    final mark = firstBotTime(next.gameTime);
    if (!mark.isBefore(end)) return to(next, end);
    next = runBots(to(next, mark), map);
    // On to the next mark (found again at the loop's start), or the end.
    final after = mark.add(botInterval);
    next = to(next, after.isBefore(end) ? after : end);
    if (!after.isBefore(end)) return next;
  }
}

/// [state] with every bot's orders given (see [botOrders]), bot by bot in
/// player order; eliminated players give none, nor anyone once the match is
/// over.
GameState runBots(GameState state, GameMap map) {
  if (state.victory != null) return state;
  var next = state;
  for (final p in state.players) {
    if (p.isBot && !p.eliminated) next = botOrders(next, map, p.id);
  }
  return next;
}

/// [state] with bot [playerId]'s orders given: the same orders a human
/// gives, through the same functions.
///
/// 0. **Build**: repairs, a farm when food falls, recruitment offices, a
///    fortress in the capital, railway stations (see [_build]). It pauses
///    the stations when it needs its stock (see [_runStations]).
/// 1. **Raise**: each of its cities with [botRaiseAt] men or more in its
///    garrison, and no battle, puts all but [botReserve] of them into an
///    army: an idle one standing there, or a new one.
///    Then it **arms** them: gun targets and fire modes (see [_arm]).
/// 2. **Expand**: each idle army (in a city, not fighting, morale at least
///    [botReadyMorale]) marches to the nearest city it can take: one that
///    isn't its owner's, that no other of its armies is heading for, and
///    whose defenders it outnumbers [botAttackRatio] times (see
///    [defenceOf]). If there is none, it stays.
///
/// Before expanding, it **defends** (see [threatsTo]): its armies standing
/// in a threatened city stay there; and if one isn't held yet (garrison and
/// armies there weaker than the enemies marching on it), the nearest idle
/// army goes there, one per city, its capital first.
GameState botOrders(GameState state, GameMap map, String playerId) {
  final built = _runStations(_build(state, map, playerId), map, playerId);
  var next = _arm(_raise(built, playerId), playerId);
  bool idle(Army a) =>
      a.ownerId == playerId &&
      !a.moving &&
      a.roadId == null &&
      battleOf(next, a) == null;

  // 2. Defend.
  final threats = threatsTo(next, map, playerId);
  final held = {
    for (final a in next.armies)
      if (idle(a) && threats.containsKey(a.provinceId)) a.id,
  };
  final capitalId = next.players.firstWhere((p) => p.id == playerId).capitalId;
  final threatened = threats.keys.toList()
    ..sort((a, b) {
      if ((a == capitalId) != (b == capitalId)) return a == capitalId ? -1 : 1;
      return threats[b]!.compareTo(threats[a]!); // the biggest threat first
    });
  for (final city in threatened) {
    final defence = _ownDefence(next, map, city, playerId);
    if (defence >= threats[city]!) continue;
    final helper = _nearest(next, map, [
      for (final a in next.armies)
        if (idle(a) && !held.contains(a.id)) a,
    ], city);
    if (helper == null) continue;
    held.add(helper.id);
    next = orderMove(next, map, playerId, helper.id, city);
  }

  // 3. Expand. Cities already someone's target: not a second army there.
  final targets = {
    for (final a in next.armies)
      if (a.ownerId == playerId && a.moving) destinationOf(a, map),
  };
  final ready = [
    for (final a in next.armies)
      if (idle(a) && !held.contains(a.id) && a.morale >= botReadyMorale) a,
  ];
  for (final army in ready) {
    final target = _target(next, map, army, targets);
    if (target == null) continue;
    targets.add(target);
    next = orderMove(next, map, playerId, army.id, target);
  }
  return next;
}

/// [playerId]'s cities under threat, with the strength marching on each:
/// the men × morale of every enemy army whose route enters that city, when
/// it is more than the city's garrison alone could hold (with the city and
/// terrain bonus).
Map<String, double> threatsTo(GameState state, GameMap map, String playerId) {
  final incoming = <String, double>{};
  for (final a in state.armies) {
    if (a.ownerId == playerId || !a.moving) continue;
    for (final city in citiesAhead(a, map)) {
      if (state.provinces[city]!.ownerId != playerId) continue;
      incoming[city] =
          (incoming[city] ?? 0) + troopCount(a.units) * a.morale / 100;
    }
  }
  return {
    for (final MapEntry(key: city, value: strength) in incoming.entries)
      if (strength > _garrisonDefence(state, map, city)) city: strength,
  };
}

/// The cities [army] will enter on its route, in order: the end of the road
/// it is on, then of each road of its path (the last one only if it goes
/// all the way, not to a stop on that road).
List<String> citiesAhead(Army army, GameMap map) {
  final roads = [?army.roadId, ...army.path];
  var at = army.provinceId;
  final cities = [for (final r in roads) at = map.road(r).otherEnd(at)];
  if (army.stopKm != null && cities.isNotEmpty) cities.removeLast();
  return cities;
}

/// What [city]'s garrison alone is worth in a battle: men × morale, times
/// the city and terrain bonus.
double _garrisonDefence(GameState state, GameMap map, String city) {
  final province = state.provinces[city]!;
  return troopCount(province.garrison) *
      province.morale /
      100 *
      cityDefenceBonus(state, map, city);
}

/// What [city] is worth in a battle for its owner [playerId]: its garrison,
/// plus [playerId]'s armies standing there or marching to it, with the
/// city and terrain bonus.
double _ownDefence(GameState state, GameMap map, String city, String playerId) {
  var armies = 0.0;
  for (final a in state.armies) {
    if (a.ownerId != playerId) continue;
    final there = a.moving
        ? destinationOf(a, map) == city
        : a.roadId == null && a.provinceId == city;
    if (there) armies += troopCount(a.units) * a.morale / 100;
  }
  return _garrisonDefence(state, map, city) +
      armies * cityDefenceBonus(state, map, city);
}

/// The army of [armies] that reaches [city] fastest, or null if none can.
Army? _nearest(GameState state, GameMap map, List<Army> armies, String city) {
  Army? best;
  var bestDays = double.infinity;
  for (final a in armies) {
    final way = findPath(state, map, a, a.provinceId, city);
    if (way == null) continue;
    if (way.days < bestDays) {
      best = a;
      bestDays = way.days;
    }
  }
  return best;
}

/// [state] after step 0 of [botOrders]: what [playerId] builds, in this
/// order, each if it can pay for it and still afford the upkeep (see
/// [_affords]; and the city isn't busy):
/// 1. repairs of damaged recruitment offices;
/// 2. if its food is falling, a farm where it adds the most food;
/// 3. a recruitment office in each city without one;
/// 4. if it is short of materials (see [botMaterialsStock]), a mine or a
///    sawmill, whichever suits the terrain, where it adds the most;
/// 5. a fortress in its capital, then a factory there;
/// 6. a railway station where it joins the most of its cities, one at a
///    time (see [_stationAt]);
/// 7. the fortress's next levels, then the factory's level 2;
/// 8. repairs of its other damaged buildings.
GameState _build(GameState state, GameMap map, String playerId) {
  final own = [
    for (final MapEntry(key: id, value: p) in state.provinces.entries)
      if (p.ownerId == playerId) id,
  ];
  ProvinceState p(String id) => state.provinces[id]!;
  final capitalId = state.players.firstWhere((x) => x.id == playerId).capitalId;
  final foodNet =
      nationalProductionPerDay(state, map, playerId)[Resource.food]! -
      foodUpkeepPerDay(state, playerId);
  final farmAt = [
    for (final id in own)
      if (!p(id).buildings.contains(Building.farm)) id,
  ];
  farmAt.sort(
    (a, b) => productionPerDay(state, map, b)[Resource.food]!.compareTo(
      productionPerDay(state, map, a)[Resource.food]!,
    ),
  );
  final materialsSite =
      state.stockOf(playerId, Resource.materials) < botMaterialsStock
      ? _materialsSite(state, map, own)
      : null;
  final wishes = [
    for (final id in own)
      if (p(id).damaged.contains(Building.recruitmentOffice))
        (id, Building.recruitmentOffice),
    if (foodNet < 0 && farmAt.isNotEmpty) (farmAt.first, Building.farm),
    for (final id in own)
      if (!p(id).buildings.contains(Building.recruitmentOffice))
        (id, Building.recruitmentOffice),
    ?materialsSite,
    if (own.contains(capitalId)) ...[
      if (p(capitalId).levelOf(Building.fortress) == 0)
        (capitalId, Building.fortress),
      if (p(capitalId).levelOf(Building.factory) == 0)
        (capitalId, Building.factory),
      if (p(capitalId).levelOf(Building.fortress) > 0 &&
          p(capitalId).levelOf(Building.factory) > 0)
        if (_stationAt(state, map, own, capitalId) case final id?)
          (id, Building.railwayStation),
      (capitalId, Building.fortress),
      if (p(capitalId).levelOf(Building.factory) < botFactoryLevel)
        (capitalId, Building.factory),
    ],
    for (final id in own)
      for (final b in p(id).damaged)
        if (b != Building.recruitmentOffice) (id, b),
  ];
  var next = state;
  for (final (id, building) in wishes) {
    // Only what starts at once: a free city, and the stock pays it now
    // (bots queue nothing).
    final city = next.provinces[id]!;
    if (city.construction == null &&
        city.queue.isEmpty &&
        buildProblem(next, playerId, id, building) == null &&
        _affords(next, map, playerId, id, building)) {
      next = orderBuild(next, playerId, id, building);
    }
  }
  return next;
}

/// The stock of materials below which a bot wants to make more of them.
/// (placeholder)
const botMaterialsStock = 20000.0;

/// Where among its [own] cities a bot would add the most materials, and
/// with what: its terrain's better one of the mine and the sawmill. Null if
/// each city has it.
(String, Building)? _materialsSite(
  GameState state,
  GameMap map,
  List<String> own,
) {
  (String, Building)? best;
  var most = 0.0;
  for (final id in own) {
    final terrain = map.province(id).terrain;
    final building = bestForMaterials(terrain);
    if (state.provinces[id]!.buildings.contains(building)) continue;
    final factor = building == Building.mine ? mineFactor : sawmillFactor;
    final added =
        productionPerDay(state, map, id)[Resource.materials]! *
        (factor[terrain]! - 1);
    if (added > most) {
      best = (id, building);
      most = added;
    }
  }
  return best;
}

/// Where among its [own] cities a bot builds its next railway station: the
/// one with the most roads to its other cities that no station of its own
/// can reach yet and that have no whole railway; on a tie, its capital.
/// Null if there is no such road, or while another station is being built.
String? _stationAt(
  GameState state,
  GameMap map,
  List<String> own,
  String capitalId,
) {
  ProvinceState p(String id) => state.provinces[id]!;
  bool hasStation(String id) =>
      p(id).buildings.contains(Building.railwayStation);
  if (own.any(
    (id) => p(id).construction?.building == Building.railwayStation,
  )) {
    return null;
  }
  String? best;
  var most = 0;
  for (final id in [capitalId, ...own]) {
    if (hasStation(id)) continue;
    final roads = map.roadsOf(id).where((road) {
      final other = road.otherEnd(id);
      return own.contains(other) &&
          !hasStation(other) &&
          !railwayWhole(state, road);
    }).length;
    if (roads > most) {
      best = id;
      most = roads;
    }
  }
  return best;
}

/// The money and materials (each) below which a bot's railway stations
/// stop: what is left is for its armies and buildings. (placeholder)
const botRailwayStock = 15000.0;

/// [state] after step 0b of [botOrders]: [playerId]'s railway stations at
/// work, or paused while one of its cities is threatened (see [threatsTo])
/// or its stock is below [botRailwayStock]. (Captured ones start paused.)
GameState _runStations(GameState state, GameMap map, String playerId) {
  final pause =
      [
        Resource.money,
        Resource.materials,
      ].any((r) => state.stockOf(playerId, r) < botRailwayStock) ||
      threatsTo(state, map, playerId).isNotEmpty;
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId || p.railwaysPaused == pause) continue;
    if (!p.buildings.contains(Building.railwayStation)) continue;
    next = setRailwaysPaused(next, playerId, id, pause);
  }
  return next;
}

/// The highest factory level a bot builds. (placeholder)
const botFactoryLevel = 2;

/// How many days of upkeep a bot keeps in its stock after building.
/// (placeholder)
const botUpkeepDays = 2.0;

/// Whether [playerId] can build [building] in [provinceId] now and still
/// afford its upkeep: once it is paid, the stock covers [botUpkeepDays] of
/// all the upkeep (its buildings, this level's too, its guns and the
/// shells they fire now), and its money and materials still grow each day.
bool _affords(
  GameState state,
  GameMap map,
  String playerId,
  String provinceId,
  Building building,
) {
  final cost = costOf(state, provinceId, building);
  if (!canPay(state, playerId, cost)) return false;
  final province = state.provinces[provinceId]!;
  final level = nextLevel(province, building);
  // What it adds to the upkeep: a new level its own; a repair all of them.
  final added = <Resource, double>{};
  for (
    var l = province.damaged.contains(building) ? 1 : level;
    l <= level;
    l++
  ) {
    for (final MapEntry(key: r, value: amount) in levelCost(
      building,
      l,
    ).entries) {
      added[r] = (added[r] ?? 0) + amount * buildingUpkeepShare;
    }
  }
  final buildings = buildingsUpkeepPerDay(state, playerId);
  final produced = nationalProductionPerDay(state, map, playerId);
  for (final r in [Resource.money, Resource.materials]) {
    final upkeep =
        (buildings[r] ?? 0) +
        (added[r] ?? 0) +
        switch (r) {
          Resource.money => gunsUpkeepPerDay(state, playerId),
          Resource.materials => shellsPerDayNow(state, playerId),
          Resource.food => 0,
        };
    final left = state.stockOf(playerId, r) - (cost[r] ?? 0);
    if (left < botUpkeepDays * upkeep) return false;
    if (produced[r]! <= upkeep) return false;
  }
  return true;
}

/// Guns a bot wants per 1,000 men in an army, as in WWI divisions.
/// (placeholder)
const botGunsPerThousand = 5;

/// [state] after step 1b of [botOrders]: [playerId]'s guns.
/// - Each army's gun target follows its men ([botGunsPerThousand] per
///   1,000): it takes them in its own cities.
/// - Its capital's gun target is what its armies lack, so its factory
///   makes them.
/// - Its armies' guns fire at will, or only return fire while the
///   materials can't pay a day of shells for all of them.
GameState _arm(GameState state, String playerId) {
  var next = state;
  final armies = [
    for (final a in state.armies)
      if (a.ownerId == playerId) a,
  ];
  var lacking = 0;
  var guns = 0;
  for (final a in armies) {
    final want = troopCount(a.units) * botGunsPerThousand ~/ 1000;
    if (a.targetGuns != want) {
      next = setArmyGunTarget(next, playerId, a.id, want);
    }
    if (want > a.guns) lacking += want - a.guns;
    guns += a.guns;
  }
  final capitalId = state.players.firstWhere((p) => p.id == playerId).capitalId;
  final capital = next.provinces[capitalId]!;
  if (capital.ownerId == playerId && capital.targetGuns != lacking) {
    next = setGunTarget(next, playerId, capitalId, lacking);
  }
  final short =
      next.stockOf(playerId, Resource.materials) < guns * shellsPerDay;
  final mode = short ? FireMode.returnFire : FireMode.atWill;
  for (final a in armies) {
    if (a.guns > 0) next = setFireMode(next, playerId, a.id, mode);
  }
  return next;
}

/// [state] after step 1 of [botOrders]: armies raised or reinforced.
GameState _raise(GameState state, String playerId) {
  var next = state;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId || battleIn(next, id) != null) continue;
    final garrison = p.garrison['infantry'] ?? 0;
    if (garrison < botRaiseAt) continue;
    final men = (garrison * (1 - botReserve)).floor();
    final standing = next.armies.where(
      (a) =>
          a.ownerId == playerId &&
          a.roadId == null &&
          !a.moving &&
          a.provinceId == id,
    );
    next = standing.isEmpty
        ? raiseArmy(next, playerId, id, men)
        : reinforce(next, playerId, standing.first.id, men);
  }
  return next;
}

/// The nearest city [army] can take (see [botOrders]), or null. Every
/// city on the way must be one it could take too, or its owner's: a
/// defended city on the route would halt it there. Each is judged by the
/// road it would come along: uphill, it needs more men.
String? _target(GameState state, GameMap map, Army army, Set<String> taken) {
  final strength =
      (troopCount(army.units) + army.guns * gunWorth) * army.morale / 100;
  // With [edge]: what high ground is worth to the army.
  bool beatable(String id, double edge) =>
      state.provinces[id]!.ownerId == army.ownerId ||
      strength * edge >=
          botAttackRatio * defenceOf(state, map, id, army.ownerId);
  double edgeBy(String roadId, String cityId) {
    final climb = approachSlope(map, cityId, roadId);
    return highGroundFactor(-climb) / highGroundFactor(climb);
  }

  String? best;
  var bestDays = double.infinity;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId == army.ownerId || taken.contains(id)) continue;
    // Not even from the best ground: no need to look for a way.
    if (!beatable(id, highGroundBonus)) continue;
    final way = findPath(state, map, army, army.provinceId, id);
    if (way == null) continue;
    // Every city it would enter: every road's far end.
    var at = army.provinceId;
    final canEnterAll = way.path.every((roadId) {
      at = map.road(roadId).otherEnd(at);
      return beatable(at, edgeBy(roadId, at));
    });
    if (!canEnterAll) continue;
    if (way.days < bestDays) {
      best = id;
      bestDays = way.days;
    }
  }
  return best;
}

/// How strongly [provinceId] would be defended against [playerId] now:
/// (men + guns × gunWorth) × morale of its garrison (a neutral one too) and
/// of every other player's army standing in the city, times the city and
/// terrain bonus (as in a battle, before luck). 0 for an empty neutral
/// city.
double defenceOf(
  GameState state,
  GameMap map,
  String provinceId,
  String playerId,
) {
  final province = state.provinces[provinceId]!;
  var strength =
      (troopCount(province.garrison) + province.guns * gunWorth) *
      province.morale /
      100;
  for (final a in state.armies) {
    if (a.ownerId != playerId &&
        a.roadId == null &&
        a.provinceId == provinceId) {
      strength += (troopCount(a.units) + a.guns * gunWorth) * a.morale / 100;
    }
  }
  return strength * cityDefenceBonus(state, map, provinceId);
}
