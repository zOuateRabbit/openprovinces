import '../model/game_map.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'armies.dart';
import 'buildings.dart';
import 'forced_march.dart';
import 'gather.dart';
import 'guns.dart';
import 'merge.dart';
import 'orders.dart';
import 'railways.dart';
import 'range_fire.dart';
import 'recruitment.dart';

/// A player's order as data: what the app sends and the server applies,
/// stored as JSON (see [toJson], [Order.fromJson]). [apply] gives it as
/// [playerId] through the same function the rules have for it, which
/// throws (an ArgumentError or a StateError saying why) if it isn't
/// allowed. Who gives it isn't part of the order: the one applying it
/// knows (the app's player, or the orders table's row).
sealed class Order {
  const Order();

  /// [state] with this order given by [playerId].
  GameState apply(GameState state, GameMap map, String playerId);

  /// [apply], unless the match is over: then a StateError says so. What
  /// the app and the server use for a player's orders.
  GameState give(GameState state, GameMap map, String playerId) {
    if (state.victory != null) throw StateError('The match is over');
    return apply(state, map, playerId);
  }

  /// Its name in JSON, e.g. "march".
  String get kind;

  /// This order as JSON: {"kind": "...", its fields...}.
  Map<String, dynamic> toJson() => {'kind': kind, ..._fields()};

  Map<String, dynamic> _fields();

  /// An order read back from [toJson]'s JSON. Throws a [FormatException]
  /// for an unknown kind or a missing field.
  factory Order.fromJson(Map<String, dynamic> json) {
    try {
      return _fromJson(json);
    } on TypeError catch (e) {
      // A field missing or of the wrong type
      throw FormatException('Bad ${json['kind']} order: $e');
    } on ArgumentError catch (e) {
      // An unknown building, rush or fire mode name
      throw FormatException('Bad ${json['kind']} order: ${e.message}');
    }
  }

  @override
  String toString() => 'Order(${toJson()})';
}

Order _fromJson(Map<String, dynamic> j) {
  String s(String k) => j[k] as String;
  int i(String k) => j[k] as int;
  double d(String k) => (j[k] as num).toDouble();
  return switch (j['kind']) {
    'march' => MarchOrder(s('armyId'), s('destination')),
    'marchTo' => MarchToOrder(s('armyId'), s('roadId'), d('km')),
    'addStop' => AddStopOrder(
      s('armyId'),
      j['provinceId'] != null
          ? Waypoint.city(s('provinceId'))
          : Waypoint.onRoad(s('roadId'), d('km')),
    ),
    'gather' => GatherOrder(
      (j['armyIds'] as List).map((e) => e as String).toList(),
      j['provinceId'] != null
          ? Waypoint.city(s('provinceId'))
          : Waypoint.onRoad(s('roadId'), d('km')),
    ),
    'stop' => StopOrder(s('armyId')),
    'bombard' => BombardOrder(
      s('armyId'),
      BombardTarget(
        armyId: j['targetArmyId'] as String?,
        provinceId: s('targetProvinceId'),
      ),
      d('km'),
    ),
    'fireMode' => FireModeOrder(s('armyId'), FireMode.values.byName(s('mode'))),
    'forcedMarch' => ForcedMarchOrder(s('armyId'), j['on'] as bool),
    'raiseArmy' => RaiseArmyOrder(s('provinceId'), i('men')),
    'reinforce' => ReinforceOrder(s('armyId'), i('men')),
    'leaveGarrison' => LeaveGarrisonOrder(s('armyId'), i('men')),
    'merge' => MergeOrder(
      (j['armyIds'] as List).map((e) => e as String).toList(),
    ),
    'split' => SplitOrder(s('armyId'), i('men'), i('guns')),
    'troopTarget' => TroopTargetOrder(s('armyId'), j['men'] as int?),
    'armyGunTarget' => ArmyGunTargetOrder(s('armyId'), j['guns'] as int?),
    'cityGunTarget' => CityGunTargetOrder(s('provinceId'), i('guns')),
    'takeGuns' => TakeGunsOrder(s('armyId'), i('guns')),
    'leaveGuns' => LeaveGunsOrder(s('armyId'), i('guns')),
    'build' => BuildOrder(
      s('provinceId'),
      Building.values.byName(s('building')),
    ),
    'cancelBuild' => CancelBuildOrder(s('provinceId'), i('index')),
    'rush' => RushOrder(s('provinceId'), Rush.values.byName(s('rush'))),
    'pauseRailways' => PauseRailwaysOrder(s('provinceId'), j['paused'] as bool),
    'convertTrack' => ConvertTrackOrder(s('provinceId'), j['convert'] as bool),
    'pauseRecruitment' => PauseRecruitmentOrder(
      s('provinceId'),
      j['paused'] as bool,
    ),
    final kind => throw FormatException('Unknown order: $kind'),
  };
}

// --- Armies: marching and firing -------------------------------------------------

