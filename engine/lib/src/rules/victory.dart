import '../model/events.dart';
import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'points.dart';

/// How long a condition has to be held before it wins the match.
/// (placeholder)
const victoryHold = Duration(days: 1);

/// When [claim] wins the match, if its condition is held until then.
DateTime wonAt(VictoryClaim claim) => claim.since.add(victoryHold);

/// When the first of [state]'s claims wins the match; null: no claim.
DateTime? nextVictory(GameState state) {
  DateTime? first;
  for (final claim in state.claims) {
    final at = wonAt(claim);
    if (first == null || at.isBefore(first)) first = at;
  }
  return first;
}

/// Whether [playerId] meets [condition] right now, if the match's settings
/// have it.
bool meets(GameState state, String playerId, VictoryCondition condition) {
  final rules = state.settings.victory;
  switch (condition) {
    case VictoryCondition.enemiesDefeated:
      return state.players.every((p) => p.eliminated == (p.id != playerId));
    case VictoryCondition.allCapitals:
      return rules.allCapitals &&
          state.players.every(
            (p) => state.provinces[p.capitalId]!.ownerId == playerId,
          );
    case VictoryCondition.provinceShare:
      final percent = rules.provincePercent;
      if (percent == null) return false;
      final all = state.provinces.values;
      final held = all.where((p) => p.ownerId == playerId).length;
      return held * 100 >= percent * all.length;
    case VictoryCondition.pointsShare:
      final percent = rules.pointsPercent;
      return percent != null && pointsShare(state, playerId) >= percent;
  }
}

/// [state] once it is checked who is out, and whether the match is won.
///
/// A nation with no city and no army left is defeated, for good. The last
/// one standing wins at once (nobody, if the last ones fall together). The
/// other conditions of the match's settings (see VictoryRules) win once
/// held for [victoryHold] without a break: meanwhile they are
/// [GameState.claims]. Once won, a match stays as it is: see advance().
///
/// A match of a single nation has nobody to beat: it is never won.
GameState checkVictory(GameState state, GameMap map) {
  if (state.victory != null || state.players.length < 2) return state;
  final now = state.gameTime;
  final events = <GameEvent>[];

  // Who is out.
  final alive = {
    for (final p in state.provinces.values) ?p.ownerId,
    for (final a in state.armies) a.ownerId,
  };
  var next = state;
  final fallen = [
    for (final p in state.players)
      if (!p.eliminated && !alive.contains(p.id)) p,
  ];
  if (fallen.isNotEmpty) {
    next = state.copyWith(
      players: [
        for (final p in state.players) fallen.contains(p) ? p.defeated() : p,
      ],
    );
    for (final p in fallen) {
      events.add(NationDefeated(now, p.capitalId, p.id));
    }
  }

  GameState won(Player? winner, VictoryCondition condition) => next
      .copyWith(claims: const [], victory: Victory(winner?.id, condition, now))
      .withEvents([
        ...events,
        MatchWon(
          now,
          (winner ?? state.players.first).capitalId,
          winner?.id,
          condition,
        ),
      ]);

  final left = [
    for (final p in next.players)
      if (!p.eliminated) p,
  ];
  if (left.length < 2) {
    return won(left.firstOrNull, VictoryCondition.enemiesDefeated);
  }

  // The conditions held: those held before go on from when they began.
  final claims = <VictoryClaim>[];
  for (final p in left) {
    for (final condition in VictoryCondition.values) {
      final before = state.claims
          .where((c) => c.playerId == p.id && c.condition == condition)
          .firstOrNull;
      if (meets(next, p.id, condition)) {
        final claim = before ?? VictoryClaim(p.id, condition, now);
        claims.add(claim);
        if (before == null) {
          events.add(
            VictoryNear(now, p.capitalId, p.id, condition, wonAt(claim)),
          );
        }
      } else if (before != null) {
        events.add(VictoryPrevented(now, p.capitalId, p.id, condition));
      }
    }
  }
  final due = [
    for (final c in claims)
      if (!wonAt(c).isAfter(now)) c,
  ]..sort((a, b) => a.since.compareTo(b.since));
  if (due.firstOrNull case final claim?) {
    return won(left.firstWhere((p) => p.id == claim.playerId), claim.condition);
  }
  return next.copyWith(claims: claims).withEvents(events);
}
