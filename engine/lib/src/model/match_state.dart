/// The raw resources a nation produces and spends.
enum Resource { money, food, materials }

/// A player in a match: a human or a bot.
class Player {
  final String id;
  final String name;
  final bool isBot;
  final String capitalId; // the capital province they picked: their nation
  final bool eliminated;

  /// The gauge of the track its stations lay (see railways.dart).
  final RailGauge gauge;

  const Player({
    required this.id,
    required this.name,
    required this.capitalId,
    this.isBot = false,
    this.eliminated = false,
    this.gauge = RailGauge.standard,
  });

  /// This player out of the match.
  Player defeated() => Player(
    id: id,
    name: name,
    capitalId: capitalId,
    isBot: isBot,
    eliminated: true,
    gauge: gauge,
  );
}

/// What can win a match (see victory.dart).
enum VictoryCondition {
  enemiesDefeated,
  allCapitals,
  provinceShare,
  pointsShare,
}

/// A player holding a [condition] that will win the match, [since] when.
class VictoryClaim {
  final String playerId;
  final VictoryCondition condition;
  final DateTime since;

  const VictoryClaim(this.playerId, this.condition, this.since);
}

/// How a match ended: who won it (null: nobody, the last nations fell
/// together), by which [condition], and when.
class Victory {
  final String? winnerId;
  final VictoryCondition condition;
  final DateTime time;

  const Victory(this.winnerId, this.condition, this.time);
}

/// How far apart a railway's rails are: a train only runs on its own.
enum RailGauge { standard, wide }

/// What a city can build, paid from the national stock.
enum Building {
  recruitmentOffice,
  barracks,
  fortress,
  farm,
  market,
  mine,
  sawmill,
  factory,
  railwayStation,
}

/// A building being built, or repaired, in a city.
class Construction {
  final Building building;
  final DateTime readyAt; // story time it is done
  final bool repair; // true: repairing a damaged one (all its levels)

  /// The level it builds (1: the building itself), or the one it repairs.
  final int level;

  const Construction(
    this.building,
    this.readyAt, {
    this.repair = false,
    this.level = 1,
  });
}

/// The gun a city's factory is making: one at a time.
class MakingGun {
  final DateTime startedAt; // story time it started (and was paid)
  final DateTime readyAt; // story time it is done

  const MakingGun(this.startedAt, this.readyAt);
}

/// What changes about a province during a match.
class ProvinceState {
  final String? ownerId; // null = neutral
  final String? previousOwnerId; // where a rebellion sends it back
  final String? homeOwnerId; // its owner when the match began; null = neutral
  final double morale; // 0–100
  final double recruitment; // recruits gathered, not yet a whole man
  final Map<String, int> garrison; // the city's own troops: men per unit type

  /// The buildings standing in the city, damaged or not, with their level
  /// (1 or more).
  final Map<Building, int> levels;

  /// The buildings standing in the city (at level 1 or more), damaged or
  /// not.
  Set<Building> get buildings => levels.keys.toSet();

  /// [building]'s level in the city: 0 if it isn't built.
  int levelOf(Building building) => levels[building] ?? 0;

  /// Those of [buildings] that are damaged, all their levels: they do
  /// nothing until repaired.
  final Set<Building> damaged;

  /// What the city is building now, or null: one thing at a time.
  final Construction? construction;

  /// What waits to be built after [construction], in order: each starts,
  /// and is paid, when the one before is done and the stock can pay it.
  final List<Building> queue;

  /// Whether its owner paused its recruitment (at its recruitment office).
  final bool recruitmentPaused;

  /// Whether its owner paused its railway station: it lays and repairs no
  /// track (see railways.dart).
  final bool railwaysPaused;

  /// Whether its railway station converts track of another gauge to its
  /// owner's; false: it keeps it, and only repairs it.
  final bool convertsTrack;

  /// The guns kept in the city: made by its factory, or left by armies.
  /// They fight with its garrison; armies take them.
  final int guns;

  /// The fraction of a gun its garrison has lost in battles, not yet a
  /// whole gun (see gunsAfterLosses).
  final double gunWear;

  /// The gun its factory is making now, or null.
  final MakingGun? makingGun;

  /// How many guns its owner wants kept in the city: its factory makes
  /// guns while it has fewer. 0: none made.
  final int targetGuns;

