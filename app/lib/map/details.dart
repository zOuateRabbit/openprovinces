import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/building_status.dart' show buildingWithLevel;
import 'army_details.dart';
import 'player_colors.dart' show playerName;

/// The details of an army, a province or a road: a bold title, then one
/// line per fact (an army's first ones with icons: [ArmyDetails]). Used by
/// the hover card and the side panel.
class DetailLines extends StatelessWidget {
  const DetailLines({
    super.key,
    required this.map,
    required this.state,
    required this.item,
    this.speed = defaultSpeed * 1.0,
  });

  final GameMap map;
  final GameState state;
  final Object item;

  /// How fast the match runs, for an army's real time left.
  final double speed;

  String _playerName(String id) => playerName(state, id);

  /// "Owner: Westmark", "Owner: Westmark (conquered)", or "Neutral".
  String _ownerLine(MapProvince p) {
    final province = state.provinces[p.id]!;
    final ownerId = province.ownerId;
    if (ownerId == null) return 'Neutral';
    final conquered = province.isHome ? '' : ' (conquered)';
    return 'Owner: ${_playerName(ownerId)}$conquered';
  }

  /// "Morale: 20, rising to 70", or "Morale: 100" when it is at its target
  /// (or neutral: it doesn't move).
  String _moraleLine(MapProvince p) {
    final morale = state.provinces[p.id]!.morale.round();
    final target = targetMorale(state, map, p.id)?.round();
    if (target == null || target == morale) return 'Morale: $morale';
    final way = target > morale ? 'rising' : 'falling';
    return 'Morale: $morale, $way to $target';
  }

  /// "Garrison: 10k infantry", or "Garrison: none".
  String _garrisonLine(MapProvince p) {
    final garrison = state.provinces[p.id]!.garrison;
    if (troopCount(garrison) == 0) return 'Garrison: none';
    return 'Garrison: ${[for (final MapEntry(key: type, value: n) in garrison.entries) '${formatMen(n)} $type'].join(', ')}';
  }

  /// "Buildings: Recruitment office, Farm 2, Fortress 1 (damaged)" or
  /// "Buildings: none", then "Building: Farm 3, ready in 1d 4h" if it is
  /// building one, then "Guns: 4" ("Guns: 4 of 10" with a gun target) and
  /// "Making a gun, ready in 2h" if it has, wants or makes any.
  List<String> _buildingLines(MapProvince p) {
    final province = state.provinces[p.id]!;
    final names = [
      for (final b in Building.values)
        if (province.buildings.contains(b))
          '${buildingWithLevel(buildingNames[b]!, b, province.levelOf(b))}'
              '${province.damaged.contains(b) ? ' (damaged)' : ''}',
    ];
    final c = province.construction;
    return [
      'Buildings: ${names.isEmpty ? 'none' : names.join(', ')}',
      if (c != null)
        '${c.repair ? 'Repairing' : 'Building'}: '
            '${buildingWithLevel(buildingNames[c.building]!, c.building, c.level)}, '
            'ready in ${formatDuration(c.readyAt.difference(state.gameTime))}',
      if (province.guns > 0 || province.targetGuns > 0)
        province.targetGuns > 0
            ? 'Guns: ${province.guns} of ${province.targetGuns}'
            : 'Guns: ${province.guns}',
      if (province.makingGun case final g?)
        'Making a gun, '
            'ready in ${formatDuration(g.readyAt.difference(state.gameTime))}',
    ];
  }

  /// "Battle: 1d 14h", then one line per side, or nothing if no battle.
  List<String> _battleLines(Battle? battle) {
    if (battle == null) return const [];
    final high = highGround(state, map, battle);
    // ", high ground +13 %", for a side that has it.
    String ground(String side) {
      final percent = (((high[side] ?? 1) - 1) * 100).round();
      return percent == 0 ? '' : ', high ground +$percent %';
    }

    return [
      'Battle: ${formatDuration(state.gameTime.difference(battle.startedAt))}',
      for (final side in battleSides(state, battle))
        '${_playerName(side.playerId)}: ${formatMen(side.men)}'
            '${side.guns > 0 ? ' + ${side.guns} guns' : ''}, '
            'morale ${side.morale.round()}, lost ${formatMen(side.lost)}'
            '${ground(side.playerId)}',
    ];
  }

