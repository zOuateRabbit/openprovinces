import 'match_state.dart' show Battle, Building, VictoryCondition;

/// Something that happened in a match, for the events list: what, where,
/// who, and when (story time). The engine adds them as they happen; they
/// stay in GameState.events for the whole match.
///
/// `sealed`: these are all the kinds there are, so a `switch` over a
/// GameEvent must handle every one of them (the analyzer checks).
sealed class GameEvent {
  const GameEvent(this.time, this.provinceId, {this.roadId, this.battleNumber});

  final DateTime time;

  /// The city it happened in or near: clicking the event selects it.
  final String provinceId;

  /// The road it happened on (near [provinceId]), or null: in the city.
  final String? roadId;

  /// The battle it happened in (its [Battle.number]), or null: not in one.
  /// Clicking it opens that battle's report.
  final int? battleNumber;
}

/// Enemies met in a city, or on a road, and started fighting.
class BattleStarted extends GameEvent {
  BattleStarted(
    super.time,
    super.provinceId,
    List<String> playerIds, {
    super.roadId,
    super.battleNumber,
  }) : playerIds = List.unmodifiable(playerIds);

  /// The sides, the city's owner first if it fights.
  final List<String> playerIds;
}

/// A battle's recap at story midnight: the men each side lost that day.
class BattleDay extends GameEvent {
  BattleDay(
    super.time,
    super.provinceId,
    this.day,
    Map<String, int> losses, {
    super.roadId,
    super.battleNumber,
  }) : losses = Map.unmodifiable(losses);

  /// 1 for the battle's first (possibly short) day, then 2, 3...
  final int day;
  final Map<String, int> losses;
}

/// A battle is over: one side is left, or none.
class BattleEnded extends GameEvent {
  BattleEnded(
    super.time,
    super.provinceId,
    this.winnerId,
    Map<String, int> losses, {
    super.roadId,
    super.battleNumber,
  }) : losses = Map.unmodifiable(losses);

  /// The side left standing, or null if nobody is.
  final String? winnerId;

  /// The men each side lost over the whole battle.
  final Map<String, int> losses;
}

/// A city changed hands.
class ProvinceCaptured extends GameEvent {
  const ProvinceCaptured(
    super.time,
    super.provinceId,
    this.ownerId,
    this.previousOwnerId,
  );

  final String ownerId;
  final String? previousOwnerId; // null: it was neutral
}

/// A captured city rose against its owner and went back to its previous
/// owner, or neutral. Part of its garrison may have fled.
class ProvinceRebelled extends GameEvent {
  const ProvinceRebelled(
    super.time,
    super.provinceId,
    this.fromOwnerId,
    this.toOwnerId, {
    this.fledMen = 0,
    this.fledToId,
  });

  final String fromOwnerId; // the owner it rose against
  final String? toOwnerId; // null: it went neutral

  /// The garrison's men who fled as an army, toward [fledToId] (one of
  /// [fromOwnerId]'s cities); 0 if none did.
  final int fledMen;
  final String? fledToId;
}

/// A building (or one of its levels) was finished, or repaired, in a city.
class BuildingFinished extends GameEvent {
  const BuildingFinished(
    super.time,
    super.provinceId,
    this.ownerId,
    this.building, {
    this.repaired = false,
    this.level = 1,
  });

  final String ownerId;
  final Building building;
  final bool repaired; // true: a repair, not a new building
  final int level; // the level built (1: the building), or repaired
}

/// The railway along a road [ownerId] holds whole now works from one city
/// to the other: laid, or repaired. Or, [converted], it is now all of their
/// gauge.
class RailwayFinished extends GameEvent {
  const RailwayFinished(
    super.time,
    super.provinceId,
    this.ownerId, {
    required String super.roadId,
    this.repaired = false,
    this.converted = false,
  });

  final String ownerId;
  final bool repaired; // true: a repair, not a new line
  final bool converted; // true: from another gauge
}

/// A railway was cut: [ownerId] lost some of the road it runs along, and
/// that part no longer works. At most one a day for a road.
class RailwayCut extends GameEvent {
  const RailwayCut(
    super.time,
    super.provinceId,
    this.ownerId, {
    required String super.roadId,
  });

  final String ownerId;
}

