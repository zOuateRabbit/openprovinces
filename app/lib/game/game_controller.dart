import 'package:engine/engine.dart';
import 'package:flutter/scheduler.dart' show Ticker; // not in material_ui
import 'package:material_ui/material_ui.dart';

/// Runs a local game: holds its state and advances it every frame by the
/// real time elapsed × speed. Widgets listen to it and rebuild.
class GameController extends ChangeNotifier {
  GameController({
    required this.map,
    // A private field set from a named parameter: callers still write
    // `state:` (Dart drops the underscore for the parameter's name).
    required this._state,
    required TickerProvider vsync,
  }) {
    _ticker = vsync.createTicker(_onTick)..start();
  }

  final GameMap map;

  GameState _state;
  GameState get state => _state;

  /// Speeds on offer. 1× = 1 story day per real hour; 1000× is for
  /// developers (a story day in about 4 s), hidden later.
  static const speeds = [1, 10, 60, 1000];

  int _speed = 1;
  int get speed => _speed;
  set speed(int value) {
    _speed = value;
    notifyListeners(); // the speed selector shows the new value
  }

  bool _paused = false;
  bool get paused => _paused;
  void togglePause() {
    _paused = !_paused;
    notifyListeners();
  }

  /// A longer gap between two frames (window minimised, debugger stop)
  /// counts as this much, so the game never jumps ahead.
  static const maxFrame = Duration(milliseconds: 250);

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero; // ticker time of the previous frame

  /// Called by Flutter once per frame (about 60 times a second).
  void _onTick(Duration now) {
    var real = now - _lastTick;
    _lastTick = now;
    if (_paused) return;
    if (real > maxFrame) real = maxFrame;
    // 1× = 24 story minutes per real minute.
    _state = advance(_state, map, real * (24 * _speed));
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose(); // stop being called every frame
    super.dispose();
  }
}
