import 'package:engine/engine.dart';

/// A match the server runs: its [map]'s name (its file in the maps folder,
/// without ".json"), when it was last ticked in real time ([updatedAt],
/// null for a save copied from the app, not ticked yet), and its [state].
typedef ServerMatch = ({String map, DateTime? updatedAt, GameState state});

/// [match] as a match file's JSON.
Map<String, dynamic> matchToJson(ServerMatch match) => {
  'map': match.map,
  'updatedAt': match.updatedAt?.toUtc().toIso8601String(),
  'game': gameStateToJson(match.state),
};

/// A match file's JSON read back. An app save is read too: its map is
/// under "mapAsset", and it has no "updatedAt". Throws [FormatException]
/// if it isn't a match.
ServerMatch matchFromJson(Map<String, dynamic> json) {
  final map = json['map'] ?? json['mapAsset'];
  final game = json['game'];
  if (map is! String || game is! Map<String, dynamic>) {
    throw const FormatException('Not a match: no map or game');
  }
  final updatedAt = json['updatedAt'];
  return (
    map: map,
    updatedAt: updatedAt is String ? DateTime.parse(updatedAt) : null,
    state: gameStateFromJson(game),
  );
}
