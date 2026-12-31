import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'match_file.dart';
import 'tick.dart';

/// The environment variable holding the database's URL, e.g.
/// `postgresql://openprovinces_server:PASSWORD@db:5432/postgres?sslmode=disable`.
const databaseUrlVariable = 'OPENPROVINCES_DATABASE_URL';

/// Ticks every running match of the `openprovinces.matches` table at real
/// time [now], with its pending orders of `openprovinces.orders` arrived
/// by then (see [tickWithOrders]; each marked applied or rejected), their
/// maps from [mapNamed]. Each match in its own transaction, its row
/// locked: one another tick is still working on is skipped (it will be
/// ticked next time, by the real time since), and one that fails leaves
/// the others ticking, its orders still pending.
Future<List<TickResult>> tickDatabase(
  Connection db,
  GameMap Function(String name) mapNamed,
  DateTime now,
) async {
  final ids = await db.execute(
    "select id::text from openprovinces.matches where status = 'running' "
    'order by id',
  );
  final results = <TickResult>[];
  for (final row in ids) {
    final id = row[0] as String;
    try {
      final result = await db.runTx((tx) async {
        final rows = await tx.execute(
          Sql.named(
            'select map_id, updated_at, state from openprovinces.matches '
            "where id = @id and status = 'running' for update skip locked",
          ),
          parameters: {'id': TypedValue(Type.uuid, id)},
        );
        if (rows.isEmpty) return null; // another tick has it, or it ended
        final columns = rows.single.toColumnMap();
        final match = (
          map: columns['map_id'] as String,
          updatedAt: columns['updated_at'] as DateTime?,
          state: gameStateFromJson(columns['state'] as Map<String, dynamic>),
        );
        final orders = await tx.execute(
          Sql.named(
            'select id, player_id, body, received_at '
            'from openprovinces.orders '
            "where match_id = @id and status = 'pending' "
            'and received_at <= @now order by received_at, id',
          ),
          parameters: {
            'id': TypedValue(Type.uuid, id),
            'now': TypedValue(Type.timestampTz, now),
          },
        );
        final (match: ticked, :outcomes) = tickWithOrders(
          match,
          mapNamed(match.map),
          now,
          [
            for (final row in orders)
              (
                id: row[0] as int,
                playerId: row[1] as String,
                body: row[2] as Map<String, dynamic>,
                receivedAt: row[3] as DateTime,
              ),
          ],
        );
        for (final outcome in outcomes) {
          await tx.execute(
            Sql.named(
              'update openprovinces.orders set status = @status, '
              'story_time = @story, reason = @reason where id = @order',
            ),
            parameters: {
              'status': outcome.reason == null ? 'applied' : 'rejected',
              'story': TypedValue(Type.timestampTz, outcome.storyTime),
              'reason': TypedValue(Type.text, outcome.reason),
              'order': TypedValue(Type.bigInteger, outcome.id),
            },
          );
        }
        await tx.execute(
          Sql.named(
            'update openprovinces.matches set state = @state, '
            'format_version = @format, story_time = @story, '
            'updated_at = @updated, status = @status where id = @id',
          ),
          parameters: {
            ..._columns(ticked),
            // Won: this was its last tick.
            'status': ticked.state.victory == null ? 'running' : 'finished',
            'id': TypedValue(Type.uuid, id),
          },
        );
        return (
          name: id,
          from: match.state.gameTime,
          to: ticked.state.gameTime,
          applied: outcomes.where((o) => o.reason == null).length,
          rejected: outcomes.where((o) => o.reason != null).length,
          error: null,
        );
      });
      if (result != null) results.add(result);
    } catch (e) {
      results.add((
        name: id,
        from: null,
        to: null,
        applied: 0,
        rejected: 0,
        error: e,
      ));
    }
  }
  return results;
}

/// Puts [match] into the `openprovinces.matches` table, running, and
/// returns its new id. An app save (never ticked) starts at its first tick.
Future<String> importMatch(Connection db, ServerMatch match) async {
  final rows = await db.execute(
    Sql.named(
      'insert into openprovinces.matches '
      '(map_id, state, format_version, story_time, updated_at) '
      'values (@map, @state, @format, @story, @updated) returning id::text',
    ),
    parameters: {..._columns(match), 'map': match.map},
  );
  return rows.single[0] as String;
}

/// Puts [order], given by [playerId] in match [matchId], into the
/// `openprovinces.orders` table, pending (the next tick applies it), and
/// returns its id. Throws a StateError if there is no such running match,
/// or no such player in it.
Future<int> giveOrder(
  Connection db,
  String matchId,
  String playerId,
  Order order,
) async {
  await _checkPlayer(db, matchId, playerId);
  final rows = await db.execute(
    Sql.named(
      'insert into openprovinces.orders (match_id, player_id, body) '
      'values (@match, @player, @body) returning id',
    ),
    parameters: {
      'match': TypedValue(Type.uuid, matchId),
      'player': TypedValue(Type.text, playerId),
      'body': TypedValue(Type.jsonb, order.toJson()),
    },
  );
  return rows.single[0] as int;
}

/// Puts the account [userId] in match [matchId] as its nation [playerId]
/// (`openprovinces.match_players`; an account already in it changes
/// nation). Throws a StateError if there is no such running match, no such
/// player in it, or another account plays that nation.
Future<void> joinMatch(
  Connection db,
  String matchId,
  String playerId,
  String userId,
) async {
  await _checkPlayer(db, matchId, playerId);
  final taken = await db.execute(
    Sql.named(
      'select user_id::text from openprovinces.match_players '
      'where match_id = @match and player_id = @player',
    ),
    parameters: {
      'match': TypedValue(Type.uuid, matchId),
      'player': TypedValue(Type.text, playerId),
    },
  );
  if (taken.isNotEmpty && taken.single[0] != userId) {
    throw StateError('Another account plays $playerId in match $matchId');
  }
  await db.execute(
    Sql.named(
      'insert into openprovinces.match_players (match_id, user_id, player_id) '
      'values (@match, @user, @player) '
      'on conflict (match_id, user_id) do update set player_id = @player',
    ),
    parameters: {
      'match': TypedValue(Type.uuid, matchId),
      'user': TypedValue(Type.uuid, userId),
      'player': TypedValue(Type.text, playerId),
    },
  );
}

/// Throws a StateError if [matchId] isn't a running match, or [playerId]
/// isn't one of its players (they are listed).
Future<void> _checkPlayer(
  Connection db,
  String matchId,
  String playerId,
) async {
  final matches = await db.execute(
    Sql.named(
      'select state from openprovinces.matches '
      "where id = @id and status = 'running'",
    ),
    parameters: {'id': TypedValue(Type.uuid, matchId)},
  );
  if (matches.isEmpty) throw StateError('No running match $matchId');
  final state = gameStateFromJson(matches.single[0] as Map<String, dynamic>);
  if (!state.players.any((p) => p.id == playerId)) {
    throw StateError(
      'No player $playerId in match $matchId '
      '(${state.players.map((p) => p.id).join(', ')})',
    );
  }
}

/// The columns a match's row copies from it, as query parameters.
Map<String, Object?> _columns(ServerMatch match) => {
  'state': TypedValue(Type.jsonb, gameStateToJson(match.state)),
  'format': saveFormatVersion,
  'story': TypedValue(Type.timestampTz, match.state.gameTime),
  'updated': TypedValue(Type.timestampTz, match.updatedAt),
};