  /// Whether its owner's stock couldn't pay the buildings' upkeep: then
  /// none of the nation's buildings work, until it can (see payUpkeep).
  final bool unpaid;

  /// Whether it belongs to the player who owned it when the match began:
  /// a home province, not a conquest.
  bool get isHome => ownerId != null && ownerId == homeOwnerId;

  /// Whether [building] stands in the city, isn't damaged, and its upkeep
  /// is paid.
  bool works(Building building) =>
      buildings.contains(building) && !damaged.contains(building) && !unpaid;

  // Not `const`: the collections are copied into unmodifiable ones.
  // [buildings] stand at level 1, unless [levels] says otherwise.
  ProvinceState({
    this.ownerId,
    this.previousOwnerId,
    this.homeOwnerId,
    this.morale = 100,
    this.recruitment = 0,
    Map<String, int> garrison = const {},
    Set<Building> buildings = const {},
    Map<Building, int> levels = const {},
    Set<Building> damaged = const {},
    this.construction,
    List<Building> queue = const [],
    this.recruitmentPaused = false,
    this.railwaysPaused = false,
    this.convertsTrack = false,
    this.guns = 0,
    this.gunWear = 0,
    this.makingGun,
    this.targetGuns = 0,
    this.unpaid = false,
  }) : queue = List.unmodifiable(queue),
       garrison = Map.unmodifiable(garrison),
       levels = Map.unmodifiable({for (final b in buildings) b: 1, ...levels}),
       damaged = Set.unmodifiable(damaged);

  /// A copy of this province state with the given fields changed. (Owner
  /// changes build a new ProvinceState: copyWith can't set them to null;
  /// [withConstruction] sets or clears the construction, [withMakingGun]
  /// the gun being made. [buildings] sets them all at level 1.)
  ProvinceState copyWith({
    double? morale,
    double? recruitment,
    Map<String, int>? garrison,
    Set<Building>? buildings,
    Map<Building, int>? levels,
    Set<Building>? damaged,
    List<Building>? queue,
    bool? recruitmentPaused,
    bool? railwaysPaused,
    bool? convertsTrack,
    int? guns,
    double? gunWear,
    int? targetGuns,
    bool? unpaid,
  }) => ProvinceState(
    ownerId: ownerId,
    previousOwnerId: previousOwnerId,
    homeOwnerId: homeOwnerId,
    morale: morale ?? this.morale,
    recruitment: recruitment ?? this.recruitment,
    garrison: garrison ?? this.garrison,
    levels:
        levels ??
        (buildings == null ? this.levels : {for (final b in buildings) b: 1}),
    damaged: damaged ?? this.damaged,
    construction: construction,
    queue: queue ?? this.queue,
    recruitmentPaused: recruitmentPaused ?? this.recruitmentPaused,
    railwaysPaused: railwaysPaused ?? this.railwaysPaused,
    convertsTrack: convertsTrack ?? this.convertsTrack,
    guns: guns ?? this.guns,
    gunWear: gunWear ?? this.gunWear,
    makingGun: makingGun,
    targetGuns: targetGuns ?? this.targetGuns,
    unpaid: unpaid ?? this.unpaid,
  );

  /// A copy with [construction] as what the city builds (null: nothing).
  ProvinceState withConstruction(Construction? construction) => ProvinceState(
    ownerId: ownerId,
    previousOwnerId: previousOwnerId,
    homeOwnerId: homeOwnerId,
    morale: morale,
    recruitment: recruitment,
    garrison: garrison,
    levels: levels,
    damaged: damaged,
    construction: construction,
    queue: queue,
    recruitmentPaused: recruitmentPaused,
    railwaysPaused: railwaysPaused,
    convertsTrack: convertsTrack,
    guns: guns,
    gunWear: gunWear,
    makingGun: makingGun,
    targetGuns: targetGuns,
    unpaid: unpaid,
  );

  /// A copy with [gun] as the gun its factory makes (null: none).
  ProvinceState withMakingGun(MakingGun? gun) => ProvinceState(
    ownerId: ownerId,
    previousOwnerId: previousOwnerId,
    homeOwnerId: homeOwnerId,
    morale: morale,
    recruitment: recruitment,
    garrison: garrison,
    levels: levels,
    damaged: damaged,
    construction: construction,
    queue: queue,
    recruitmentPaused: recruitmentPaused,
    railwaysPaused: railwaysPaused,
    convertsTrack: convertsTrack,
    guns: guns,
    gunWear: gunWear,
    makingGun: gun,
    targetGuns: targetGuns,
    unpaid: unpaid,
  );

