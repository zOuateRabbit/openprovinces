import '../model/game_state.dart';
import '../model/match_state.dart';

// What gives points. (placeholders, to tune by playing)
const pointsPerCity = 10.0;
const pointsPerCapital = 10.0; // on top of the city's
const pointsPerBuildingLevel = 2.0;
const menPerPoint = 2000;
const gunsPerPoint = 20;

/// A nation's points, by what gives them.
class Points {
  final double cities;
  final double capitals; // any nation's, for who holds it
  final double buildings; // a damaged one gives none until repaired
  final double men; // in armies and garrisons
  final double guns; // in armies and cities

  const Points({
    this.cities = 0,
    this.capitals = 0,
    this.buildings = 0,
    this.men = 0,
    this.guns = 0,
  });

  double get total => cities + capitals + buildings + men + guns;
}

/// The points of [playerId] in [state]; null: those of the neutral cities.
Points pointsOf(GameState state, String? playerId) {
  final capitals = {for (final p in state.players) p.capitalId};
  var cities = 0, held = 0, levels = 0, men = 0, guns = 0;
  for (final MapEntry(key: id, value: p) in state.provinces.entries) {
    if (p.ownerId != playerId) continue;
    cities++;
    if (capitals.contains(id)) held++;
    for (final building in p.buildings) {
      if (!p.damaged.contains(building)) levels += p.levelOf(building);
    }
    men += troopCount(p.garrison);
    guns += p.guns;
  }
  for (final army in state.armies) {
    if (army.ownerId != playerId) continue;
    men += troopCount(army.units);
    guns += army.guns;
  }
  return Points(
    cities: cities * pointsPerCity,
    capitals: held * pointsPerCapital,
    buildings: levels * pointsPerBuildingLevel,
    men: men / menPerPoint,
    guns: guns / gunsPerPoint,
  );
}

/// The share of all the points of the map that [playerId] has, in percent.
/// The neutral cities' points count in the whole: a share, so that no map
/// needs a target of its own.
double pointsShare(GameState state, String playerId) {
  final own = pointsOf(state, playerId).total;
  var all = pointsOf(state, null).total;
  for (final p in state.players) {
    all += pointsOf(state, p.id).total;
  }
  return all == 0 ? 0 : own * 100 / all;
}
