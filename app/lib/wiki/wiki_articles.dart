import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show buildingNames, formatMen, formatMenExact;

/// A piece of an article.
sealed class WikiBlock {
  const WikiBlock();

  /// Its words, for the search.
  Iterable<String> get words;
}

/// A paragraph.
class WikiText extends WikiBlock {
  const WikiText(this.text);

  final String text;

  @override
  Iterable<String> get words => [text];
}

/// A title inside an article.
class WikiTitle extends WikiBlock {
  const WikiTitle(this.text);

  final String text;

  @override
  Iterable<String> get words => [text];
}

/// A list of points.
class WikiList extends WikiBlock {
  const WikiList(this.points);

  final List<String> points;

  @override
  Iterable<String> get words => points;
}

/// A table: its [head], then its [rows].
class WikiTable extends WikiBlock {
  const WikiTable(this.head, this.rows);

  final List<String> head;
  final List<List<String>> rows;

  @override
  Iterable<String> get words => [...head, ...rows.expand((r) => r)];
}

/// A tip, or something not in the game yet: set apart.
class WikiNote extends WikiBlock {
  const WikiNote(this.text);

  final String text;

  @override
  Iterable<String> get words => [text];
}

/// An article of the wiki; [seeAlso]: the ids of others on what it is about.
class WikiArticle {
  const WikiArticle({
    required this.id,
    required this.title,
    required this.icon,
    required this.summary,
    required this.blocks,
    this.seeAlso = const [],
  });

  final String id;
  final String title;
  final IconData icon;
  final String summary;
  final List<WikiBlock> blocks;
  final List<String> seeAlso;

  /// Whether every word of [search] is somewhere in it.
  bool matches(String search) {
    final text = [
      title,
      summary,
      ...blocks.expand((b) => b.words),
    ].join(' ').toLowerCase();
    return search.toLowerCase().split(' ').every(text.contains);
  }
}

/// The first article: what a new player reads.
const howToPlayId = 'how-to-play';

