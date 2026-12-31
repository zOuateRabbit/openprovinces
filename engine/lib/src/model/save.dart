/// A match saved as JSON: the whole [GameState], for a save file.
///
/// Hand-written, one pair of functions per type, all in this file so the
/// format lives in one place. Times are ISO 8601 in UTC, durations in
/// microseconds, enums by name. Doubles keep their exact value (Dart writes
/// the shortest form that reads back the same), so a loaded match goes on
/// exactly as the saved one would have.
library;

import 'events.dart';
import 'game_state.dart';
import 'match_settings.dart';
import 'match_state.dart';

/// The version of this format, written in every save. A later format
/// can still read older saves by looking at it.
const saveFormatVersion = 1;

typedef _Json = Map<String, dynamic>;

/// [state] as JSON, with [saveFormatVersion].
Map<String, dynamic> gameStateToJson(GameState state) => {
  'format': saveFormatVersion,
  'mapId': state.mapId,
  'settings': _settingsToJson(state.settings),
  'gameTime': _time(state.gameTime),
  'randomSeed': state.randomSeed,
  'players': [for (final p in state.players) _playerToJson(p)],
  'provinces': {
    for (final MapEntry(:key, :value) in state.provinces.entries)
      key: _provinceToJson(value),
  },
  'roads': {
    for (final MapEntry(:key, :value) in state.roads.entries)
      key: [
        for (final s in value) {'ownerId': s.ownerId, 'toKm': s.toKm},
      ],
  },
  'railways': {
    for (final MapEntry(:key, :value) in state.railways.entries)
      key: _railwayToJson(value),
  },
  'armies': [for (final a in state.armies) _armyToJson(a)],
  'battles': [for (final b in state.battles) _battleToJson(b)],
  'barrages': [for (final b in state.barrages) _barrageToJson(b)],
  'nextArmyNumber': state.nextArmyNumber,
  'nextBattleNumber': state.nextBattleNumber,
  'finishedBattles': [
    for (final f in state.finishedBattles)
      {
        'battle': _battleToJson(f.battle),
        'endedAt': _time(f.endedAt),
        'winnerId': f.winnerId,
      },
  ],
  'stocks': {
    for (final MapEntry(:key, :value) in state.stocks.entries)
      key: _resourcesToJson(value),
  },
  'events': [for (final e in state.events) _eventToJson(e)],
  'history': [for (final d in state.history) _dayToJson(d)],
  'claims': [
    for (final c in state.claims)
      {
        'playerId': c.playerId,
        'condition': c.condition.name,
        'since': _time(c.since),
      },
  ],
  'victory': switch (state.victory) {
    null => null,
    final v => {
      'winnerId': v.winnerId,
      'condition': v.condition.name,
      'time': _time(v.time),
    },
  },
};

