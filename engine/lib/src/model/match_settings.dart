/// A real-time window, every day, when the match clock stops.
/// In UTC for now (proper time zones come with online matches).
class NightPause {
  final Duration start; // time of day, e.g. Duration(hours: 22) = 22:00 UTC
  final Duration end; // e.g. Duration(hours: 6) = 06:00 UTC

  const NightPause({required this.start, required this.end});
}

/// How a match can be won: the first condition reached ends it.
class VictoryRules {
  final bool allCapitals; // own every capital
  final int? provincePercent; // e.g. 60 = hold 60 % of the provinces
  final int? pointsPercent; // hold this share of the points (points.dart)
  final Duration? timeLimit; // real time; then the most points win

  const VictoryRules({
    this.allCapitals = true,
    this.provincePercent,
    this.pointsPercent,
    this.timeLimit,
  });
}

/// Everything the match creator chooses.
class MatchSettings {
  final double speed; // 1 = 1 story day per real hour
  final NightPause? nightPause;
  final VictoryRules victory;

  const MatchSettings({
    this.speed = 1,
    this.nightPause,
    this.victory = const VictoryRules(),
  });
}
