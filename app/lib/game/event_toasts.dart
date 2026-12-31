import 'dart:async';

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/player_colors.dart';
import 'events_list.dart';
import 'game_controller.dart';

/// Whether [e] is worth a toast for [playerId]: what happens to them or
/// their armies, not every battle day.
bool toastWorthy(GameEvent e, String playerId) => switch (e) {
  BattleStarted(:final playerIds) => playerIds.contains(playerId),
  BattleDay() => false, // one a day per battle: too many
  BattleEnded(:final winnerId, :final losses) =>
    winnerId == playerId || losses.containsKey(playerId),
  // Shelling: only when someone starts shelling us.
  ShellingStarted(:final targetOwnerId) => targetOwnerId == playerId,
  ShellingEnded() => false,
  ProvinceCaptured(:final ownerId, :final previousOwnerId) =>
    ownerId == playerId || previousOwnerId == playerId,
  ProvinceRebelled(:final fromOwnerId, :final toOwnerId) =>
    fromOwnerId == playerId || toOwnerId == playerId,
  BuildingFinished(:final ownerId) ||
  RailwayFinished(:final ownerId) ||
  RailwayCut(:final ownerId) ||
  GunTargetReached(:final ownerId) => ownerId == playerId,
  // Our buildings stopping, or working again.
  BuildingsStopped(playerId: final id) ||
  BuildingsRestarted(playerId: final id) => id == playerId,
  // Everyone's business.
  NationDefeated() || VictoryNear() || VictoryPrevented() || MatchWon() => true,
  // An army's end: ours, or one that fought us (two players for now).
  ArmyBroke() || ArmySurrendered() || ArmyDestroyed() => true,
  // A forced march ending: only our own armies'.
  ArmyExhausted(:final ownerId) => ownerId == playerId,
};

/// The player's new events, as small cards at the top of the map: each
/// fades in, stays [shownFor], then fades out. Clicking one selects its
/// city (and the map looks at it). At most [maxShown] at once.
class EventToasts extends StatefulWidget {
  const EventToasts({super.key, required this.game});

  final GameController game;

  static const shownFor = Duration(seconds: 5);
  static const fade = Duration(milliseconds: 300);
  static const maxShown = 3;

  @override
  State<EventToasts> createState() => _EventToastsState();
}

class _EventToastsState extends State<EventToasts> {
  GameController get game => widget.game;

  /// How many of the match's events were already looked at.
  late int _seen;

  /// The toasts on screen, oldest first.
  final _toasts = <_Toast>[];

  @override
  void initState() {
    super.initState();
    _seen = game.state.events.length; // the past is not news
    game.addListener(_onGame);
  }

  @override
  void didUpdateWidget(EventToasts old) {
    super.didUpdateWidget(old);
    if (old.game != game) {
      old.game.removeListener(_onGame);
      game.addListener(_onGame);
    }
  }

  @override
  void dispose() {
    game.removeListener(_onGame);
    for (final t in _toasts) {
      t.timer?.cancel();
    }
    super.dispose();
  }

  void _onGame() {
    final events = game.state.events;
    if (events.length == _seen) return;
    final fresh = [
      for (final e in events.skip(_seen))
        if (toastWorthy(e, game.playerId)) e,
    ];
    _seen = events.length;
    if (fresh.isEmpty) return;
    setState(() {
      for (final e in fresh) {
        final toast = _Toast(e);
        toast.timer = Timer(EventToasts.shownFor, () => _leave(toast));
        _toasts.add(toast);
      }
      // Too many: the oldest go at once.
      while (_toasts.length > EventToasts.maxShown) {
        _toasts.removeAt(0).timer?.cancel();
      }
    });
  }

  /// Fades [toast] out, then removes it.
  void _leave(_Toast toast) {
    if (!mounted) return;
    setState(() => toast.leaving = true);
    toast.timer = Timer(EventToasts.fade, () {
      if (mounted) setState(() => _toasts.remove(toast));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final t in _toasts)
          Padding(
            key: ObjectKey(t),
            padding: const EdgeInsets.only(bottom: 6),
            child: AnimatedOpacity(
              opacity: t.leaving ? 0 : 1,
              duration: EventToasts.fade,
              // Fades and slides in from a bit above when it appears.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: EventToasts.fade,
                curve: Curves.easeOut,
                builder: (context, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(
                    offset: Offset(0, -12 * (1 - v)),
                    child: child,
                  ),
                ),
                child: _card(theme, t.event),
              ),
            ),
          ),
      ],
    );
  }

  Widget _card(ThemeData theme, GameEvent e) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 420),
    child: Card(
      elevation: 3,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => game.selectProvince(game.map.province(e.provinceId)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.circle,
                size: 10,
                color: colorOf(game.state, actorOf(e)),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(eventText(game.state, game.map, e))),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One toast: its event, whether it is fading out, and its next timer.
class _Toast {
  _Toast(this.event);

  final GameEvent event;
  bool leaving = false;
  Timer? timer;
}
