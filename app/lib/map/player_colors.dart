import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

/// Player colours, by the player's order in the match. Later: chosen by the
/// player (a cosmetic).
const playerColors = <Color>[
  Colors.blue,
  Colors.red,
  Colors.green,
  Colors.orange,
  Colors.purple,
  Colors.teal,
  Colors.brown,
  Colors.pink,
];
const neutralColor = Colors.grey;

/// The colour of [playerId] in [state], or grey for null (neutral).
Color colorOf(GameState state, String? playerId) {
  if (playerId == null) return neutralColor;
  final i = state.players.indexWhere((p) => p.id == playerId);
  return playerColors[i % playerColors.length];
}