/// Army [armyId] sent to [destination]'s city (see [orderMove]).
final class MarchOrder extends Order {
  final String armyId, destination;
  const MarchOrder(this.armyId, this.destination);
  @override
  String get kind => 'march';
  @override
  Map<String, dynamic> _fields() => {
    'armyId': armyId,
    'destination': destination,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderMove(state, map, playerId, armyId, destination);
}

/// Army [armyId] sent to a spot on road [roadId], [km] from its provinceA
/// end (see [orderMoveTo]).
final class MarchToOrder extends Order {
  final String armyId, roadId;
  final double km;
  const MarchToOrder(this.armyId, this.roadId, this.km);
  @override
  String get kind => 'marchTo';
  @override
  Map<String, dynamic> _fields() => {
    'armyId': armyId,
    'roadId': roadId,
    'km': km,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderMoveTo(state, map, playerId, armyId, roadId, km);
}

/// A [stop] added to army [armyId]'s route (see [orderAddStop]).
final class AddStopOrder extends Order {
  final String armyId;
  final Waypoint stop;
  const AddStopOrder(this.armyId, this.stop);
  @override
  String get kind => 'addStop';
  @override
  Map<String, dynamic> _fields() => {
    'armyId': armyId,
    if (stop.provinceId != null) 'provinceId': stop.provinceId,
    if (stop.roadId != null) 'roadId': stop.roadId,
    if (stop.km != null) 'km': stop.km,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderAddStop(state, map, playerId, armyId, stop);
}

/// Armies [armyIds] sent to [place], to merge there (see [orderGather]).
final class GatherOrder extends Order {
  final List<String> armyIds;
  final Waypoint place;
  const GatherOrder(this.armyIds, this.place);
  @override
  String get kind => 'gather';
  @override
  Map<String, dynamic> _fields() => {
    'armyIds': armyIds,
    if (place.provinceId != null) 'provinceId': place.provinceId,
    if (place.roadId != null) 'roadId': place.roadId,
    if (place.km != null) 'km': place.km,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderGather(state, map, playerId, armyIds, place);
}

/// Army [armyId] halted where it is (see [orderStop]).
final class StopOrder extends Order {
  final String armyId;
  const StopOrder(this.armyId);
  @override
  String get kind => 'stop';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderStop(state, playerId, armyId);
}

/// Army [armyId]'s guns bombarding [target] from [km] (see
/// [orderBombard]).
final class BombardOrder extends Order {
  final String armyId;
  final BombardTarget target;
  final double km;
  const BombardOrder(this.armyId, this.target, this.km);
  @override
  String get kind => 'bombard';
  @override
  Map<String, dynamic> _fields() => {
    'armyId': armyId,
    'targetArmyId': target.armyId,
    'targetProvinceId': target.provinceId,
    'km': km,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderBombard(state, map, playerId, armyId, target, km);
}

/// Army [armyId]'s fire mode set to [mode] (see [setFireMode]).
final class FireModeOrder extends Order {
  final String armyId;
  final FireMode mode;
  const FireModeOrder(this.armyId, this.mode);
  @override
  String get kind => 'fireMode';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'mode': mode.name};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setFireMode(state, playerId, armyId, mode);
}

/// Army [armyId]'s forced march turned [on] or off (see
/// [setForcedMarch]).
final class ForcedMarchOrder extends Order {
  final String armyId;
  final bool on;
  const ForcedMarchOrder(this.armyId, this.on);
  @override
  String get kind => 'forcedMarch';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'on': on};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setForcedMarch(state, playerId, armyId, on);
}

// --- Armies: men and guns --------------------------------------------------------

/// A new army of [men] raised from [provinceId]'s garrison (see
/// [raiseArmy]).
final class RaiseArmyOrder extends Order {
  final String provinceId;
  final int men;
  const RaiseArmyOrder(this.provinceId, this.men);
  @override
  String get kind => 'raiseArmy';
  @override
  Map<String, dynamic> _fields() => {'provinceId': provinceId, 'men': men};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      raiseArmy(state, playerId, provinceId, men);
}

/// [men] of the garrison into army [armyId] (see [reinforce]).
final class ReinforceOrder extends Order {
  final String armyId;
  final int men;
  const ReinforceOrder(this.armyId, this.men);
  @override
  String get kind => 'reinforce';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'men': men};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      reinforce(state, playerId, armyId, men);
}

/// [men] of army [armyId] left in the garrison (see [leaveGarrison]).
final class LeaveGarrisonOrder extends Order {
  final String armyId;
  final int men;
  const LeaveGarrisonOrder(this.armyId, this.men);
  @override
  String get kind => 'leaveGarrison';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'men': men};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      leaveGarrison(state, playerId, armyId, men);
}

/// Armies [armyIds] merged into one (see [mergeArmies]).
final class MergeOrder extends Order {
  final List<String> armyIds;
  const MergeOrder(this.armyIds);
  @override
  String get kind => 'merge';
  @override
  Map<String, dynamic> _fields() => {'armyIds': armyIds};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      mergeArmies(state, map, playerId, armyIds);
}

/// [men] and [guns] of army [armyId] split off into a new army (see
/// [splitArmy]).
final class SplitOrder extends Order {
  final String armyId;
  final int men, guns;
  const SplitOrder(this.armyId, this.men, this.guns);
  @override
  String get kind => 'split';
  @override
  Map<String, dynamic> _fields() => {
    'armyId': armyId,
    'men': men,
    'guns': guns,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      splitArmy(state, playerId, armyId, men: men, guns: guns);
}

/// Army [armyId]'s troop target set to [men], null for none (see
/// [setTroopTarget]).
final class TroopTargetOrder extends Order {
  final String armyId;
  final int? men;
  const TroopTargetOrder(this.armyId, this.men);
  @override
  String get kind => 'troopTarget';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'men': men};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setTroopTarget(state, playerId, armyId, men);
}

/// Army [armyId]'s gun target set to [guns], null for none (see
/// [setArmyGunTarget]).
final class ArmyGunTargetOrder extends Order {
  final String armyId;
  final int? guns;
  const ArmyGunTargetOrder(this.armyId, this.guns);
  @override
  String get kind => 'armyGunTarget';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'guns': guns};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setArmyGunTarget(state, playerId, armyId, guns);
}