  /// The city as a new owner gets it: every building damaged (all its
  /// levels), the construction in progress and the queue lost, recruitment
  /// not paused but its railway station, if it has one, paused (its new
  /// owner chooses when to spend on track), no garrison or recruits, the
  /// gun being made lost and no gun target, [guns] of its guns kept (see
  /// capturedGunShare); the rest is set by the caller.
  ProvinceState takenBy({
    required String? ownerId,
    required String? previousOwnerId,
    required double morale,
    int guns = 0,
  }) => ProvinceState(
    ownerId: ownerId,
    previousOwnerId: previousOwnerId,
    homeOwnerId: homeOwnerId,
    morale: morale,
    levels: levels,
    damaged: buildings,
    railwaysPaused: levels.containsKey(Building.railwayStation),
    guns: guns,
  );
}

/// A stretch of a road held by one side. A road is a list of them, from its
/// provinceA end to its provinceB end, each starting where the one before
/// ends (see road_control.dart).
class RoadStretch {
  final String? ownerId; // null = neutral
  final double toKm; // where it ends, in km from the road's provinceA end

  const RoadStretch(this.ownerId, this.toKm);

  @override
  bool operator ==(Object other) =>
      other is RoadStretch && other.ownerId == ownerId && other.toKm == toKm;

  @override
  int get hashCode => Object.hash(ownerId, toKm);

  @override
  String toString() => 'RoadStretch(${ownerId ?? 'neutral'} to $toKm km)';
}

/// A part of a road, from [fromKm] to [toKm] (from its provinceA end).
class KmSpan {
  final double fromKm;
  final double toKm;

  const KmSpan(this.fromKm, this.toKm);

  double get length => toKm - fromKm;

  @override
  bool operator ==(Object other) =>
      other is KmSpan && other.fromKm == fromKm && other.toKm == toKm;

  @override
  int get hashCode => Object.hash(fromKm, toKm);

  @override
  String toString() => 'KmSpan($fromKm to $toKm km)';
}

/// The railway along a road (see railways.dart): the track laid so far. Each
/// list is in order, its spans apart; what is in neither has no track.
class Railway {
  final List<KmSpan> working; // where trains can run
  final List<KmSpan> damaged; // to repair first

  /// Where the track, working or damaged, is of the wide gauge; elsewhere
  /// it is of the standard one.
  final List<KmSpan> wide;

  Railway({
    List<KmSpan> working = const [],
    List<KmSpan> damaged = const [],
    List<KmSpan> wide = const [],
  }) : working = List.unmodifiable(working),
       damaged = List.unmodifiable(damaged),
       wide = List.unmodifiable(wide);
}

/// The number of men in [units], all types together.
int troopCount(Map<String, int> units) =>
    units.values.fold(0, (sum, n) => sum + n);

/// A stop an army goes to on its way: a province's city, or a spot partway
/// along a road.
class Waypoint {
  final String? provinceId; // the city, or null for a spot on a road
  final String? roadId; // the road, or null for a city
  final double? km; // on that road, in km from its provinceA end

  const Waypoint.city(String this.provinceId) : roadId = null, km = null;
  const Waypoint.onRoad(String this.roadId, double this.km) : provinceId = null;

  @override
  bool operator ==(Object other) =>
      other is Waypoint &&
      other.provinceId == provinceId &&
      other.roadId == roadId &&
      other.km == km;

  @override
  int get hashCode => Object.hash(provinceId, roadId, km);

  @override
  String toString() =>
      provinceId != null ? 'Waypoint($provinceId)' : 'Waypoint($roadId@$km)';
}

/// When an army's guns fire at enemies within range (see range_fire.dart).
/// They never fire while the army marches or fights a battle.
enum FireMode {
  /// At any enemy within range.
  atWill,

  /// Only at enemies whose guns fire at this army.
  returnFire,

  /// Never.
  hold,
}

