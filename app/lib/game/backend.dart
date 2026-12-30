import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show kIsWeb; // not in material_ui

/// Where a game's truth lives. The controller runs the engine on its own
/// copy of the state either way (so the map moves smoothly); the backend
/// says what else happens: who runs the bots and the clock, where our
/// orders go, and when a newer state replaces the controller's copy.
abstract class GameBackend {
  /// Whether the bots play in this app (locally), or elsewhere (the
  /// server).
  bool get runsBots;

  /// Whether the player picks the speed and pauses; if not, the game runs
  /// at its match's speed (`settings.speed`), never paused.
  bool get controlsTime;

  /// Whether the game can be saved to a file here.
  bool get canSave;

  /// Starts: [replace] is called with a newer state to show in place of
  /// the controller's copy, [notice] with a message for the player.
  void start({
    required void Function(GameState state) replace,
    required void Function(String message) notice,
  });

  /// Our [orders], just applied to the controller's copy.
  void gave(List<Order> orders);

  void dispose();
}

/// A game played in this app alone: its state is the controller's, the
/// bots play here, the player has the clock, and it saves to files (not in
/// a browser, which has none: [canSave]).
class LocalBackend implements GameBackend {
  const LocalBackend({this.canSave = !kIsWeb});

  @override
  bool get runsBots => true;
  @override
  bool get controlsTime => true;
  @override
  final bool canSave;

  @override
  void start({
    required void Function(GameState state) replace,
    required void Function(String message) notice,
  }) {}

  @override
  void gave(List<Order> orders) {}

  @override
  void dispose() {}
}