/// [provinceId]'s city gun target set to [guns] (see [setGunTarget]).
final class CityGunTargetOrder extends Order {
  final String provinceId;
  final int guns;
  const CityGunTargetOrder(this.provinceId, this.guns);
  @override
  String get kind => 'cityGunTarget';
  @override
  Map<String, dynamic> _fields() => {'provinceId': provinceId, 'guns': guns};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setGunTarget(state, playerId, provinceId, guns);
}

/// [guns] of the city's guns into army [armyId] (see [takeGuns]).
final class TakeGunsOrder extends Order {
  final String armyId;
  final int guns;
  const TakeGunsOrder(this.armyId, this.guns);
  @override
  String get kind => 'takeGuns';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'guns': guns};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      takeGuns(state, playerId, armyId, guns);
}

/// [guns] of army [armyId]'s guns left in the city (see [leaveGuns]).
final class LeaveGunsOrder extends Order {
  final String armyId;
  final int guns;
  const LeaveGunsOrder(this.armyId, this.guns);
  @override
  String get kind => 'leaveGuns';
  @override
  Map<String, dynamic> _fields() => {'armyId': armyId, 'guns': guns};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      leaveGuns(state, playerId, armyId, guns);
}

// --- Cities ------------------------------------------------------------------------

/// [building] (or its next level, or its repair) ordered in [provinceId]
/// (see [orderBuild]).
final class BuildOrder extends Order {
  final String provinceId;
  final Building building;
  const BuildOrder(this.provinceId, this.building);
  @override
  String get kind => 'build';
  @override
  Map<String, dynamic> _fields() => {
    'provinceId': provinceId,
    'building': building.name,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderBuild(state, playerId, provinceId, building);
}

/// The [index]th building of [provinceId]'s queue cancelled (see
/// [cancelQueued]).
final class CancelBuildOrder extends Order {
  final String provinceId;
  final int index;
  const CancelBuildOrder(this.provinceId, this.index);
  @override
  String get kind => 'cancelBuild';
  @override
  Map<String, dynamic> _fields() => {'provinceId': provinceId, 'index': index};
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      cancelQueued(state, playerId, provinceId, index);
}

/// [provinceId]'s construction rushed (see [orderRush]).
final class RushOrder extends Order {
  final String provinceId;
  final Rush rush;
  const RushOrder(this.provinceId, this.rush);
  @override
  String get kind => 'rush';
  @override
  Map<String, dynamic> _fields() => {
    'provinceId': provinceId,
    'rush': rush.name,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      orderRush(state, playerId, provinceId, rush);
}

/// [provinceId]'s railway station [paused] or put back to work (see
/// [setRailwaysPaused]).
final class PauseRailwaysOrder extends Order {
  final String provinceId;
  final bool paused;
  const PauseRailwaysOrder(this.provinceId, this.paused);
  @override
  String get kind => 'pauseRailways';
  @override
  Map<String, dynamic> _fields() => {
    'provinceId': provinceId,
    'paused': paused,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setRailwaysPaused(state, playerId, provinceId, paused);
}

/// [provinceId]'s railway station told to [convert] the track of another
/// gauge, or to keep it (see [setConvertsTrack]).
final class ConvertTrackOrder extends Order {
  final String provinceId;
  final bool convert;
  const ConvertTrackOrder(this.provinceId, this.convert);
  @override
  String get kind => 'convertTrack';
  @override
  Map<String, dynamic> _fields() => {
    'provinceId': provinceId,
    'convert': convert,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setConvertsTrack(state, playerId, provinceId, convert);
}

/// [provinceId]'s recruitment [paused] or resumed (see
/// [setRecruitmentPaused]).
final class PauseRecruitmentOrder extends Order {
  final String provinceId;
  final bool paused;
  const PauseRecruitmentOrder(this.provinceId, this.paused);
  @override
  String get kind => 'pauseRecruitment';
  @override
  Map<String, dynamic> _fields() => {
    'provinceId': provinceId,
    'paused': paused,
  };
  @override
  GameState apply(GameState state, GameMap map, String playerId) =>
      setRecruitmentPaused(state, playerId, provinceId, paused);
}