/// What an army was ordered to bombard: an army ([armyId]), or the
/// garrison of [provinceId]'s city ([armyId] null). For an army, the
/// province is where it was when ordered.
class BombardTarget {
  final String? armyId;
  final String provinceId;

  const BombardTarget({this.armyId, required this.provinceId});

  @override
  bool operator ==(Object other) =>
      other is BombardTarget &&
      other.armyId == armyId &&
      (armyId != null || other.provinceId == provinceId);

  @override
  int get hashCode => armyId?.hashCode ?? provinceId.hashCode;

  @override
  String toString() => 'BombardTarget(${armyId ?? 'garrison of $provinceId'})';
}

/// An army: troops standing in a city, or on a road.
class Army {
  final String id;
  final String name; // "1st Army": shown to the player, renamable later
  final String ownerId;
  final Map<String, int> units; // count per unit type; MVP: {'infantry': n}
  final double morale; // 0–100
  final String provinceId; // the city it is in, or the one it last left
  final String? roadId; // null = in the city of provinceId
  final double progress; // 0 = at provinceId's city, 1 = the road's other end
  final List<String> path; // roads still to take after roadId
  final bool moving; // false = in a city, or stopped on the road

  /// Where it stops on the last road of its route, in km from that road's
  /// provinceA end; null = at the road's end, in the city.
  final double? stopKm;

  /// The stops still to come after this route's end, in order: on arriving,
  /// the army goes on to the next one by the fastest way.
  final List<Waypoint> waypoints;

  /// The men it refills to from its owner's garrisons, when it stands in or
  /// passes through one of their cities; null = it doesn't refill.
  final int? targetMen;

  /// Marching faster than normal, at a cost in morale (see forced_march.dart).
  /// It ends at the route's end, on Stop, or when the army is exhausted.
  final bool forcedMarch;

  /// Its guns (artillery): they march at their own speed and fight like
  /// men (see guns.dart). Not counted in [units], which are men.
  final int guns;

  /// The fraction of a gun it has lost in battles, not yet a whole gun.
  final double gunWear;

  /// The guns it keeps in its owner's cities, when it stands in or passes
  /// through one: it takes the city's guns up to this, and leaves any above
  /// it there. Null: it neither takes nor leaves any.
  final int? targetGuns;

  /// When its guns fire at enemies within range (see range_fire.dart).
  final FireMode fireMode;

  /// What it was ordered to bombard: while that is within range, its guns
  /// fire only at it, whatever [fireMode] allows. Null: no such order.
  final BombardTarget? bombard;

  /// The Gather order it takes part in: once at its place, it merges with
  /// its owner's other armies of the same order (see gather.dart). Null:
  /// none.
  final String? gatherId;

  /// How far it has dug in, from 0 to 1 (fully entrenched): it digs while
  /// it stands still on a road, and starts again from 0 when it marches or
  /// enters a city (see trenches.dart).
  final double dugIn;

  /// In a city: the road it came in by, which says whether it attacks
  /// uphill (see high_ground.dart). Null: on a road, or raised there.
  final String? cameBy;

  /// Whether it is on a train (see trains.dart): null, on foot; above 0, it
  /// is boarding one, with that many story days left; 0, it is riding. Only
  /// while it is [moving].
  final double? train;

  /// The gauge of its [train], if it has one: on track of another gauge, it
  /// has to board again.
  final RailGauge trainGauge;

  // Not `const`: the map and the list are copied into unmodifiable ones, so
  // nobody can change an army's troops or path after it is created.
  Army({
    required this.id,
    required this.name,
    required this.ownerId,
    required Map<String, int> units,
    required this.provinceId,
    this.morale = 100,
    this.roadId,
    this.progress = 0,
    List<String> path = const [],
    this.moving = false,
    this.stopKm,
    List<Waypoint> waypoints = const [],
    this.targetMen,
    this.forcedMarch = false,
    this.guns = 0,
    this.gunWear = 0,
    this.targetGuns,
    this.fireMode = FireMode.returnFire,
    this.bombard,
    this.gatherId,
    this.dugIn = 0,
    this.cameBy,
    this.train,
    this.trainGauge = RailGauge.standard,
  }) : units = Map.unmodifiable(units),
       path = List.unmodifiable(path),
       waypoints = List.unmodifiable(waypoints);