  /// What a barrage fires at, for people: "Eastholm's 1st Army", or the
  /// garrison's city, "Midvale".
  String _targetName(Barrage b) {
    final armyId = b.targetArmyId;
    if (armyId == null) return map.province(b.provinceId).name;
    final army = state.armies.where((a) => a.id == armyId).firstOrNull;
    return army == null
        ? 'an army'
        : "${_playerName(army.ownerId)}'s ${army.name}";
  }

  /// " (~250/day, cover −33 %)": the men [b] kills a day at its distance
  /// and through its target's cover, from its army's guns and morale now;
  /// "" if that army is gone.
  String _rate(Barrage b) {
    final army = state.armies.where((a) => a.id == b.armyId).firstOrNull;
    if (army == null) return '';
    final perDay = rangeDamageAt(
      army.guns,
      army.morale,
      b.km,
      cover: b.cover,
      range: b.range,
    ).round();
    return ' (~${formatMen(perDay)}/day${coverNote(b.cover, ', ')})';
  }

  /// "Firing at: Midvale, 6.0 km, 380 killed (~250/day)", if [a]'s guns
  /// are firing.
  List<String> _firingLines(Army a) => [
    if (barrageOf(state, a.id) case final b?)
      'Firing at: ${_targetName(b)}, ${b.km.toStringAsFixed(1)} km, '
          '${formatMen(b.lost)} killed${_rate(b)}',
  ];

  /// "Under fire: Westmark's 1st Army, 6.0 km, −380 so far (~250/day)",
  /// one line per barrage in [barrages].
  List<String> _underFireLines(Iterable<Barrage> barrages) => [
    for (final b in barrages)
      'Under fire: ${_firerName(b)}, ${b.km.toStringAsFixed(1)} km, '
          '−${formatMen(b.lost)} so far${_rate(b)}',
  ];

  /// Who fires [b]: "Westmark's 1st Army".
  String _firerName(Barrage b) {
    final name = state.armies.where((a) => a.id == b.armyId).firstOrNull?.name;
    return "${_playerName(b.ownerId)}'s ${name ?? 'army'}";
  }