/// An army's morale broke: it left the battle for one of its owner's
/// cities.
class ArmyBroke extends GameEvent {
  const ArmyBroke(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName,
    this.retreatToId, {
    super.roadId,
    super.battleNumber,
  });

  final String ownerId;
  final String armyName; // kept: the army may be gone when the event is read
  final String retreatToId;
}

/// An army's morale broke with nowhere to go: it laid down its arms.
class ArmySurrendered extends GameEvent {
  const ArmySurrendered(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName,
    this.men, {
    super.battleNumber,
  });

  final String ownerId;
  final String armyName;
  final int men;
}

/// An army fought to its last man.
class ArmyDestroyed extends GameEvent {
  const ArmyDestroyed(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName, {
    super.roadId,
    super.battleNumber,
  });

  final String ownerId;
  final String armyName;
}

/// A forced march wore an army out: its morale fell to the floor, and it
/// marches on at a normal pace.
class ArmyExhausted extends GameEvent {
  const ArmyExhausted(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName, {
    super.roadId,
  });

  final String ownerId;
  final String armyName;
}

/// An army's guns began shelling a target at range: an enemy army, or a
/// city's garrison. [provinceId] (and [roadId]) is where the target is.
class ShellingStarted extends GameEvent {
  const ShellingStarted(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName,
    this.targetOwnerId,
    this.targetArmyName, {
    super.roadId,
  });

  final String ownerId; // who fires
  final String armyName; // kept: the army may be gone when the event is read
  final String targetOwnerId; // the target's side (neutral for a garrison)

  /// The army shelled; null: the garrison of [provinceId]'s city.
  final String? targetArmyName;
}

/// A shelling is over: its target gone, out of range or no longer
/// allowed, a new target, or its army moved, gone or holding fire.
class ShellingEnded extends GameEvent {
  const ShellingEnded(
    super.time,
    super.provinceId,
    this.ownerId,
    this.armyName,
    this.targetOwnerId,
    this.targetArmyName,
    this.men,
    this.startedAt, {
    super.roadId,
  });

  final String ownerId;
  final String armyName;
  final String targetOwnerId;
  final String? targetArmyName; // null: the garrison of [provinceId]'s city

  /// The men it killed, from [startedAt] to [time].
  final int men;
  final DateTime startedAt;
}

/// A city's factory made the last gun it needed: the city has its target
/// number of guns.
class GunTargetReached extends GameEvent {
  const GunTargetReached(super.time, super.provinceId, this.ownerId, this.guns);

  final String ownerId;
  final int guns; // its target
}

/// A nation has no city and no army left: it is out of the match.
/// [provinceId] is the capital it had, as in the three events below.
class NationDefeated extends GameEvent {
  const NationDefeated(super.time, super.provinceId, this.playerId);

  final String playerId;
}

/// A nation holds a victory [condition]: it wins at [wonAt] if it still
/// does then.
class VictoryNear extends GameEvent {
  const VictoryNear(
    super.time,
    super.provinceId,
    this.playerId,
    this.condition,
    this.wonAt,
  );

  final String playerId;
  final VictoryCondition condition;
  final DateTime wonAt;
}

/// A nation about to win by [condition] doesn't hold it any more.
class VictoryPrevented extends GameEvent {
  const VictoryPrevented(
    super.time,
    super.provinceId,
    this.playerId,
    this.condition,
  );

  final String playerId;
  final VictoryCondition condition;
}

/// The match is over: [winnerId] won it by [condition] (null: nobody, the
/// last nations fell together).
class MatchWon extends GameEvent {
  const MatchWon(super.time, super.provinceId, this.winnerId, this.condition);

  final String? winnerId;
  final VictoryCondition condition;
}

/// A nation's stock couldn't pay its buildings' upkeep: none of them work
/// until it can. [provinceId] is its capital.
class BuildingsStopped extends GameEvent {
  const BuildingsStopped(super.time, super.provinceId, this.playerId);

  final String playerId;
}

/// A nation's stock pays its buildings' upkeep again: they work again.
/// [provinceId] is its capital.
class BuildingsRestarted extends GameEvent {
  const BuildingsRestarted(super.time, super.provinceId, this.playerId);

  final String playerId;
}
