import 'dart:math' as math;

import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'railways.dart';
import 'road_control.dart';

/// What a city linked by rail to its nation's capital produces more (food,
/// materials and money, not recruits). (placeholder)
const railLinkBonus = 0.25;

/// What the capital produces more for each city linked to it, up to
/// [capitalLinkBonusMax]. (placeholders)
const capitalLinkBonus = 0.05;
const capitalLinkBonusMax = 0.25;

/// The share of these bonuses for a city whose goods have to change trains
/// on the way, from one gauge to the other. (placeholder)
const otherGaugeLinkShare = 0.5;

/// How a city is linked by rail to its nation's capital: by track of one
/// gauge all the way ([direct]), or changing trains ([changing]).
enum RailLink { direct, changing }

/// The cities of [playerId] linked by rail to its capital, by province id
/// (without the capital itself). Linked: a chain of roads goes there, each
/// with working track all along and wholly held by [playerId], through
/// cities it owns. None if it lost its capital.
Map<String, RailLink> railLinks(GameState state, GameMap map, String playerId) {
  if (state.railways.isEmpty) return const {};
  bool owns(String id) => state.provinces[id]!.ownerId == playerId;
  final capital = state.players.firstWhere((p) => p.id == playerId).capitalId;
  if (!owns(capital)) return const {};
  final open = {
    for (final id in state.railways.keys)
      if (map.road(id) case final road
          when owns(road.provinceA) &&
              owns(road.provinceB) &&
              stretchesOf(state, road).every((s) => s.ownerId == playerId) &&
              railwayWhole(state, road))
        id,
  };

  /// The cities reached from the capital along the open [roads].
  Set<String> reached(Set<String> roads) {
    final seen = {capital};
    final next = [capital];
    while (next.isNotEmpty) {
      final city = next.removeLast();
      for (final road in map.roadsOf(city)) {
        if (!roads.contains(road.id)) continue;
        final other = road.otherEnd(city);
        if (seen.add(other)) next.add(other);
      }
    }
    return seen;
  }

  final direct = {
    for (final gauge in RailGauge.values)
      ...reached({
        for (final id in open)
          if (trackNotOf(state.railways[id]!, gauge).isEmpty) id,
      }),
  };
  return {
    for (final city in reached(open))
      if (city != capital)
        city: direct.contains(city) ? RailLink.direct : RailLink.changing,
  };
}

/// What each city of [playerId] multiplies its production by for its rail
/// links (see [railLinks]), by province id; a city not in it: by 1.
Map<String, double> railLinkFactors(
  GameState state,
  GameMap map,
  String playerId,
) {
  final links = railLinks(state, map, playerId);
  if (links.isEmpty) return const {};
  double share(RailLink link) => switch (link) {
    RailLink.direct => 1,
    RailLink.changing => otherGaugeLinkShare,
  };
  final capital = state.players.firstWhere((p) => p.id == playerId).capitalId;
  final linked = links.values.fold(0.0, (sum, link) => sum + share(link));
  return {
    for (final MapEntry(key: city, value: link) in links.entries)
      city: 1 + railLinkBonus * share(link),
    capital: 1 + math.min(capitalLinkBonus * linked, capitalLinkBonusMax),
  };
}