  /// A copy of this army with the given fields changed.
  Army copyWith({
    String? id,
    String? name,
    String? ownerId,
    Map<String, int>? units,
    double? morale,
    String? provinceId,
    String? roadId,
    double? progress,
    List<String>? path,
    bool? moving,
    List<Waypoint>? waypoints,
    bool? forcedMarch,
    int? guns,
    double? gunWear,
    FireMode? fireMode,
    double? dugIn,
  }) => Army(
    id: id ?? this.id,
    name: name ?? this.name,
    ownerId: ownerId ?? this.ownerId,
    units: units ?? this.units,
    morale: morale ?? this.morale,
    provinceId: provinceId ?? this.provinceId,
    roadId: roadId ?? this.roadId,
    progress: progress ?? this.progress,
    path: path ?? this.path,
    moving: moving ?? this.moving,
    stopKm: stopKm,
    waypoints: waypoints ?? this.waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch ?? this.forcedMarch,
    guns: guns ?? this.guns,
    gunWear: gunWear ?? this.gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode ?? this.fireMode,
    bombard: bombard,
    gatherId: gatherId,
    dugIn: dugIn ?? this.dugIn,
    cameBy: cameBy,
    train: moving == false ? null : train, // stopped: it gets off
    trainGauge: trainGauge,
  );

  /// This army boarding a train of [gauge] (null: the [trainGauge] it has),
  /// or on it (see [Army.train]); on foot if [train] is null.
  Army withTrain(double? train, [RailGauge? gauge]) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: gauge ?? trainGauge,
  );

  /// This army stopping at [km] on the last road of its route (null: at its
  /// end, in the city).
  Army withStop(double? km) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: km,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: trainGauge,
  );

  /// This army with a troop target of [men] (null: it doesn't refill).
  Army withTarget(int? men) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: men,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: trainGauge,
  );

  /// This army with a gun target of [guns] (null: it neither takes nor
  /// leaves guns).
  Army withGunTarget(int? guns) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: this.guns,
    gunWear: gunWear,
    targetGuns: guns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: trainGauge,
  );

  /// This army ordered to bombard [target] (null: no such order).
  Army withBombard(BombardTarget? target) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: target,
    gatherId: gatherId,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: trainGauge,
  );

  /// This army taking part in the Gather order [id] (null: in none).
  Army withGather(String? id) => Army(
    id: this.id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    progress: progress,
    path: path,
    moving: moving,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: id,
    dugIn: dugIn,
    cameBy: cameBy,
    train: train,
    trainGauge: trainGauge,
  );

  /// This army standing in [provinceId]'s city: no road, no path, not moving.
  /// (Its stop and waypoints are kept, for a route it resumes after a
  /// battle.) It came in [by] this road; by default, the one it is on.
  Army enterCity(String provinceId, {String? by}) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    cameBy: by ?? roadId ?? (provinceId == this.provinceId ? cameBy : null),
  );

  /// This army leaving its province on [roadId], with [path] still to take
  /// after it (on its train still, if it was on one).
  Army startRoad(String roadId, List<String> path) => Army(
    id: id,
    name: name,
    ownerId: ownerId,
    units: units,
    morale: morale,
    provinceId: provinceId,
    roadId: roadId,
    path: path,
    moving: true,
    stopKm: stopKm,
    waypoints: waypoints,
    targetMen: targetMen,
    forcedMarch: forcedMarch,
    guns: guns,
    gunWear: gunWear,
    targetGuns: targetGuns,
    fireMode: fireMode,
    bombard: bombard,
    gatherId: gatherId,
    train: train,
    trainGauge: trainGauge,
  );
}

/// One troop's losses planned for a battle's current hour, taken off
/// gradually as the hour goes by.
class PlannedLoss {
  final int men; // the troop's men when the hour began
  final double morale; // its morale then (an army's; unused for a garrison)
  final int loss; // men it loses over the whole hour
  final int applied; // of those, lost so far

  const PlannedLoss({
    required this.men,
    required this.morale,
    required this.loss,
    this.applied = 0,
  });

  PlannedLoss withApplied(int applied) =>
      PlannedLoss(men: men, morale: morale, loss: loss, applied: applied);
}

