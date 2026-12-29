import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'player_colors.dart' show colorOf;

/// Men killed, as numbers rising from where they fell: by guns at range
/// (at their target), and in battles (at the battle, one number per side,
/// spread left and right). Dead are added up per target, or per side of a
/// battle, and about once a real second the sum rises ("−120") and fades.
///
/// The map view calls [tick] on every frame with the state and the real
/// time; the painter draws [visible], and repaints when this notifies.
class FireFloats extends ChangeNotifier {
  /// How long a number takes to rise and fade.
  static const lifetime = Duration(milliseconds: 1500);

  /// How often each target shows its dead, at most.
  static const every = Duration(seconds: 1);

  /// What each count of dead (a barrage, a battle side) was at the last
  /// tick, to see how many more fell since.
  final _seen = <String, int>{};

  /// Men killed per target since its last number, not shown yet.
  final _pending = <String, int>{};

  /// When each target last showed a number.
  final _lastShown = <String, Duration>{};

  /// The numbers in the air.
  final _floats = <_Float>[];

  /// Whether a number is in the air.
  bool get isNotEmpty => _floats.isNotEmpty;

  /// The time of the last [tick].
  Duration _now = Duration.zero;

  /// Looks at [state]'s barrages and battles at real time [now]: adds the
  /// men killed since the last tick, shows each target's sum once [every]
  /// has gone by since its last, and drops the numbers that are done.
  void tick(GameState state, GameMap map, Duration now) {
    _now = now;
    final seen = <String, int>{};
    final spots = <String, _Spot>{};

    /// Count [source] (one barrage, one battle side) at [lost] dead, for
    /// [target], shown at [spot].
    void count(String source, String target, int lost, _Spot spot) {
      spots[target] = spot;
      final killed = lost - (_seen[source] ?? 0);
      if (killed > 0) _pending[target] = (_pending[target] ?? 0) + killed;
      seen[source] = lost;
    }

    // Guns at range: red on white, at the target. A new barrage (another
    // target, or fired anew) counts from its own start.
    for (final b in state.barrages) {
      final target = b.targetArmyId ?? 'city ${b.provinceId}';
      final at = _barrageSpot(state, map, b);
      if (at == null) continue; // its army is gone
      count('barrage ${b.armyId} $target ${b.startedAt}', target, b.lost, (
        at: at,
        halo: null,
        dx: 0,
      ));
    }
    // Battles: each side's dead, white on its colour, side by side.
    for (final battle in state.battles) {
      final at = battleSpot(battle, map);
      final sides = battleSides(state, battle);
      for (final (i, side) in sides.indexed) {
        final key = 'battle ${battle.number} ${side.playerId}';
        count(key, key, side.lost, (
          at: at,
          halo: colorOf(state, side.playerId),
          dx: i - (sides.length - 1) / 2,
        ));
      }
    }
    _seen
      ..clear()
      ..addAll(seen);

    var changed = false;
    for (final target in _pending.keys.toList()) {
      final last = _lastShown[target];
      if (last != null && now - last < every) continue;
      final spot = spots[target];
      if (spot != null) {
        _floats.add(_Float(spot, _pending[target]!, now));
        _lastShown[target] = now;
        changed = true;
      }
      _pending.remove(target); // shown, or its target gone: forget it
    }
    final before = _floats.length;
    _floats.removeWhere((f) => now - f.born >= lifetime);
    if (changed || _floats.isNotEmpty || _floats.length != before) {
      notifyListeners(); // the numbers moved
    }
  }

  /// The numbers in the air: where (on the map), how many men, the colour
  /// of their halo (null: white, with red text: guns at range), how far
  /// from the spot sideways (in numbers' widths: −0.5 and 0.5 for a
  /// battle's two sides), and how far along (0: just shown, 1: gone).
  List<({Point at, int men, Color? halo, double dx, double t})> get visible => [
    for (final f in _floats)
      (
        at: f.spot.at,
        men: f.men,
        halo: f.spot.halo,
        dx: f.spot.dx,
        t: ((_now - f.born).inMicroseconds / lifetime.inMicroseconds).clamp(
          0.0,
          1.0,
        ),
      ),
  ];

  /// Where [b]'s target is: the army fired at, or the city whose garrison
  /// is; null if the army is gone.
  static Point? _barrageSpot(GameState state, GameMap map, Barrage b) {
    final id = b.targetArmyId;
    if (id == null) return map.province(b.provinceId).city;
    final army = state.armies.where((a) => a.id == id).firstOrNull;
    return army == null ? null : positionOf(army, map);
  }
}

/// Where a target's numbers rise: the point, the halo's colour (null:
/// white) and the sideways shift.
typedef _Spot = ({Point at, Color? halo, double dx});

/// One number in the air.
class _Float {
  _Float(this.spot, this.men, this.born);

  final _Spot spot;
  final int men;
  final Duration born;
}
