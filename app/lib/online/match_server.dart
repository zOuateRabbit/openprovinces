import 'package:engine/engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A match as the server last wrote it: its state, and when (real time) its
/// last tick was; null if it hasn't had one yet.
typedef MatchSnapshot = ({GameState state, DateTime? updatedAt});

/// What became of an order we sent: pending, applied (at [storyTime]) or
/// rejected (for [reason]).
typedef OrderStatus = ({String status, DateTime? storyTime, String? reason});

/// A match the signed-in player plays in, or could: [playerId] is their
/// nation (or the free one). With
/// what its card shows: the [nations] (id to name, in the match's order)
/// and who has each province ([owners]; null: nobody).
typedef MyMatch = ({
  String id,
  String mapId,
  String playerId,
  String status,
  DateTime storyTime,
  Map<String, String> nations,
  Map<String, String?> owners,
});

/// The match in a `match_players` [row] with its match (see [myMatchColumns]).
MyMatch? myMatchFromRow(Map<String, dynamic> row) {
  final m = row['matches'];
  if (m is! Map<String, dynamic>) return null;
  return _match(m, row['player_id'] as String);
}

/// The matches to join in a [row] of `open_matches()`: one per free nation.
List<MyMatch> openMatchesFromRow(Map<String, dynamic> row) => [
  for (final nation in row['free'] as List<dynamic>)
    _match(row, nation as String),
];

MyMatch _match(Map<String, dynamic> m, String playerId) {
  final provinces = m['provinces'] as Map<String, dynamic>;
  return (
    id: m['id'] as String,
    mapId: m['map_id'] as String,
    playerId: playerId,
    status: m['status'] as String,
    storyTime: DateTime.parse(m['story_time'] as String),
    nations: {
      for (final p in m['players'] as List<dynamic>)
        (p as Map<String, dynamic>)['id'] as String: p['name'] as String,
    },
    owners: {
      for (final MapEntry(:key, :value) in provinces.entries)
        key: (value as Map<String, dynamic>)['ownerId'] as String?,
    },
  );
}

/// What to ask for: of the state, only its players and provinces.
const myMatchColumns =
    'player_id, matches(id, map_id, status, story_time, '
    'players:state->players, provinces:state->provinces)';

/// The online game's server, as the app sees it: the matches' and orders'
/// tables. An interface, so the online backend can be tested without one.
abstract class MatchServer {
  /// The matches we play in, the most advanced first.
  Future<List<MyMatch>> myMatches();

  /// The free nations we could take, in running matches we aren't in.
  Future<List<MyMatch>> openMatches();

  /// Takes the nation [playerId] in match [matchId]; throws if it isn't
  /// free any more.
  Future<void> join(String matchId, String playerId);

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
    final rows = await _table('match_players').select(myMatchColumns);
    final matches = [for (final row in rows) ?myMatchFromRow(row)];
    return matches..sort((a, b) => b.storyTime.compareTo(a.storyTime));
  }

  @override
  Future<List<MyMatch>> openMatches() async {
    final rows = await client
        .schema('openprovinces')
        .rpc<List<dynamic>>('open_matches');
    return [
      for (final row in rows)
        ...openMatchesFromRow(row as Map<String, dynamic>),
    ];
  }

  @override
  Future<void> join(String matchId, String playerId) => client
      .schema('openprovinces')
      .rpc<void>(
        'join_match',
        params: {'wanted_match': matchId, 'nation': playerId},
      );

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