/// The [GameState] saved in [json] by [gameStateToJson]. Throws a
/// FormatException if it was written by a newer, unknown format.
GameState gameStateFromJson(Map<String, dynamic> json) {
  final format = json['format'] as int?;
  if (format == null || format > saveFormatVersion) {
    throw FormatException('Unknown save format: $format');
  }
  return GameState(
    mapId: json['mapId'] as String,
    settings: _settingsFromJson(json['settings'] as _Json),
    gameTime: _parseTime(json['gameTime']),
    randomSeed: json['randomSeed'] as int,
    players: [for (final p in _list(json['players'])) _playerFromJson(p)],
    provinces: {
      for (final MapEntry(:key, :value) in (json['provinces'] as _Json).entries)
        key: _provinceFromJson(value as _Json),
    },
    // Missing in saves from before road control: then as at a match's start.
    roads: {
      for (final MapEntry(:key, :value)
          in (json['roads'] as _Json? ?? const {}).entries)
        key: [
          for (final s in _list(value))
            RoadStretch(s['ownerId'] as String?, _double(s['toKm'])),
        ],
    },
    // Missing in saves from before railways.
    railways: {
      for (final MapEntry(:key, :value)
          in (json['railways'] as _Json? ?? const {}).entries)
        key: _railwayFromJson(value as _Json),
    },
    armies: [for (final a in _list(json['armies'])) _armyFromJson(a)],
    battles: [for (final b in _list(json['battles'])) _battleFromJson(b)],
    barrages: [for (final b in _list(json['barrages'])) _barrageFromJson(b)],
    nextArmyNumber: json['nextArmyNumber'] as int,
    nextBattleNumber: json['nextBattleNumber'] as int,
    finishedBattles: [
      for (final f in _list(json['finishedBattles']))
        FinishedBattle(
          _battleFromJson(f['battle'] as _Json),
          _parseTime(f['endedAt']),
          f['winnerId'] as String?,
        ),
    ],
    stocks: {
      for (final MapEntry(:key, :value) in (json['stocks'] as _Json).entries)
        key: _resourcesFromJson(value as _Json),
    },
    events: [for (final e in _list(json['events'])) _eventFromJson(e)],
    history: [for (final d in _list(json['history'])) _dayFromJson(d)],
    // Both missing in saves from before matches could be won.
    claims: [
      for (final c in _list(json['claims'] ?? const []))
        VictoryClaim(
          c['playerId'] as String,
          _condition(c['condition']),
          _parseTime(c['since']),
        ),
    ],
    victory: switch (json['victory'] as _Json?) {
      null => null,
      final v => Victory(
        v['winnerId'] as String?,
        _condition(v['condition']),
        _parseTime(v['time']),
      ),
    },
  );
}

VictoryCondition _condition(Object? name) =>
    VictoryCondition.values.byName(name as String);

// --- Small helpers -------------------------------------------------------

String _time(DateTime t) => t.toUtc().toIso8601String();
DateTime _parseTime(Object? s) => DateTime.parse(s as String).toUtc();
DateTime? _parseTimeOrNull(Object? s) => s == null ? null : _parseTime(s);
double _double(Object? n) => (n as num).toDouble();
double? _doubleOrNull(Object? n) => (n as num?)?.toDouble();
List<_Json> _list(Object? l) => [for (final x in l as List) x as _Json];
List<String> _strings(Object? l) => [for (final x in l as List) x as String];
Map<String, int> _ints(Object? m) => {
  for (final MapEntry(:key, :value) in (m as _Json).entries) key: value as int,
};
Map<String, double> _doubles(Object? m) => {
  for (final MapEntry(:key, :value) in (m as _Json).entries)
    key: _double(value),
};

_Json _resourcesToJson(Map<Resource, double> r) => {
  for (final MapEntry(:key, :value) in r.entries) key.name: value,
};
Map<Resource, double> _resourcesFromJson(_Json json) => {
  for (final MapEntry(:key, :value) in json.entries)
    Resource.values.byName(key): _double(value),
};

// --- Settings and players ------------------------------------------------

_Json _settingsToJson(MatchSettings s) => {
  'pace': s.speed,
  'nightPause': switch (s.nightPause) {
    null => null,
    final n => {'start': n.start.inMicroseconds, 'end': n.end.inMicroseconds},
  },
  'victory': {
    'allCapitals': s.victory.allCapitals,
    'provincePercent': s.victory.provincePercent,
    'pointsPercent': s.victory.pointsPercent,
    'timeLimit': s.victory.timeLimit?.inMicroseconds,
  },
};

MatchSettings _settingsFromJson(_Json json) {
  final night = json['nightPause'] as _Json?;
  final victory = json['victory'] as _Json;
  final limit = victory['timeLimit'] as int?;
  return MatchSettings(
    // Older saves have a 'speed' instead, whose 1 was 24 times real time.
    speed: json.containsKey('pace')
        ? _double(json['pace'])
        : 24 * _double(json['speed']),
    nightPause: night == null
        ? null
        : NightPause(
            start: Duration(microseconds: night['start'] as int),
            end: Duration(microseconds: night['end'] as int),
          ),
    victory: VictoryRules(
      allCapitals: victory['allCapitals'] as bool,
      provincePercent: victory['provincePercent'] as int?,
      // Missing in saves from before points.
      pointsPercent: victory['pointsPercent'] as int?,
      timeLimit: limit == null ? null : Duration(microseconds: limit),
    ),
  );
}

