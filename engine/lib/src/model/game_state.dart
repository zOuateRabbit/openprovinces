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
  final List<Army> armies;
  final List<Battle> battles;
  final int nextArmyNumber; // the next army gets id "army-<n>": never reused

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
    List<Battle> battles = const [],
  }) : players = List.unmodifiable(players),
       provinces = Map.unmodifiable(provinces),
       armies = List.unmodifiable(armies),
       battles = List.unmodifiable(battles);

  /// A copy of this state with the given fields changed. The map, settings
  /// and random seed never change during a match.
  GameState copyWith({
    DateTime? gameTime,
    List<Player>? players,
    Map<String, ProvinceState>? provinces,
    List<Army>? armies,
    List<Battle>? battles,
    int? nextArmyNumber,
  }) => GameState(
    mapId: mapId,
    settings: settings,
    randomSeed: randomSeed,
    gameTime: gameTime ?? this.gameTime,
    players: players ?? this.players,
    provinces: provinces ?? this.provinces,
    armies: armies ?? this.armies,
    battles: battles ?? this.battles,
    nextArmyNumber: nextArmyNumber ?? this.nextArmyNumber,
  );
}