/// An army's guns firing at one target within range (see range_fire.dart):
/// an enemy army, or an enemy city's garrison. Planned hour by hour like a
/// battle: the men the target loses over the hour are worked out when it
/// begins, then taken off gradually.
class Barrage {
  final String armyId; // the army firing
  final String ownerId; // its owner
  final String armyName; // kept for its events: the army may be gone

  /// The army fired at; null: the garrison of [provinceId]'s city.
  final String? targetArmyId;
  final String? targetArmyName; // its name, kept like [armyName]

  /// The garrison's city (for an army target: where it was when this hour
  /// was planned).
  final String provinceId;
  final String targetOwnerId; // the target's side (neutral for a garrison)

  final DateTime startedAt; // when it began firing at this target
  final DateTime stepStartedAt; // when the current hour began
  final double km; // the distance when the hour was planned
  final double range; // how far the guns reached then, in km (see gunRangeAt)

  /// The target's cover when the hour was planned: the fire is divided by
  /// it (1: none, on a road; a city's defence bonus in it).
  final double cover;
  final int loss; // men the target loses over the hour
  final int applied; // of those, lost so far
  final int lost; // men the target lost since [startedAt]

  /// The fraction of a man left over when this hour's [loss] was rounded
  /// down: added to the next hour's, so weak fire still kills in time.
  final double carry;

  /// The share of this hour's shells its owner's stock paid: 1, or less
  /// when the materials ran short (it kills that share).
  final double shells;

  const Barrage({
    required this.armyId,
    required this.ownerId,
    required this.armyName,
    required this.targetArmyId,
    this.targetArmyName,
    required this.provinceId,
    required this.targetOwnerId,
    required this.startedAt,
    required this.stepStartedAt,
    required this.km,
    this.range = 12, // gunRangeKm: what it was before heights
    this.cover = 1,
    required this.loss,
    this.applied = 0,
    this.lost = 0,
    this.carry = 0,
    this.shells = 1,
  });

  /// When the current hour ends.
  DateTime get stepEndsAt => stepStartedAt.add(const Duration(hours: 1));

  /// Whether this and [other] are the same shelling: one army firing at
  /// one target since one time (its hours go on; a new target, or firing
  /// anew, is another shelling).
  bool sameShelling(Barrage other) =>
      armyId == other.armyId &&
      startedAt == other.startedAt &&
      targetArmyId == other.targetArmyId &&
      (targetArmyId != null || provinceId == other.provinceId);

  /// This barrage with [applied] of the hour's loss taken off so far, and
  /// [lost] men lost in all (fewer than planned if the target ran out).
  Barrage withLosses({required int applied, required int lost}) => Barrage(
    armyId: armyId,
    ownerId: ownerId,
    armyName: armyName,
    targetArmyId: targetArmyId,
    targetArmyName: targetArmyName,
    provinceId: provinceId,
    targetOwnerId: targetOwnerId,
    startedAt: startedAt,
    stepStartedAt: stepStartedAt,
    km: km,
    range: range,
    cover: cover,
    loss: loss,
    applied: applied,
    lost: lost,
    carry: carry,
    shells: shells,
  );
}

/// One side of a battle at one moment, for its report: men fighting,
/// morale (averaged over its troops by their size) and men lost since the
/// battle began.
class BattleSideAt {
  final String playerId;
  final int men;
  final double morale;
  final int lost;

  const BattleSideAt({
    required this.playerId,
    required this.men,
    required this.morale,
    required this.lost,
  });
}

/// A battle's row for one moment (each hour, and its end): every side that
/// has fought in it, those with no troops left at 0 men.
class BattleHour {
  final DateTime time;
  final List<BattleSideAt> sides;

  BattleHour(this.time, List<BattleSideAt> sides)
    : sides = List.unmodifiable(sides);
}

/// A battle that is over, kept for its report: the battle as it ended
/// (with its rows), when, and the side left standing (null: none).
class FinishedBattle {
  final Battle battle;
  final DateTime endedAt;
  final String? winnerId;

  const FinishedBattle(this.battle, this.endedAt, this.winnerId);
}

/// A battle, in a city or on a road. In a city everything standing there
/// fights, the city's garrison for its owner. On a road the armies in
/// [armyIds] fight, at [atKm] along the road, while they stand there.
/// Losses are planned hour by hour and taken off gradually within the hour.
class Battle {
  final String id; // a city battle: its province's id
  final int number; // unique in the match, never reused: for its report
  final String provinceId; // the city; on a road, the nearer end's province
  final String? roadId; // null = in the city
  final double atKm; // on a road: where, in km from its provinceA end
  final List<String> armyIds; // on a road: the armies fighting
  final List<String> haltedIds; // on a road: those that were marching

