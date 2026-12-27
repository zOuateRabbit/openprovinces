import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';

/// Recruitment bonus of a player's own capital. (placeholder)
const capitalFactor = 3.0;

/// Recruitment malus while an enemy army stands in the city. (placeholder)
const occupiedFactor = 0.25;

/// Men per story day that [provinceId] recruits; 0 if neutral.
double recruitsPerDay(GameState state, GameMap map, String provinceId) =>
    map.province(provinceId).baseRecruitment *
    provinceFactor(state, provinceId);

/// What multiplies [provinceId]'s recruitment and production: × 3 for its
/// owner's own capital, × morale / 100, × 0.25 while an enemy army stands
/// in the city; 0 if neutral.
double provinceFactor(GameState state, String provinceId) {
  final province = state.provinces[provinceId]!;
  final owner = province.ownerId;
  if (owner == null) return 0;
  final ownCapital = state.players.any(
    (p) => p.id == owner && p.capitalId == provinceId,
  );
  final occupied = state.armies.any(
    (a) => a.ownerId != owner && a.roadId == null && a.provinceId == provinceId,
  );
  return (ownCapital ? capitalFactor : 1) *
      province.morale /
      100 *
      (occupied ? occupiedFactor : 1);
}

/// [state] after [elapsed] story time of recruitment: each owned province
/// gathers recruits, and every whole man joins its garrison.
GameState recruit(GameState state, GameMap map, Duration elapsed) {
  final days = elapsed.inMicroseconds / Duration.microsecondsPerDay;
  return state.copyWith(
    provinces: {
      for (final MapEntry(key: id, value: province) in state.provinces.entries)
        id: _recruited(province, recruitsPerDay(state, map, id) * days),
    },
  );
}

/// [province] with [amount] more recruits; whole men join the garrison.
ProvinceState _recruited(ProvinceState province, double amount) {
  if (amount == 0) return province;
  final total = province.recruitment + amount;
  final whole = total.floor();
  if (whole == 0) return province.copyWith(recruitment: total);
  return province.copyWith(
    recruitment: total - whole,
    garrison: {
      ...province.garrison,
      // MVP: infantry only.
      'infantry': (province.garrison['infantry'] ?? 0) + whole,
    },
  );
}