_Json _playerToJson(Player p) => {
  'id': p.id,
  'name': p.name,
  'isBot': p.isBot,
  'capitalId': p.capitalId,
  'eliminated': p.eliminated,
  'gauge': p.gauge.name,
};

/// Missing in saves from before gauges: the standard one.
RailGauge _gauge(Object? name) =>
    name == null ? RailGauge.standard : RailGauge.values.byName(name as String);

Player _playerFromJson(_Json json) => Player(
  id: json['id'] as String,
  name: json['name'] as String,
  isBot: json['isBot'] as bool,
  capitalId: json['capitalId'] as String,
  eliminated: json['eliminated'] as bool,
  gauge: _gauge(json['gauge']),
);

// --- Provinces -------------------------------------------------------------

_Json _provinceToJson(ProvinceState p) => {
  'ownerId': p.ownerId,
  'previousOwnerId': p.previousOwnerId,
  'homeOwnerId': p.homeOwnerId,
  'morale': p.morale,
  'recruitment': p.recruitment,
  'garrison': p.garrison,
  'levels': {
    for (final MapEntry(:key, :value) in p.levels.entries) key.name: value,
  },
  'damaged': [for (final b in p.damaged) b.name],
  'construction': switch (p.construction) {
    null => null,
    final c => {
      'building': c.building.name,
      'readyAt': _time(c.readyAt),
      'repair': c.repair,
      'level': c.level,
    },
  },
  'queue': [for (final b in p.queue) b.name],
  'recruitmentPaused': p.recruitmentPaused,
  'railwaysPaused': p.railwaysPaused,
  'convertsTrack': p.convertsTrack,
  'guns': p.guns,
  'gunWear': p.gunWear,
  'makingGun': switch (p.makingGun) {
    null => null,
    final g => {'startedAt': _time(g.startedAt), 'readyAt': _time(g.readyAt)},
  },
  'targetGuns': p.targetGuns,
  'unpaid': p.unpaid,
};

ProvinceState _provinceFromJson(_Json json) {
  final c = json['construction'] as _Json?;
  final g = json['makingGun'] as _Json?;
  return ProvinceState(
    ownerId: json['ownerId'] as String?,
    previousOwnerId: json['previousOwnerId'] as String?,
    homeOwnerId: json['homeOwnerId'] as String?,
    morale: _double(json['morale']),
    recruitment: _double(json['recruitment']),
    garrison: _ints(json['garrison']),
    levels: {
      for (final MapEntry(:key, :value) in (json['levels'] as _Json).entries)
        Building.values.byName(key): value as int,
    },
    damaged: {
      for (final b in _strings(json['damaged'])) Building.values.byName(b),
    },
    construction: c == null
        ? null
        : Construction(
            Building.values.byName(c['building'] as String),
            _parseTime(c['readyAt']),
            repair: c['repair'] as bool,
            level: c['level'] as int,
          ),
    queue: [for (final b in _strings(json['queue'])) Building.values.byName(b)],
    recruitmentPaused: json['recruitmentPaused'] as bool,
    // Missing in saves from before railways.
    railwaysPaused: json['railwaysPaused'] as bool? ?? false,
    convertsTrack: json['convertsTrack'] as bool? ?? false,
    guns: json['guns'] as int,
    gunWear: _double(json['gunWear']),
    makingGun: g == null
        ? null
        : MakingGun(_parseTime(g['startedAt']), _parseTime(g['readyAt'])),
    targetGuns: json['targetGuns'] as int,
    unpaid: json['unpaid'] as bool,
  );
}

// --- Armies ----------------------------------------------------------------