  @override
  Widget build(BuildContext context) {
    // First line = title (bold), then the details; an army has its own top.
    final lines = switch (item) {
      Army a => [
        if (a.dugIn > 0) dugInLine(a),
        if (!a.moving) ..._battleLines(battleOf(state, a)),
        ..._firingLines(a),
        ..._underFireLines(barragesAt(state, a.id)),
      ],
      // A road battle, from its swords.
      Battle b => [
        'Battle near ${map.province(b.provinceId).name}',
        if (b.roadId case final roadId?) 'On the ${roadName(map, roadId)} road',
        ..._battleLines(b),
      ],
      // A group box: several armies of one owner, too close for a box each.
      List<Army> group => [
        '${group.length} armies · ${formatMen(groupMen(group))}',
        'Owner: ${_playerName(group.first.ownerId)}',
        for (final a in group) '${a.name}: ${formatMen(troopCount(a.units))}',
      ],
      MapProvince p => [
        p.isCapital ? '${p.name} (capital)' : p.name,
        _ownerLine(p),
        _moraleLine(p),
        if (rebelChance(state, p.id) case final risk when risk > 0)
          'Rebellion risk: ${(risk * 100).round()} % a day',
        'Terrain: ${p.terrain.name}',
        if (map.hasHeights) 'Height: ${p.height.round()} m',
        _garrisonLine(p),
        'Recruits: ${_number(recruitsPerDay(state, map, p.id))}/day '
            '(base ${_number(p.baseRecruitment)})'
            '${state.provinces[p.id]!.recruitmentPaused ? ', paused' : ''}',
        ..._buildingLines(p),
        ..._battleLines(battleIn(state, p.id)),
        // Its garrison shelled.
        ..._underFireLines(
          state.barrages.where(
            (b) => b.targetArmyId == null && b.provinceId == p.id,
          ),
        ),
      ],
      Road r => [
        '${map.province(r.provinceA).name} – ${map.province(r.provinceB).name}',
        'Length: ${r.length.toStringAsFixed(0)} km',
        if (r.quality < 1) 'Slow track (×${r.quality})',
        _heldLine(r),
        ?_railwayLine(r),
        ..._marchLines(r),
      ],
      _ => <String>['?'],
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item case final Army army) ...[
          ArmyDetails(map: map, state: state, army: army, speed: speed),
          if (lines.isNotEmpty) const SizedBox(height: 4),
        ] else
          Text(
            lines.first,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        for (final line in item is Army ? lines : lines.skip(1)) Text(line),
      ],
    );
  }

  /// Who holds [r]: "Held by Westmark", "Neutral", or, when shared,
  /// "Held by: Westmark 10.5 km, Eastholm 4.5 km".
  String _heldLine(Road r) {
    final held = <String?, double>{};
    var from = 0.0;
    for (final s in stretchesOf(state, r)) {
      held[s.ownerId] = (held[s.ownerId] ?? 0) + s.toKm - from;
      from = s.toKm;
    }
    String name(String? id) => id == null ? 'neutral' : _playerName(id);
    if (held.length == 1) {
      final only = held.keys.single;
      return only == null ? 'Neutral' : 'Held by ${name(only)}';
    }
    return 'Held by: ${[for (final MapEntry(:key, :value) in held.entries) '${name(key)} ${value.toStringAsFixed(1)} km'].join(', ')}';
  }

  /// The track along [r]: "Railway: 10.0 of 15.0 km, 2.5 km damaged"; null
  /// if it has none.
  String? _railwayLine(Road r) {
    final railway = state.railways[r.id];
    if (railway == null) return null;
    String km(List<KmSpan> spans) =>
        spans.fold(0.0, (sum, s) => sum + s.length).toStringAsFixed(1);
    final gauge = _gaugeText(railway, km);
    if (railwayWhole(state, r)) return 'Railway: all along$gauge';
    return 'Railway: ${km(railway.working)} of ${r.length.toStringAsFixed(1)} '
        'km${railway.damaged.isEmpty ? '' : ', ${km(railway.damaged)} km damaged'}'
        '$gauge';
  }

  /// [railway]'s gauge: " · wide", or " · 5.0 km wide, 10.0 km standard".
  /// Empty in a match where all nations have the same.
  String _gaugeText(Railway railway, String Function(List<KmSpan>) km) {
    if ({for (final p in state.players) p.gauge}.length < 2) return '';
    final wide = trackNotOf(railway, RailGauge.standard);
    final standard = trackNotOf(railway, RailGauge.wide);
    if (wide.isEmpty) return ' · standard';
    if (standard.isEmpty) return ' · wide';
    return ' · ${km(wide)} km wide, ${km(standard)} km standard';
  }

  /// 4.0 -> "4", 2.5 -> "2.5": no ".0" on whole numbers.
  String _number(double n) => n.toStringAsFixed(n % 1 == 0 ? 0 : 1);

  /// How long infantry marches along [r]: "Infantry: 0.6 days if all
  /// theirs, 0.7 if not"; on a road with slopes, its top if it is above
  /// both cities, then a line each way with what it climbs.
  List<String> _marchLines(Road r) {
    String days(String from) {
      final own = daysToMarch(r, unitSpeedsKmPerDay['infantry']!, from: from);
      return '${own.toStringAsFixed(1)} days if all theirs, '
          '${(own / foreignRoadSpeed).toStringAsFixed(1)} if not';
    }

    if (r.slopes.every((s) => s.slope == 0)) {
      return ['Infantry: ${days(r.provinceA)}'];
    }
    String way(String from, String to) {
      final climb = metresClimbed(r, from: from).round();
      return 'To ${map.province(to).name}: '
          '${climb == 0 ? 'no climb' : 'climbs $climb m'}, '
          'infantry ${days(from)}';
    }

    final top = r.heights.reduce(math.max);
    return [
      if (top > math.max(r.heights.first, r.heights.last))
        'Highest point: ${top.round()} m',
      way(r.provinceA, r.provinceB),
      way(r.provinceB, r.provinceA),
    ];
  }
}