  /// The broken armies caught here with no way out: they fight to the end,
  /// at the morale they had.
  final List<String> corneredIds;
  final DateTime startedAt; // story time the battle began
  final DateTime nextStepAt; // story time the next hour's plan is due
  final DateTime? stepStartedAt; // when the current hour began (null: none)

  /// This hour's planned losses, by troop: an army's id, or "garrison".
  final Map<String, PlannedLoss> plan;

  /// The share of this hour's shells each side's stock paid, by player (a
  /// side missing: 1, all paid).
  final Map<String, double> shells;
  final Map<String, int> lossesToday; // men lost this story day, per player
  final Map<String, int> lossesTotal; // men lost since the start, per player
  final int day; // 1 on the battle's first (story) day, then 2, 3...
  final DateTime dayEndsAt; // the story midnight of the daily recap

  /// Its rows, oldest first: one each hour, and one when it ends.
  final List<BattleHour> hours;

  // Not `const`: the maps and lists are copied into unmodifiable ones.
  Battle({
    String? id,
    required this.provinceId,
    required this.startedAt,
    required this.nextStepAt,
    required this.dayEndsAt,
    this.roadId,
    this.atKm = 0,
    List<String> armyIds = const [],
    List<String> haltedIds = const [],
    List<String> corneredIds = const [],
    this.stepStartedAt,
    Map<String, PlannedLoss> plan = const {},
    Map<String, double> shells = const {},
    this.day = 1,
    Map<String, int> lossesToday = const {},
    Map<String, int> lossesTotal = const {},
    this.number = 0,
    List<BattleHour> hours = const [],
  }) : id = id ?? provinceId,
       hours = List.unmodifiable(hours),
       armyIds = List.unmodifiable(armyIds),
       haltedIds = List.unmodifiable(haltedIds),
       corneredIds = List.unmodifiable(corneredIds),
       plan = Map.unmodifiable(plan),
       shells = Map.unmodifiable(shells),
       lossesToday = Map.unmodifiable(lossesToday),
       lossesTotal = Map.unmodifiable(lossesTotal);

  /// A copy of this battle with the given fields changed.
  Battle copyWith({
    List<String>? armyIds,
    List<String>? haltedIds,
    List<String>? corneredIds,
    DateTime? nextStepAt,
    DateTime? stepStartedAt,
    Map<String, PlannedLoss>? plan,
    Map<String, double>? shells,
    DateTime? dayEndsAt,
    int? day,
    Map<String, int>? lossesToday,
    Map<String, int>? lossesTotal,
    List<BattleHour>? hours,
  }) => Battle(
    id: id,
    number: number,
    hours: hours ?? this.hours,
    provinceId: provinceId,
    roadId: roadId,
    atKm: atKm,
    armyIds: armyIds ?? this.armyIds,
    haltedIds: haltedIds ?? this.haltedIds,
    corneredIds: corneredIds ?? this.corneredIds,
    startedAt: startedAt,
    nextStepAt: nextStepAt ?? this.nextStepAt,
    stepStartedAt: stepStartedAt ?? this.stepStartedAt,
    plan: plan ?? this.plan,
    shells: shells ?? this.shells,
    dayEndsAt: dayEndsAt ?? this.dayEndsAt,
    day: day ?? this.day,
    lossesToday: lossesToday ?? this.lossesToday,
    lossesTotal: lossesTotal ?? this.lossesTotal,
  );
}

/// One player's snapshot at one story moment (the match's start, then
/// each story midnight), for the History sheet.
class PlayerDay {
  final DateTime time;
  final String playerId;
  final int armyMen; // in all its armies
  final int garrisonMen; // in the garrisons of all its provinces
  final int provinces; // owned
  final Map<Resource, double> stock; // its national stock

  PlayerDay({
    required this.time,
    required this.playerId,
    required this.armyMen,
    required this.garrisonMen,
    required this.provinces,
    required Map<Resource, double> stock,
  }) : stock = Map.unmodifiable(stock);
}