_Json _armyToJson(Army a) => {
  'id': a.id,
  'name': a.name,
  'ownerId': a.ownerId,
  'units': a.units,
  'morale': a.morale,
  'provinceId': a.provinceId,
  'roadId': a.roadId,
  'progress': a.progress,
  'path': a.path,
  'moving': a.moving,
  'stopKm': a.stopKm,
  'waypoints': [
    for (final w in a.waypoints)
      {'provinceId': w.provinceId, 'roadId': w.roadId, 'km': w.km},
  ],
  'targetMen': a.targetMen,
  'forcedMarch': a.forcedMarch,
  'guns': a.guns,
  'gunWear': a.gunWear,
  'targetGuns': a.targetGuns,
  'fireMode': a.fireMode.name,
  'bombard': switch (a.bombard) {
    null => null,
    final b => {'armyId': b.armyId, 'provinceId': b.provinceId},
  },
  'gatherId': a.gatherId,
  'dugIn': a.dugIn,
  'cameBy': a.cameBy,
  'train': a.train,
  'trainGauge': a.trainGauge.name,
};

Army _armyFromJson(_Json json) {
  final bombard = json['bombard'] as _Json?;
  return Army(
    id: json['id'] as String,
    name: json['name'] as String,
    ownerId: json['ownerId'] as String,
    units: _ints(json['units']),
    morale: _double(json['morale']),
    provinceId: json['provinceId'] as String,
    roadId: json['roadId'] as String?,
    progress: _double(json['progress']),
    path: _strings(json['path']),
    moving: json['moving'] as bool,
    stopKm: _doubleOrNull(json['stopKm']),
    waypoints: [
      for (final w in _list(json['waypoints']))
        w['provinceId'] != null
            ? Waypoint.city(w['provinceId'] as String)
            : Waypoint.onRoad(w['roadId'] as String, _double(w['km'])),
    ],
    targetMen: json['targetMen'] as int?,
    forcedMarch: json['forcedMarch'] as bool,
    guns: json['guns'] as int,
    gunWear: _double(json['gunWear']),
    targetGuns: json['targetGuns'] as int?,
    fireMode: FireMode.values.byName(json['fireMode'] as String),
    bombard: bombard == null
        ? null
        : BombardTarget(
            armyId: bombard['armyId'] as String?,
            provinceId: bombard['provinceId'] as String,
          ),
    gatherId: json['gatherId'] as String?, // new: may miss
    dugIn: _double(json['dugIn']),
    cameBy: json['cameBy'] as String?, // new: may miss
    train: _doubleOrNull(json['train']),
    trainGauge: _gauge(json['trainGauge']),
  );
}

// --- Railways ----------------------------------------------------------------

List<_Json> _spansToJson(List<KmSpan> spans) => [
  for (final s in spans) {'fromKm': s.fromKm, 'toKm': s.toKm},
];

List<KmSpan> _spansFromJson(Object? json) => [
  for (final s in _list(json)) KmSpan(_double(s['fromKm']), _double(s['toKm'])),
];

_Json _railwayToJson(Railway r) => {
  'working': _spansToJson(r.working),
  'damaged': _spansToJson(r.damaged),
  'wide': _spansToJson(r.wide),
};

Railway _railwayFromJson(_Json json) => Railway(
  working: _spansFromJson(json['working']),
  damaged: _spansFromJson(json['damaged']),
  wide: _spansFromJson(json['wide'] ?? const []), // new: may miss
);

// --- Battles and barrages --------------------------------------------------

_Json _battleToJson(Battle b) => {
  'id': b.id,
  'number': b.number,
  'provinceId': b.provinceId,
  'roadId': b.roadId,
  'atKm': b.atKm,
  'armyIds': b.armyIds,
  'haltedIds': b.haltedIds,
  'corneredIds': b.corneredIds,
  'startedAt': _time(b.startedAt),
  'nextStepAt': _time(b.nextStepAt),
  'stepStartedAt': b.stepStartedAt == null ? null : _time(b.stepStartedAt!),
  'plan': {
    for (final MapEntry(:key, :value) in b.plan.entries)
      key: {
        'men': value.men,
        'morale': value.morale,
        'loss': value.loss,
        'applied': value.applied,
      },
  },
  'shells': b.shells,
  'lossesToday': b.lossesToday,
  'lossesTotal': b.lossesTotal,
  'day': b.day,
  'dayEndsAt': _time(b.dayEndsAt),
  'hours': [
    for (final h in b.hours)
      {
        'time': _time(h.time),
        'sides': [
          for (final s in h.sides)
            {
              'playerId': s.playerId,
              'men': s.men,
              'morale': s.morale,
              'lost': s.lost,
            },
        ],
      },
  ],
};

