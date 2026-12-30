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

/// The colour of [playerId] in [state], or grey for null and for the
/// neutral side (a neutral city's garrison in a battle).
Color colorOf(GameState state, String? playerId) =>
    playerColorAt(state.players.indexWhere((p) => p.id == playerId));

/// The colour of a stretch of road held by [ownerId]: theirs, softened
/// toward [neutral], the road's own grey, which a neutral stretch keeps.
Color roadColor(GameState state, String? ownerId, Color neutral) =>
    ownerId == null
    ? neutral
    : Color.lerp(neutral, colorOf(state, ownerId), 0.7)!;

/// The colour of a match's player number [i] (from 0); grey if below 0.
Color playerColorAt(int i) =>
    i < 0 ? neutralColor : playerColors[i % playerColors.length];

/// The name of [playerId] in [state], or "Neutral" for the neutral side.
String playerName(GameState state, String playerId) =>
    state.players.where((p) => p.id == playerId).firstOrNull?.name ?? 'Neutral';
