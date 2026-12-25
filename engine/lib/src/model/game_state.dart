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

  // Not `const`: the collections are copied into unmodifiable ones.
  GameState({
    required this.mapId,
    required this.settings,
    required this.gameTime,
    required this.randomSeed,
    required List<Player> players,
    required Map<String, ProvinceState> provinces,
    required List<Army> armies,
    List<Battle> battles = const [],
  }) : players = List.unmodifiable(players),
       provinces = Map.unmodifiable(provinces),
       armies = List.unmodifiable(armies),
       battles = List.unmodifiable(battles);
}