Battle _battleFromJson(_Json json) => Battle(
  id: json['id'] as String,
  number: json['number'] as int,
  provinceId: json['provinceId'] as String,
  roadId: json['roadId'] as String?,
  atKm: _double(json['atKm']),
  armyIds: _strings(json['armyIds']),
  haltedIds: _strings(json['haltedIds']),
  corneredIds: _strings(json['corneredIds'] ?? const []), // new: may miss
  startedAt: _parseTime(json['startedAt']),
  nextStepAt: _parseTime(json['nextStepAt']),
  stepStartedAt: _parseTimeOrNull(json['stepStartedAt']),
  plan: {
    for (final MapEntry(:key, :value) in (json['plan'] as _Json).entries)
      key: PlannedLoss(
        men: (value as _Json)['men'] as int,
        morale: _double(value['morale']),
        loss: value['loss'] as int,
        applied: value['applied'] as int,
      ),
  },
  shells: _doubles(json['shells']),
  lossesToday: _ints(json['lossesToday']),
  lossesTotal: _ints(json['lossesTotal']),
  day: json['day'] as int,
  dayEndsAt: _parseTime(json['dayEndsAt']),
  hours: [
    for (final h in _list(json['hours']))
      BattleHour(_parseTime(h['time']), [
        for (final s in _list(h['sides']))
          BattleSideAt(
            playerId: s['playerId'] as String,
            men: s['men'] as int,
            morale: _double(s['morale']),
            lost: s['lost'] as int,
          ),
      ]),
  ],
);

_Json _barrageToJson(Barrage b) => {
  'armyId': b.armyId,
  'ownerId': b.ownerId,
  'armyName': b.armyName,
  'targetArmyId': b.targetArmyId,
  'targetArmyName': b.targetArmyName,
  'provinceId': b.provinceId,
  'targetOwnerId': b.targetOwnerId,
  'startedAt': _time(b.startedAt),
  'stepStartedAt': _time(b.stepStartedAt),
  'km': b.km,
  'range': b.range,
  'cover': b.cover,
  'loss': b.loss,
  'applied': b.applied,
  'lost': b.lost,
  'carry': b.carry,
  'shells': b.shells,
};

Barrage _barrageFromJson(_Json json) => Barrage(
  armyId: json['armyId'] as String,
  ownerId: json['ownerId'] as String,
  armyName: json['armyName'] as String,
  targetArmyId: json['targetArmyId'] as String?,
  targetArmyName: json['targetArmyName'] as String?,
  provinceId: json['provinceId'] as String,
  targetOwnerId: json['targetOwnerId'] as String,
  startedAt: _parseTime(json['startedAt']),
  stepStartedAt: _parseTime(json['stepStartedAt']),
  km: _double(json['km']),
  range: _doubleOrNull(json['range']) ?? 12, // new: may miss
  cover: _double(json['cover']),
  loss: json['loss'] as int,
  applied: json['applied'] as int,
  lost: json['lost'] as int,
  carry: _double(json['carry']),
  shells: _double(json['shells']),
);

// --- History -----------------------------------------------------------------

_Json _dayToJson(PlayerDay d) => {
  'time': _time(d.time),
  'playerId': d.playerId,
  'armyMen': d.armyMen,
  'garrisonMen': d.garrisonMen,
  'provinces': d.provinces,
  'stock': _resourcesToJson(d.stock),
};

PlayerDay _dayFromJson(_Json json) => PlayerDay(
  time: _parseTime(json['time']),
  playerId: json['playerId'] as String,
  armyMen: json['armyMen'] as int,
  garrisonMen: json['garrisonMen'] as int,
  provinces: json['provinces'] as int,
  stock: _resourcesFromJson(json['stock'] as _Json),
);

