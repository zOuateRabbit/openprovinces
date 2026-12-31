import 'events.dart';
import 'match_settings.dart';
import 'match_state.dart';

/// The whole state of one match at one moment: what advance() takes and
/// returns.
class GameState {
  final String mapId;
  final MatchSettings settings;
  final DateTime gameTime; // the story calendar, in UTC
  final int randomSeed;
  final List<Player> players;
  final Map<String, ProvinceState> provinces; // by province id

  /// Who holds which stretch of each road, by road id. A road missing (a
  /// match not advanced yet, or saved before this existed) is as at a
  /// match's start: read it with stretchesOf (road_control.dart).
  final Map<String, List<RoadStretch>> roads;

  /// The railways along the roads that have one, by road id.
  final Map<String, Railway> railways;
  final List<Army> armies;
  final List<Battle> battles;

  /// The armies' guns firing at range, one per army firing.
  final List<Barrage> barrages;
  final int nextArmyNumber; // the next army gets id "army-<n>": never reused
  final int nextBattleNumber; // the next battle's number: never reused

  /// The battles that are over, oldest first, for their reports.
  final List<FinishedBattle> finishedBattles;

  /// Each player's national stock of every resource, by player id. A
  /// player or resource missing has 0.
  final Map<String, Map<Resource, double>> stocks;

  /// What happened so far in the match, oldest first (within one advance,
  /// battle by battle).
  final List<GameEvent> events;

  /// Each player's snapshot at the match's start, then at each story
  /// midnight, oldest first: for the History sheet.
  final List<PlayerDay> history;

  /// The victory conditions held now, that win the match if held long
  /// enough (see victory.dart).
  final List<VictoryClaim> claims;

  /// How the match ended; null while it goes on. Once it is over, nothing
  /// changes any more: no time, no orders.
  final Victory? victory;

  // Not `const`: the collections are copied into unmodifiable ones.
  GameState({
    required this.mapId,
    required this.settings,
    required this.gameTime,
    required this.randomSeed,
    required List<Player> players,
    required Map<String, ProvinceState> provinces,
    required List<Army> armies,
    required this.nextArmyNumber,
    Map<String, List<RoadStretch>> roads = const {},
    Map<String, Railway> railways = const {},
    List<Battle> battles = const [],
    List<Barrage> barrages = const [],
    this.nextBattleNumber = 1,
    List<FinishedBattle> finishedBattles = const [],
    List<GameEvent> events = const [],
    List<PlayerDay> history = const [],
    Map<String, Map<Resource, double>> stocks = const {},
    List<VictoryClaim> claims = const [],
    this.victory,
  }) : claims = List.unmodifiable(claims),
       stocks = Map.unmodifiable({
         for (final MapEntry(:key, :value) in stocks.entries)
           key: Map<Resource, double>.unmodifiable(value),
       }),
       roads = Map.unmodifiable({
         for (final MapEntry(:key, :value) in roads.entries)
           key: List<RoadStretch>.unmodifiable(value),
       }),
       railways = Map.unmodifiable(railways),
       players = List.unmodifiable(players),
       provinces = Map.unmodifiable(provinces),
       armies = List.unmodifiable(armies),
       battles = List.unmodifiable(battles),
       barrages = List.unmodifiable(barrages),
       finishedBattles = List.unmodifiable(finishedBattles),
       events = List.unmodifiable(events),
       history = List.unmodifiable(history);

  /// This state with [happened] added at the end of [events].
  GameState withEvents(List<GameEvent> happened) =>
      happened.isEmpty ? this : copyWith(events: [...events, ...happened]);

  /// A copy of this state with the given fields changed. The map, settings
  /// and random seed never change during a match.
  GameState copyWith({
    DateTime? gameTime,
    List<Player>? players,
    Map<String, ProvinceState>? provinces,
    Map<String, List<RoadStretch>>? roads,
    Map<String, Railway>? railways,
    List<Army>? armies,
    List<Battle>? battles,
    List<Barrage>? barrages,
    int? nextArmyNumber,
    int? nextBattleNumber,
    List<FinishedBattle>? finishedBattles,
    List<GameEvent>? events,
    List<PlayerDay>? history,
    Map<String, Map<Resource, double>>? stocks,
    List<VictoryClaim>? claims,
    Victory? victory,
  }) => GameState(
    mapId: mapId,
    settings: settings,
    randomSeed: randomSeed,
    gameTime: gameTime ?? this.gameTime,
    players: players ?? this.players,
    provinces: provinces ?? this.provinces,
    roads: roads ?? this.roads,
    railways: railways ?? this.railways,
    armies: armies ?? this.armies,
    battles: battles ?? this.battles,
    barrages: barrages ?? this.barrages,
    nextArmyNumber: nextArmyNumber ?? this.nextArmyNumber,
    nextBattleNumber: nextBattleNumber ?? this.nextBattleNumber,
    finishedBattles: finishedBattles ?? this.finishedBattles,
    events: events ?? this.events,
    history: history ?? this.history,
    stocks: stocks ?? this.stocks,
    claims: claims ?? this.claims,
    victory: victory ?? this.victory,
  );

  /// How much of [resource] [playerId] has in stock.
  double stockOf(String playerId, Resource resource) =>
      stocks[playerId]?[resource] ?? 0;
}