/// Where an army that isn't marching is: "In Westmark", "Stopped on the
/// road", "Fighting at Midvale", "Fighting on the road near Midvale", and
/// ", then to Eastholm" when a battle stopped it on its way.
String armyStatus(GameState state, GameMap map, Army a) {
  final battle = battleOf(state, a);
  if (battle == null) {
    return a.roadId == null
        ? 'In ${map.province(a.provinceId).name}'
        : 'Stopped on the road';
  }
  final city = map.province(battle.provinceId).name;
  final doing = battle.corneredIds.contains(a.id)
      ? 'Cornered, fighting to the end'
      : 'Fighting';
  final where = battle.roadId == null
      ? '$doing at $city'
      : '$doing on the road near $city';
  final onItsWay = battle.roadId == null
      ? a.path.isNotEmpty
      : battle.haltedIds.contains(a.id);
  return onItsWay ? '$where, then to ${destinationName(a, map)}' : where;
}

/// "Midvale–Eastholm": the cities at both ends of road [roadId].
String roadName(GameMap map, String roadId) {
  final road = map.road(roadId);
  return '${map.province(road.provinceA).name}–'
      '${map.province(road.provinceB).name}';
}

/// Where [a] is going, after "To": its destination city ("Eastholm"),
/// or the road it will stop on ("the Midvale–Eastholm road"); with stops,
/// its last one.
String destinationName(Army a, GameMap map) {
  if (a.waypoints.isNotEmpty) {
    return switch (a.waypoints.last) {
      Waypoint(:final provinceId?) => map.province(provinceId).name,
      Waypoint(:final roadId?) => 'the ${roadName(map, roadId)} road',
      _ => '?',
    };
  }
  final roads = [?a.roadId, ...a.path];
  if (a.stopKm == null || roads.isEmpty) {
    return map.province(destinationOf(a, map)).name;
  }
  return 'the ${roadName(map, roads.last)} road';
}

/// All the men of [armies].
int groupMen(List<Army> armies) =>
    armies.fold(0, (n, a) => n + troopCount(a.units));

/// 38 hours -> "1d 14h", 5 hours -> "5h".
String formatDuration(Duration d) =>
    d.inDays > 0 ? '${d.inDays}d ${d.inHours % 24}h' : '${d.inHours}h';

/// Each building's name, e.g. "Recruitment office".
const buildingNames = {
  Building.recruitmentOffice: 'Recruitment office',
  Building.barracks: 'Barracks',
  Building.fortress: 'Fortress',
  Building.farm: 'Farm',
  Building.market: 'Market',
  Building.mine: 'Mine',
  Building.sawmill: 'Sawmill',
  Building.factory: 'Factory',
  Building.railwayStation: 'Railway station',
};

/// "Dug in: 60 %, cover −23 %" (or "Entrenched, cover −33 %" when fully
/// dug in): an army's trenches on a road.
String dugInLine(Army army) {
  final cover = coverNote(trenchCover(army));
  return army.dugIn >= 1
      ? 'Entrenched, $cover'
      : 'Dug in: ${(army.dugIn * 100).round()} %, $cover';
}

/// "cover −33 %" after [before]: how much a target's [cover] cuts range
/// fire at it; "" without cover (1).
String coverNote(double cover, [String before = '']) {
  final percent = ((1 - 1 / cover) * 100).round();
  return percent <= 0 ? '' : '${before}cover −$percent %';
}

/// Men, short: 850, 9.6k, 10k, 11.5k, 120k.
String formatMen(int men) {
  if (men < 1000) return '$men';
  final thousands = men / 1000;
  // One decimal below 100k, none above; no ".0".
  final text = thousands < 100
      ? thousands.toStringAsFixed(1)
      : thousands.toStringAsFixed(0);
  return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}k';
}

/// Men, exact, with a comma every three digits: 850, 9,612, 10,000.
String formatMenExact(int men) {
  final digits = '$men';
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}