// --- Events ------------------------------------------------------------------

/// [e] as JSON: its kind under "type", then the fields every event has,
/// then its own.
_Json _eventToJson(GameEvent e) => {
  'time': _time(e.time),
  'provinceId': e.provinceId,
  'roadId': e.roadId,
  'battleNumber': e.battleNumber,
  ...switch (e) {
    BattleStarted(:final playerIds) => {
      'type': 'BattleStarted',
      'playerIds': playerIds,
    },
    BattleDay(:final day, :final losses) => {
      'type': 'BattleDay',
      'day': day,
      'losses': losses,
    },
    BattleEnded(:final winnerId, :final losses) => {
      'type': 'BattleEnded',
      'winnerId': winnerId,
      'losses': losses,
    },
    ProvinceCaptured(:final ownerId, :final previousOwnerId) => {
      'type': 'ProvinceCaptured',
      'ownerId': ownerId,
      'previousOwnerId': previousOwnerId,
    },
    ProvinceRebelled(
      :final fromOwnerId,
      :final toOwnerId,
      :final fledMen,
      :final fledToId,
    ) =>
      {
        'type': 'ProvinceRebelled',
        'fromOwnerId': fromOwnerId,
        'toOwnerId': toOwnerId,
        'fledMen': fledMen,
        'fledToId': fledToId,
      },
    BuildingFinished(
      :final ownerId,
      :final building,
      :final repaired,
      :final level,
    ) =>
      {
        'type': 'BuildingFinished',
        'ownerId': ownerId,
        'building': building.name,
        'repaired': repaired,
        'level': level,
      },
    RailwayFinished(:final ownerId, :final repaired, :final converted) => {
      'type': 'RailwayFinished',
      'ownerId': ownerId,
      'repaired': repaired,
      'converted': converted,
    },
    RailwayCut(:final ownerId) => {'type': 'RailwayCut', 'ownerId': ownerId},
    NationDefeated(:final playerId) => {
      'type': 'NationDefeated',
      'playerId': playerId,
    },
    VictoryNear(:final playerId, :final condition, :final wonAt) => {
      'type': 'VictoryNear',
      'playerId': playerId,
      'condition': condition.name,
      'wonAt': _time(wonAt),
    },
    VictoryPrevented(:final playerId, :final condition) => {
      'type': 'VictoryPrevented',
      'playerId': playerId,
      'condition': condition.name,
    },
    MatchWon(:final winnerId, :final condition) => {
      'type': 'MatchWon',
      'winnerId': winnerId,
      'condition': condition.name,
    },
    ArmyBroke(:final ownerId, :final armyName, :final retreatToId) => {
      'type': 'ArmyBroke',
      'ownerId': ownerId,
      'armyName': armyName,
      'retreatToId': retreatToId,
    },
    ArmySurrendered(:final ownerId, :final armyName, :final men) => {
      'type': 'ArmySurrendered',
      'ownerId': ownerId,
      'armyName': armyName,
      'men': men,
    },
    ArmyDestroyed(:final ownerId, :final armyName) => {
      'type': 'ArmyDestroyed',
      'ownerId': ownerId,
      'armyName': armyName,
    },
    ArmyExhausted(:final ownerId, :final armyName) => {
      'type': 'ArmyExhausted',
      'ownerId': ownerId,
      'armyName': armyName,
    },
    ShellingStarted(
      :final ownerId,
      :final armyName,
      :final targetOwnerId,
      :final targetArmyName,
    ) =>
      {
        'type': 'ShellingStarted',
        'ownerId': ownerId,
        'armyName': armyName,
        'targetOwnerId': targetOwnerId,
        'targetArmyName': targetArmyName,
      },
    ShellingEnded(
      :final ownerId,
      :final armyName,
      :final targetOwnerId,
      :final targetArmyName,
      :final men,
      :final startedAt,
    ) =>
      {
        'type': 'ShellingEnded',
        'ownerId': ownerId,
        'armyName': armyName,
        'targetOwnerId': targetOwnerId,
        'targetArmyName': targetArmyName,
        'men': men,
        'startedAt': _time(startedAt),
      },
    GunTargetReached(:final ownerId, :final guns) => {
      'type': 'GunTargetReached',
      'ownerId': ownerId,
      'guns': guns,
    },
    BuildingsStopped(:final playerId) => {
      'type': 'BuildingsStopped',
      'playerId': playerId,
    },
    BuildingsRestarted(:final playerId) => {
      'type': 'BuildingsRestarted',
      'playerId': playerId,
    },
  },
};