/// The wiki. Its figures are the engine's own (never typed here), so they
/// stay right when the rules are tuned.
final List<WikiArticle> wikiArticles = [
  WikiArticle(
    id: howToPlayId,
    title: 'How to play',
    icon: Icons.school_outlined,
    summary: 'Your first game, step by step',
    seeAlso: const ['moving', 'battles', 'cities', 'keys'],
    blocks: [
      const WikiText(
        'You lead a nation in 1914. Provinces, each with a city, are linked '
        'by roads: march your armies along them, take cities, and keep your '
        'people fed and your factories running.',
      ),
      const WikiTitle('Your first moves'),
      const WikiList([
        'A game on this device opens paused. Look around, then press Space '
            'to let time run. Keys 1 to 5 change the speed.',
        'Click your army, press M, then click a city: it marches there. Or '
            'just drag the army to where it should go.',
        'Take the neutral city between you and the enemy early: it is '
            'defended, but weakly.',
        'Click one of your cities to build. A recruitment office brings '
            'men, a farm food, a market money, and a factory guns.',
        'Watch the bar under the map. A stock in red is falling: hover it '
            'to see why.',
      ]),
      const WikiTitle('Taking a city'),
      const WikiText(
        'An army that enters a city with no enemy left in it takes it. If '
        'there is a garrison or an army, they fight first. A city you have '
        'just taken is unhappy and may rebel: leave an army there while it '
        'calms down.',
      ),
      const WikiTitle('Winning'),
      WikiText(
        'Hold every nation\'s capital, a share of the provinces, or a share '
        'of the points, for ${_time(victoryHold)} and you win: a new game '
        'asks which of them count. Everyone is told when that time starts to '
        'run, and can still stop it. A nation with no city and no army left '
        'is defeated; the last one standing wins at once.',
      ),
      WikiText(
        'Points come from cities (${pointsPerCity.toInt()} each, a capital '
        '${pointsPerCapital.toInt()} more), buildings '
        '(${pointsPerBuildingLevel.toInt()} per level, none while damaged), '
        'men (1 per $menPerPoint) and guns (1 per $gunsPerPoint). Your share '
        'of all the points on the map is in the top bar: click it to see '
        'every nation\'s.',
      ),
    ],
  ),
  WikiArticle(
    id: 'time',
    title: 'Time and speed',
    icon: Icons.schedule,
    summary: 'The story calendar, and how fast it goes',
    seeAlso: const ['how-to-play', 'online'],
    blocks: const [
      WikiText(
        'The date at the top is the time that counts: marches, buildings '
        'and recruits are all in story days. The speed says how much faster '
        'than real time it goes: at 24×, 24 story days pass in a real day.',
      ),
      WikiTable(
        ['Speed', 'A story day lasts'],
        [
          ['1×', '1 real day'],
          ['24×', '1 hour'],
          ['240×', '6 minutes'],
          ['1440×', '1 minute'],
        ],
      ),
      WikiText(
        'In a game on this device, you choose the speed when you make it, '
        'can change it at any time, and can pause. '
        'Online, the match has its own speed and goes on while you are away.',
      ),
      WikiText(
        'An army on its way shows both: the real time left, and the story '
        'date it arrives.',
      ),
    ],
  ),
  WikiArticle(
    id: 'moving',
    title: 'Armies and marching',
    icon: Icons.near_me_outlined,
    summary: 'Orders, routes, stops and forced marches',
    seeAlso: const ['battles', 'artillery', 'keys'],
    blocks: [
      WikiTable(
        const ['Army', 'Speed'],
        [
          [
            'Infantry',
            '${_num(unitSpeedsKmPerDay['infantry']!)} km a story day',
          ],
          ['With guns', '${_num(gunSpeedKmPerDay)} km a story day'],
        ],
      ),
      const WikiText('A poor road slows everyone down.'),
      const WikiTitle('Uphill'),
      WikiText(
        'Marching uphill is slower, the steeper the slower: at a slope of '
        '${_num(steepSlope / 2)} % (${_num(steepSlope * 5)} m up per km) an '
        'army goes at ${(climbPace(steepSlope / 2) * 100).round()} % of its '
        'speed, from ${_num(steepSlope)} % at '
        '${(steepPace * 100).round()} %. Downhill is no faster than flat, '
        'and trains don\'t mind slopes. Each city\'s height is next to its '
        'name; a road\'s details give the climb and the time each way.',
      ),
      const WikiTitle('Whose road it is'),
      WikiText(
        'That is the speed on your own roads. On the map, each stretch of a '
        'road has the colour of who holds it. On the stretches '
        'held by someone else, or by nobody, armies march at '
        '${(foreignRoadSpeed * 100).round()} % of it. A road between two of '
        'your cities is all yours; between yours and another\'s, half is. '
        'When a city changes hands, its new owner takes over its roads '
        'little by little, ${_num(roadControlKmPerDay)} km a story day.',
      ),
      const WikiText(
        'An army takes the road it marches along, right behind it: those '
        'that follow go at full speed. Where it stands, the enemy can\'t '
        'take the road back; once it leaves, the line drifts back to the '
        'middle. A broken army holds nothing.',
      ),
      const WikiTitle('By train'),
      WikiText(
        'Where your railway works, an army takes the train by itself if it '
        'gets there sooner: ${_num(trainKmPerDay)} km a story day, guns or '
        'not. Boarding takes ${_time(boardingTime)}, but only '
        '${_time(stationBoardingTime)} in a city with a working railway '
        'station, so short trips are made on foot. It gets off where the '
        'track ends, and to fight. A broken army flees on foot.',
      ),
      const WikiTitle('Orders'),
      const WikiList([
        'Move to (M), then click a city or any spot on a road. Or drag the '
            'army there.',
        'Shift+click adds a stop to its route.',
        'Stop (S) halts it where it is, on the road too.',
        'Armies close together share one box: an order to the box goes to '
            'all of them.',
        'Shift+drag around several armies (or the button at the bottom '
            'right of the map, then drag) selects them together.',
      ]),
      const WikiTitle('Merging'),
      WikiText(
        'Armies in the same city, or stopped within ${_num(mergeKm)} km of '
        'each other on a road, can merge into one, but not during a battle. '
        'The biggest keeps its name and orders. Men and guns add up, and '
        'morale is averaged by men: fresh troops lift tired ones, and tired '
        'ones pull them down.',
      ),
      const WikiText(
        'Far apart? Select them together, then Gather (G) and a city or a '
        'road: the first one there waits, and the others merge into it as '
        'they arrive. An army given another order, or beaten, drops out.',
      ),
      const WikiText(
        'The other way round, an army standing still can be split: choose '
        'the men and guns that leave, and they form a new army beside it.',
      ),
      const WikiTitle('Forced march'),
      WikiText(
        'Forced (F), an army goes ×${_num(forcedMarchSpeed)} faster but '
        'loses ${_num(forcedMarchMoralePerDay)} morale a day (neither on a '
        'train). At '
        '${_num(forcedMarchMinMorale)} morale it is too tired, and slows '
        'down by itself.',
      ),
      const WikiTitle('Refilling'),
      const WikiText(
        'In your own cities, an army takes men from the garrison and guns '
        'from the city, up to the numbers you set in its panel. Passing '
        'through is enough.',
      ),
    ],
  ),
  WikiArticle(
    id: 'battles',
    title: 'Battles',
    icon: Icons.shield_outlined,
    summary: 'Strength, ground, luck and retreat',
    seeAlso: const ['morale', 'artillery', 'trenches'],
    blocks: [
      const WikiText(
        'Enemies who meet, in a city or on a road, fight until one side is '
        'left. Losses come hour by hour; more armies can join at any time.',
      ),
      const WikiTitle('Strength'),
      WikiText(
        "A side's strength is its men, plus $gunWorth for each gun, times "
        'its morale, times its ground, times a little luck '
        '(×${_num(luckMin)} to ×${_num(luckMax)}). Each day it kills '
        '${_percent(damagePerDay)} of that strength.',
      ),
      const WikiTitle('Defending a city'),
      WikiText(
        'Whoever owns the city fights ×${_num(cityBonus)} better, and the '
        'land adds to it. A fortress adds ×${_num(fortressBonus)} more.',
      ),
      WikiTable(
        const ['Terrain', 'Bonus', 'With the city'],
        [
          for (final MapEntry(key: terrain, value: bonus)
              in terrainBonus.entries)
            [
              _capital(terrain.name),
              '×${_num(bonus)}',
              '×${_num(bonus * cityBonus)}',
            ],
        ],
      ),
      WikiText(
        'On a road there is no city bonus, but whoever owns the nearer '
        'province gets ×${_num(roadBonus)}.',
      ),
      const WikiTitle('High ground'),
      WikiText(
        'Troops above their enemy fight better, the steeper the better: '
        '+${_percent((highGroundBonus - 1) / 2)} on a slope of '
        '${_num(steepSlope / 2)} %, up to +${_percent(highGroundBonus - 1)} '
        'from ${_num(steepSlope)} %. On a road, it goes by where the armies '
        'stand. In a city, by the last ${_num(approachKm)} km of the road '
        'each attacker came along: climbing to it helps the defenders, '
        'coming down on it helps the attacker. It adds to the city, the '
        'land and the fortress.',
      ),
      const WikiTitle('Breaking and leaving'),
      WikiList([
        'Losing 10 % of its men costs an army '
            '${_num(10 * moraleLossFactor)} morale.',
        'Below ${_num(breakMorale)} morale it breaks and flees to your '
            'nearest city. With no city left, it surrenders.',
        'A fleeing army can\'t pass through an enemy. Blocked or caught up, '
            'it is cornered: it fights to the end, and marches on if it '
            'wins.',
        'You can order an army out of a battle, for '
            '${_num(pullOutMorale)} morale.',
        'A garrison never leaves: it fights to the last man.',
      ]),
    ],
  ),
  WikiArticle(
    id: 'artillery',
    title: 'Artillery',
    icon: Icons.track_changes,
    summary: 'Guns, shells and firing from afar',
    seeAlso: const ['battles', 'trenches', 'cities'],
    blocks: [
      WikiText(
        'Factories make guns, one at a time, while their city has fewer than '
        'you asked for. A gun costs ${_cost(gunCost)}.',
      ),
      WikiTable(
        const ['Factory', 'One gun every'],
        [
          for (var level = 1; level <= maxLevel[Building.factory]!; level++)
            ['Level $level', _time(gunTime(level))],
        ],
      ),
      const WikiTitle('Firing at range'),
      WikiText(
        'Standing still, guns fire at enemies up to ${_num(gunRangeKm)} km '
        'away: full damage close by, half at ${_num(gunRangeKm / 2)} km, '
        'none at the end. On the move they are silent, and in a battle they '
        'fight with their men.',
      ),
      WikiText(
        'Height changes how far they reach: ${_num(rangePer100m)} km more for '
        'every 100 m above the target, up to '
        '${_num(gunRangeKm + maxRangeChange)} km, and as much less below it, '
        'down to ${_num(gunRangeKm - maxRangeChange)} km. The disc around a '
        'selected army is its range on the flat. What it really reaches is '
        'in amber: the roads, stronger where it hits harder, and a ring '
        'around each enemy in range. Drag an army to see it from anywhere.',
      ),
      const WikiTable(
        ['Fire mode', 'Fires at'],
        [
          ['At will', 'Any enemy within range'],
          ['Return fire', 'Only armies whose guns fire at it'],
          ['Hold fire', 'Nobody'],
        ],
      ),
      const WikiText(
        'Bombard sends an army to the distance you choose from a target, to '
        'fire at it from there. Shelling alone never takes a city.',
      ),
      const WikiTitle('Costs'),
      WikiList([
        'A gun that fires uses ${_num(shellsPerDay)} materials a day. '
            'Without enough, it fires less.',
        'Every gun costs ${_num(gunUpkeep)} money a day.',
        'When a city falls, its new owner gets '
            '${_percent(capturedGunShare)} of its guns.',
      ]),
    ],
  ),
  WikiArticle(
    id: 'trenches',
    title: 'Trenches and cover',
    icon: Icons.landscape_outlined,
    summary: 'Standing still pays off',
    seeAlso: const ['battles', 'artillery'],
    blocks: [
      WikiText(
        'An army standing still on a road digs in. After '
        '${digTime.inDays} story days it is entrenched: guns hurt it '
        '${_percent(1 - 1 / trenchBonus)} less, and it fights '
        '×${_num(trenchBonus)} better in a battle there. Marching off '
        'leaves the trenches behind.',
      ),
      const WikiText(
        'In a city there are no trenches: the city, its land and its '
        'fortress give the cover, to every army in it.',
      ),
      WikiTable(
        const ['City', 'Shelling hurts less by'],
        [
          for (final MapEntry(key: terrain, value: bonus)
              in terrainBonus.entries)
            [_capital(terrain.name), _percent(1 - 1 / (bonus * cityBonus))],
        ],
      ),
    ],
  ),
  WikiArticle(
    id: 'morale',
    title: 'Morale and rebellion',
    icon: Icons.military_tech_outlined,
    summary: 'What armies and cities think of you',
    seeAlso: const ['battles', 'cities'],
    blocks: [
      const WikiText(
        'Morale goes from 0 to 100. An army at half morale fights half as '
        'well; a province at half morale gives half as much.',
      ),
      const WikiTitle('Armies'),
      WikiList([
        'Lose morale with their men, on forced marches, and when hungry '
            '(up to ${_num(hungerMoralePerDay)} a day).',
        'Get back ${_num(restMoralePerDay)} a day resting in your cities.',
      ]),
      const WikiTitle('Provinces'),
      WikiList([
        'A captured one starts at ${_num(capturedMorale)}, then moves '
            '${_num(moraleDriftPerDay)} a day toward its own level.',
        'That level is higher the more of its neighbours you hold: from '
            '${_num(conqueredMorale)} alone, to '
            '${_num(conqueredMorale + neighbourMorale)} surrounded by yours.',
        'An enemy army close by lowers it by ${_num(threatMorale)}.',
      ]),
      const WikiTitle('Rebellion'),
      WikiText(
        'Below ${_num(rebelMorale)} morale, a captured province may rebel '
        'each midnight and go back to who held it before. Your army standing '
        'in the city prevents it.',
      ),
    ],
  ),
  WikiArticle(
    id: 'cities',
    title: 'Cities and buildings',
    icon: Icons.location_city,
    summary: 'What to build, its price and its levels',
    seeAlso: const ['resources', 'recruits', 'artillery'],
    blocks: [
      WikiTable(
        const ['Building', 'What it does', 'Price', 'Time'],
        [
          for (final b in Building.values)
            [
              buildingNames[b]!,
              switch (b) {
                Building.recruitmentOffice => 'Recruits men',
                Building.barracks => '×${_num(barracksFactor)} recruits',
                Building.fortress => '×${_num(fortressBonus)} city defence',
                Building.farm => '×${_num(farmFactor)} food',
                Building.market => '×${_num(marketFactor)} money',
                Building.mine => 'More materials, best in mountains',
                Building.sawmill => 'More materials, best in forests',
                Building.factory => 'Makes guns',
                Building.railwayStation => 'Lays and repairs railways',
              },
              _cost(buildingCost[b]!),
              _time(buildingTime[b]!),
            ],
        ],
      ),
      WikiText(
        'These are for level 1. Most buildings go up to level '
        '${maxLevel[Building.farm]}: each level costs and takes '
        '×${_num(levelGrowth)} the one before, and adds '
        '${_percent(levelYield)} of what it added.',
      ),
      const WikiList([
        'A city builds one thing at a time; the rest waits in its queue.',
        'Order a building again to queue its next level. Cancelling a level '
            'cancels the higher ones too.',
        'With money, Speed up halves the time left and Finish now ends it.',
        'Double-click a building in the city panel to order it at once.',
      ]),
      const WikiTitle('Mines and sawmills'),
      const WikiText(
        'What they add to a province\'s materials depends on its terrain. A '
        'city can have both: their bonuses add up.',
      ),
      WikiTable(
        const ['Terrain', 'Mine', 'Sawmill'],
        [
          for (final t in Terrain.values)
            [
              _capital(t.name),
              '+${_percent(mineFactor[t]! - 1)}',
              '+${_percent(sawmillFactor[t]! - 1)}',
            ],
        ],
      ),
      const WikiTitle('Railways'),
      WikiText(
        'A railway station lays track along all its city\'s roads, '
        '${_num(railwayKmPerDay)} km a day on each, as far as you hold them. '
        'The next city needs its own station to go on. You pay each km '
        '(${_cost(railwayCostPerKm)}) as it is laid; the work always leaves '
        '${_num(railwayReserve)} money and materials in your stock.',
      ),
      WikiText(
        'Track is damaged where its road changes hands. Stations repair it '
        'by themselves, for ${_percent(railwayRepairShare)} of the price and '
        'time of new track. A captured station is off: '
        'repair it, then switch it on in the city panel.',
      ),
      WikiText(
        'Nations can have different track: standard or wide. Track of the '
        'other gauge is purple on the map. Under the station\'s switch, '
        'choose to keep it, only repaired, or to convert it to yours, for '
        '${_percent(railwayConversionShare)} of the price and time of new '
        'track. Armies can ride track you keep, but where two gauges meet '
        'they board another train.',
      ),
      WikiText(
        'A city linked to your capital by working track all the way, on '
        'roads and through cities you hold, gives '
        '${_percent(railLinkBonus)} more food, materials and money, and your '
        'capital ${_percent(capitalLinkBonus)} more for each such city (at '
        'most ${_percent(capitalLinkBonusMax)}). A change of gauge on the '
        'way halves it. One cut, and every city behind it loses its bonus.',
      ),
      const WikiTitle('Upkeep and damage'),
      WikiText(
        'Buildings cost ${_percent(buildingUpkeepShare)} of their price a '
        'day. If you cannot pay, all your buildings stop until you can. '
        'Those of a captured city are damaged: a repair costs '
        '${_percent(repairShare)} of the price.',
      ),
    ],
  ),
  WikiArticle(
    id: 'resources',
    title: 'Resources',
    icon: Icons.inventory_2_outlined,
    summary: 'Money, food and materials',
    seeAlso: const ['cities', 'morale'],
    blocks: [
      const WikiText(
        'Every province gives some of each, into one stock for the whole '
        'nation. How much depends on its land, its size and its morale; '
        'your capital gives the most.',
      ),
      WikiTable(
        const ['Terrain', 'Food', 'Materials', 'Money'],
        [
          for (final MapEntry(key: terrain, value: mix) in terrainMix.entries)
            [
              _capital(terrain.name),
              _num(mix[Resource.food]!),
              _num(mix[Resource.materials]!),
              _num(mix[Resource.money]!),
            ],
        ],
      ),
      const WikiText('A day, for each man of its base recruitment.'),
      WikiList([
        'Food feeds your armies: ${_num(foodPerManPerDay)} a man each day. '
            'With none left, they lose morale. Garrisons eat for free.',
        'Materials go into buildings, guns, shells and railways. Mines and '
            'sawmills make more of them.',
        'Money goes into buildings and guns, and speeds up building.',
      ]),
    ],
  ),
  WikiArticle(
    id: 'recruits',
    title: 'Recruits and garrisons',
    icon: Icons.groups_outlined,
    summary: 'Where your men come from',
    seeAlso: const ['cities', 'moving'],
    blocks: [
      WikiText(
        'Each city with a recruitment office gains men all day long: its '
        'base, ×${_num(capitalFactor)} in your capital, ×'
        '${_num(barracksFactor)} with barracks, times its morale. An enemy '
        'army in the city cuts it to ${_percent(occupiedFactor)}.',
      ),
      const WikiText(
        'Recruits join the garrison, which defends its city and never '
        'moves. In the city panel you can raise a new army from it; an army '
        'standing there can take men from it, or leave some.',
      ),
      const WikiNote(
        'Men in a garrison eat for free, men in an army do not. When food '
        'runs short, leaving men in a garrison helps at once.',
      ),
    ],
  ),
  WikiArticle(
    id: 'online',
    title: 'Playing online',
    icon: Icons.public,
    summary: 'Accounts, matches and nations',
    seeAlso: const ['time'],
    blocks: const [
      WikiText(
        'Online matches run on the server, day and night, whether you are '
        'there or not. Give your orders, come back later.',
      ),
      WikiList([
        'You need an account; for now, making one takes an invite code.',
        'My games lists your matches, and the free nations you can take.',
        'An order leaves at once, and the server confirms it a moment '
            'later. If it cannot be done, a note says why.',
      ]),
    ],
  ),
  WikiArticle(
    id: 'keys',
    title: 'Keys and mouse',
    icon: Icons.keyboard_outlined,
    summary: 'Every shortcut',
    seeAlso: const ['how-to-play', 'moving'],
    blocks: const [
      WikiTable(
        ['Key', 'What it does'],
        [
          ['Space', 'Pause or play'],
          ['1, 2, 3, 4', 'Speed'],
          ['M', 'Move to: then click where'],
          ['S', 'Stop the army'],
          ['F', 'Forced march, on or off'],
          ['Esc', 'Cancel, or select nothing'],
          ['P', 'Show or hide the side panel'],
          ['H', 'History'],
          ['Home', 'Whole map'],
          ['Ctrl+S', 'Save (in the installed app)'],
          ['Ctrl+O', 'Load (in the installed app)'],
        ],
      ),
      WikiTable(
        ['Mouse', 'What it does'],
        [
          ['Click', 'Select'],
          ['Drag an army', 'Send it there'],
          ['Drag the map', 'Move around'],
          ['Shift+click', 'Add a stop'],
          ['Wheel, double-click', 'Zoom'],
        ],
      ),
    ],
  ),
];

/// The article [id].
WikiArticle wikiArticle(String id) =>
    wikiArticles.firstWhere((a) => a.id == id);

/// 25.0 -> "25", 1.25 -> "1.25", 1.875 -> "1.88": two decimals at most,
/// none that say nothing.
String _num(double n) => n
    .toStringAsFixed(2)
    .replaceFirst(RegExp(r'0+$'), '')
    .replaceFirst(RegExp(r'\.$'), '');

String _percent(double share) => '${(share * 100).round()} %';

String _capital(String word) => word[0].toUpperCase() + word.substring(1);

/// "5k money, 20k materials".
String _cost(Map<Resource, double> cost) => [
  for (final MapEntry(key: resource, value: n) in cost.entries)
    '${formatMen(n.round())} ${resource.name}',
].join(', ');

/// "1 day", "2 days", "12 hours".
String _time(Duration d) {
  final (n, unit) = d.inHours % 24 == 0
      ? (d.inDays, 'day')
      : (d.inHours, 'hour');
  return '${formatMenExact(n)} $unit${n == 1 ? '' : 's'}';
}
