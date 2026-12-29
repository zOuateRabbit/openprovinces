import 'package:engine/engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A match as the server last wrote it: its state, and when (real time) its
/// last tick was; null if it hasn't had one yet.
typedef MatchSnapshot = ({GameState state, DateTime? updatedAt});

/// What became of an order we sent: pending, applied (at [storyTime]) or
/// rejected (for [reason]).
typedef OrderStatus = ({String status, DateTime? storyTime, String? reason});

/// A match the signed-in player plays in: [playerId] is their nation.
typedef MyMatch = ({
  String id,
  String mapId,
  String playerId,
  String status,
  DateTime storyTime,
});

/// The online game's server, as the app sees it: the matches' and orders'
/// tables. An interface, so the online backend can be tested without one.
abstract class MatchServer {
  /// The matches we play in, the most advanced first.
  Future<List<MyMatch>> myMatches();

  /// When match [matchId]'s last tick was (cheap: to poll).
  Future<DateTime?> updatedAt(String matchId);

  /// Match [matchId], whole.
  Future<MatchSnapshot> load(String matchId);

  /// Sends [order] as [playerId] in match [matchId]; returns its id.
  Future<int> send(String matchId, String playerId, Order order);

  /// What became of the orders [ids] (ours).
  Future<Map<int, OrderStatus>> statuses(List<int> ids);
}

/// The [MatchServer] in a Supabase: the `openprovinces` schema, through
/// its REST API, as the signed-in user (row-level security shows only
/// their matches and orders).
class SupabaseMatchServer implements MatchServer {
  SupabaseMatchServer(this.client);

  final SupabaseClient client;

  SupabaseQueryBuilder _table(String name) =>
      client.schema('openprovinces').from(name);

  @override
  Future<List<MyMatch>> myMatches() async {
    final rows = await _table('match_players')
        .select('player_id, matches(id, map_id, status, story_time)');
    final matches = [
      for (final row in rows)
        if (row['matches'] case final Map<String, dynamic> m)
          (
            id: m['id'] as String,
            mapId: m['map_id'] as String,
            playerId: row['player_id'] as String,
            status: m['status'] as String,
            storyTime: DateTime.parse(m['story_time'] as String),
          ),
    ];
    return matches..sort((a, b) => b.storyTime.compareTo(a.storyTime));
  }

  @override
  Future<DateTime?> updatedAt(String matchId) async {
    final row = await _table('matches')
        .select('updated_at')
        .eq('id', matchId)
        .single();
    return _time(row['updated_at']);
  }

  @override
  Future<MatchSnapshot> load(String matchId) async {
    final row = await _table('matches')
        .select('state, updated_at')
        .eq('id', matchId)
        .single();
    return (
      state: gameStateFromJson(row['state'] as Map<String, dynamic>),
      updatedAt: _time(row['updated_at']),
    );
  }

  @override
  Future<int> send(String matchId, String playerId, Order order) async {
    final row = await _table('orders')
        .insert({
          'match_id': matchId,
          'player_id': playerId,
          'body': order.toJson(),
        })
        .select('id')
        .single();
    return row['id'] as int;
  }

  @override
  Future<Map<int, OrderStatus>> statuses(List<int> ids) async {
    final rows = await _table('orders')
        .select('id, status, story_time, reason')
        .inFilter('id', ids);
    return {
      for (final row in rows)
        row['id'] as int: (
          status: row['status'] as String,
          storyTime: _time(row['story_time']),
          reason: row['reason'] as String?,
        ),
    };
  }

  static DateTime? _time(Object? text) =>
      text == null ? null : DateTime.parse(text as String).toUtc();
}
