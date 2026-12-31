import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart' show formatStoryTime;
import '../game/load_dialog.dart' show formatSavedAt;
import '../game/local_games.dart';
import '../map/player_colors.dart';
import '../online/match_server.dart';
import 'mini_map.dart';

/// A game on the home screen: its map in its nations' colours, who we
/// play, the story date, a [note] (its status, or when it was played) and
/// a button to open it.
class GameCard extends StatelessWidget {
  const GameCard({
    super.key,
    required this.map,
    required this.nations,
    required this.owners,
    required this.playerId,
    required this.storyTime,
    required this.note,
    required this.action,
    required this.onOpen,
    this.onDelete,
  });

  /// A game on this device, where it was left.
  GameCard.local(
    LocalGame local, {
    super.key,
    required this.map,
    required this.onOpen,
    required this.onDelete,
  }) : nations = {for (final p in local.game.state.players) p.id: p.name},
       owners = {
         for (final MapEntry(:key, :value)
             in local.game.state.provinces.entries)
           key: value.ownerId,
       },
       playerId = local.game.playerId,
       storyTime = local.game.state.gameTime,
       note =
           '${local.game.state.victory == null ? 'Played' : 'Finished'} '
           '${formatSavedAt(local.savedAt)}',
       action = local.game.state.victory == null ? 'Continue' : 'Look';

  /// A match online; it opens once it has started, also to look at it when
  /// it is over.
  GameCard.online(
    MyMatch match, {
    super.key,
    required this.map,
    required VoidCallback? onOpen,
  }) : nations = match.nations,
       owners = match.owners,
       playerId = match.playerId,
       storyTime = match.storyTime,
       note = switch (match.status) {
         'waiting' => 'Waiting for players',
         'running' => 'Running',
         'finished' => 'Finished',
         final other => other,
       },
       action = match.status == 'finished' ? 'Look' : 'Open',
       onDelete = null,
       onOpen = match.status == 'waiting' ? null : onOpen;

  /// A free nation in a match online, to join.
  GameCard.toJoin(
    MyMatch match, {
    super.key,
    required this.map,
    required this.onOpen,
  }) : nations = match.nations,
       owners = match.owners,
       playerId = match.playerId,
       storyTime = match.storyTime,
       note = 'Free nation',
       action = 'Join',
       onDelete = null;

  final Future<GameMap> map;

  /// The nations' names by player id, in the match's order (which gives
  /// their colours).
  final Map<String, String> nations;

  /// Who has each province, by id (null: nobody).
  final Map<String, String?> owners;
  final String playerId;
  final DateTime storyTime;
  final String note;

  /// The button's label.
  final String action;

  /// Null: it can't be opened now.
  final VoidCallback? onOpen;

  /// Null: no Delete in the card's menu (which then doesn't show).
  final VoidCallback? onDelete;

  /// A card's width, in pixels: one fits a phone, several a window.
  static const width = 300.0;
  static const _mapHeight = 130.0;

  Color _color(String? player) =>
      playerColorAt(nations.keys.toList().indexOf(player ?? ''));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: FutureBuilder(
            future: map,
            builder: (context, snapshot) {
              final map = snapshot.data;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: _mapHeight,
                    color: theme.colorScheme.surfaceContainerLowest,
                    child: map == null
                        ? null
                        : MiniMap(
                            map: map,
                            cityColors: {
                              for (final p in map.provinces)
                                p.id: _color(owners[p.id]),
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.circle,
                              size: 12,
                              color: _color(playerId),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                nations[playerId] ?? playerId,
                                style: theme.textTheme.titleMedium,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (onDelete != null)
                              PopupMenuButton<void>(
                                icon: const Icon(Icons.more_vert),
                                tooltip: 'More',
                                itemBuilder: (context) => [
                                  PopupMenuItem(
                                    onTap: onDelete,
                                    child: const Text('Delete…'),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(formatStoryTime(storyTime)),
                        Text(
                          snapshot.hasError
                              ? "This version doesn't have its map"
                              : map?.name ?? '',
                          style: quiet,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(child: Text(note, style: quiet)),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: onOpen,
                              child: Text(action),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