GameEvent _eventFromJson(_Json json) {
  final time = _parseTime(json['time']);
  final at = json['provinceId'] as String;
  final road = json['roadId'] as String?;
  final battle = json['battleNumber'] as int?;
  String s(String key) => json[key] as String;
  String? sn(String key) => json[key] as String?;
  return switch (json['type']) {
    'BattleStarted' => BattleStarted(
      time,
      at,
      _strings(json['playerIds']),
      roadId: road,
      battleNumber: battle,
    ),
    'BattleDay' => BattleDay(
      time,
      at,
      json['day'] as int,
      _ints(json['losses']),
      roadId: road,
      battleNumber: battle,
    ),
    'BattleEnded' => BattleEnded(
      time,
      at,
      sn('winnerId'),
      _ints(json['losses']),
      roadId: road,
      battleNumber: battle,
    ),
    'ProvinceCaptured' => ProvinceCaptured(
      time,
      at,
      s('ownerId'),
      sn('previousOwnerId'),
    ),
    'ProvinceRebelled' => ProvinceRebelled(
      time,
      at,
      s('fromOwnerId'),
      sn('toOwnerId'),
      fledMen: json['fledMen'] as int,
      fledToId: sn('fledToId'),
    ),
    'BuildingFinished' => BuildingFinished(
      time,
      at,
      s('ownerId'),
      Building.values.byName(s('building')),
      repaired: json['repaired'] as bool,
      level: json['level'] as int,
    ),
    'RailwayFinished' => RailwayFinished(
      time,
      at,
      s('ownerId'),
      roadId: road!,
      repaired: json['repaired'] as bool,
      converted: json['converted'] as bool? ?? false, // new: may miss
    ),
    'RailwayCut' => RailwayCut(time, at, s('ownerId'), roadId: road!),
    'NationDefeated' => NationDefeated(time, at, s('playerId')),
    'VictoryNear' => VictoryNear(
      time,
      at,
      s('playerId'),
      _condition(json['condition']),
      _parseTime(json['wonAt']),
    ),
    'VictoryPrevented' => VictoryPrevented(
      time,
      at,
      s('playerId'),
      _condition(json['condition']),
    ),
    'MatchWon' => MatchWon(
      time,
      at,
      sn('winnerId'),
      _condition(json['condition']),
    ),
    'ArmyBroke' => ArmyBroke(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      s('retreatToId'),
      roadId: road,
      battleNumber: battle,
    ),
    'ArmySurrendered' => ArmySurrendered(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      json['men'] as int,
      battleNumber: battle,
    ),
    'ArmyDestroyed' => ArmyDestroyed(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      roadId: road,
      battleNumber: battle,
    ),
    'ArmyExhausted' => ArmyExhausted(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      roadId: road,
    ),
    'ShellingStarted' => ShellingStarted(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      s('targetOwnerId'),
      sn('targetArmyName'),
      roadId: road,
    ),
    'ShellingEnded' => ShellingEnded(
      time,
      at,
      s('ownerId'),
      s('armyName'),
      s('targetOwnerId'),
      sn('targetArmyName'),
      json['men'] as int,
      _parseTime(json['startedAt']),
      roadId: road,
    ),
    'GunTargetReached' => GunTargetReached(
      time,
      at,
      s('ownerId'),
      json['guns'] as int,
    ),
    'BuildingsStopped' => BuildingsStopped(time, at, s('playerId')),
    'BuildingsRestarted' => BuildingsRestarted(time, at, s('playerId')),
    final type => throw FormatException('Unknown event type: $type'),
  };
}
