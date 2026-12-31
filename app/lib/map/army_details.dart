import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart' show formatStoryTime;
import 'details.dart';
import 'player_colors.dart';
import 'unit_icons.dart';

/// The top of an army's details: its name and owner, then an icon and a
/// figure for its men, its guns and its morale, and where it is or goes.
///
/// ```
/// 1st Army                 ● Westmark
/// [soldier] 31,000   [gun] 28 → 50
/// [medal]   100
/// [arrow]   To the Westmark–Midvale road
///           in 36:48 · 24 June 1914, 07:08
/// ```
class ArmyDetails extends StatelessWidget {
  const ArmyDetails({
    super.key,
    required this.map,
    required this.state,
    required this.army,
    required this.speed,
  });

  final GameMap map;
  final GameState state;
  final Army army;

  /// How fast the match runs (1: a story day an hour), for the real time
  /// left on its way.
  final double speed;

  @override
  Widget build(BuildContext context) {
    final owner = playerName(state, army.ownerId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                army.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Tooltip(
                message: 'Owner: $owner',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: colorOf(state, army.ownerId),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(owner, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 20, runSpacing: 4, children: [_men(), ?_guns()]),
        const SizedBox(height: 4),
        _Fact(
          icon: const Icon(Icons.military_tech, size: _iconSize),
          text:
              '${army.morale.round()}${army.forcedMarch ? ', forced march' : ''}',
          tooltip: 'Morale',
        ),
        const SizedBox(height: 4),
        _place(),
      ],
    );
  }

  /// "31,000", or "9,612 → 10,000" while short of its troop target.
  Widget _men() {
    final men = troopCount(army.units);
    final target = army.targetMen;
    final short = target != null && men < target;
    return _Fact(
      icon: const UnitIconView(UnitIcon.infantry, size: _iconSize),
      text: formatMenExact(men),
      target: short ? formatMenExact(target) : null,
      tooltip: short
          ? 'Infantry: refills to ${formatMenExact(target)} in its own cities'
          : 'Infantry',
    );
  }

  /// "28", or "28 → 50" while its guns differ from its gun target; null
  /// without guns, had or wanted.
  Widget? _guns() {
    final guns = army.guns;
    final target = army.targetGuns ?? guns;
    if (guns == 0 && target == 0) return null;
    return _Fact(
      icon: const UnitIconView(UnitIcon.gun, size: _iconSize),
      text: '$guns',
      target: guns == target ? null : '$target',
      tooltip: switch (target - guns) {
        0 => 'Guns',
        > 0 => 'Guns: resupplies to $target in its own cities',
        _ => 'Guns: leaves some in its next own city, down to $target',
      },
    );
  }

  /// Where it goes, and when it gets there; or where it is.
  Widget _place() {
    if (!army.moving) {
      return _Fact(
        icon: const Icon(Icons.place_outlined, size: _iconSize),
        text: armyStatus(state, map, army),
        tooltip: 'Where it is',
      );
    }
    final left = Duration(
      microseconds:
          (plannedDaysToArrive(army, state, map) * Duration.microsecondsPerDay)
              .round(),
    );
    return _Fact(
      icon: Icon(
        army.train == null ? Icons.arrow_forward : Icons.train,
        size: _iconSize,
      ),
      text:
          'To ${destinationName(army, map)}${_stopsNote(army)}'
          '${_trainNote(army)}',
      more:
          'in ${formatCountdown(realTime(left, speed))} · '
          '${formatStoryTime(state.gameTime.add(left))}',
      tooltip: 'On its way: real time left, then the date it arrives',
    );
  }

  /// ", boarding a train", ", by train", or "" on foot.
  static String _trainNote(Army a) => switch (a.train) {
    null => '',
    > 0 => ', boarding a train',
    _ => ', by train',
  };

  /// " via 2 stops": the stops before its last one (the end of its current
  /// route among them); "" with none.
  static String _stopsNote(Army a) => switch (a.waypoints.length) {
    0 => '',
    1 => ' via 1 stop',
    final n => ' via $n stops',
  };
}

const _iconSize = 22.0;

/// An icon, then [text], an arrow to its [target] if it has one, and [more]
/// on a line below.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.text,
    required this.tooltip,
    this.target,
    this.more,
  });

  final Widget icon;
  final String text;
  final String tooltip;
  final String? target;
  final String? more;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: more == null
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        icon,
        const SizedBox(width: 6),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (target case final target?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(text),
                    // An icon, not a "→": the app's font has none, and a
                    // browser would fetch one from Google.
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 3),
                      child: Icon(Icons.arrow_right_alt, size: 16),
                    ),
                    Text(target),
                  ],
                )
              else
                Text(text),
              if (more case final more?)
                Text(
                  more,
                  // Digits of one width: the countdown doesn't wobble.
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The real time that [story] time takes at [speed]: at 1, a story day
/// lasts an hour.
Duration realTime(Duration story, double speed) =>
    Duration(microseconds: (story.inMicroseconds / (24 * speed)).round());

/// Real time left: "0:09", "36:48", "1:12:05", and from a day on
/// "2 d 4 h". Rounded up to the second, so it reaches 0:00 only at the end.
String formatCountdown(Duration left) {
  final seconds = (left.inMicroseconds / Duration.microsecondsPerSecond).ceil();
  final d = Duration(seconds: seconds < 0 ? 0 : seconds);
  if (d.inDays > 0) return '${d.inDays} d ${d.inHours % 24} h';
  String two(int n) => n.toString().padLeft(2, '0');
  final minutes = d.inMinutes % 60;
  final secs = two(d.inSeconds % 60);
  return d.inHours > 0
      ? '${d.inHours}:${two(minutes)}:$secs'
      : '$minutes:$secs';
}
