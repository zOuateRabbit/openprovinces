import 'package:supabase_flutter/supabase_flutter.dart';

/// What a topic is about.
enum ForumCategory {
  help('Help'),
  ideas('Ideas'),
  bugs('Bugs'),
  talk('Talk');

  const ForumCategory(this.label);

  final String label;
}

/// A topic in the list. [author]: null if their account is gone.
typedef ForumTopic = ({
  int id,
  ForumCategory category,
  String title,
  String? author,
  bool pinned,
  bool locked,
  DateTime lastPostAt,
  int posts,
});

/// A post in a topic; a [deleted] one has no words left.
typedef ForumPost = ({
  int id,
  String? author,
  bool mine,
  String body,
  DateTime createdAt,
  bool deleted,
});

/// How many topics, or posts, come at a time.
const forumPage = 50;

/// The players' forum: anyone reads its topics and posts; the rest is for
/// the signed-in player. An interface, so its pages can be tested without a
/// server.
abstract class Forum {
  /// The name we write under; null if we haven't chosen one yet.
  Future<String?> name();

  /// Chooses it (once); throws if it is taken or not allowed.
  Future<void> chooseName(String name);

  /// The topics (of [category], or all), the last written in first, after
  /// the first [skip] ones: [forumPage] at most.
  Future<List<ForumTopic>> topics(ForumCategory? category, {int skip = 0});

  /// The posts of [topicId], the oldest first, after the first [skip] ones.
  Future<List<ForumPost>> posts(int topicId, {int skip = 0});

  /// Starts a topic with its first post; returns its id.
  Future<int> start(ForumCategory category, String title, String body);

  Future<void> reply(int topicId, String body);

  /// Takes back one of our own posts.
  Future<void> delete(int postId);
}

/// The [Forum] in a Supabase: the forum's functions of the `openprovinces`
/// schema (see supabase/migrations/..._forum.sql).
class SupabaseForum implements Forum {
  SupabaseForum(this.client);

  final SupabaseClient client;

  Future<T> _call<T>(String function, [Map<String, dynamic>? params]) => client
      .schema('openprovinces')
      .rpc<dynamic>(function, params: params)
      .then((answer) => answer as T);

  @override
  Future<String?> name() => _call('forum_name');

  @override
  Future<void> chooseName(String name) =>
      _call('forum_choose_name', {'wanted': name});

  @override
  Future<List<ForumTopic>> topics(
    ForumCategory? category, {
    int skip = 0,
  }) async {
    final rows = await _call<List<dynamic>>('forum_topics', {
      'only_category': category?.name,
      'skip': skip,
    });
    return [for (final row in rows) forumTopicFromRow(row as Map)];
  }

  @override
  Future<List<ForumPost>> posts(int topicId, {int skip = 0}) async {
    final rows = await _call<List<dynamic>>('forum_posts', {
      'topic': topicId,
      'skip': skip,
    });
    return [for (final row in rows) forumPostFromRow(row as Map)];
  }

  @override
  Future<int> start(ForumCategory category, String title, String body) => _call(
    'forum_new_topic',
    {'in_category': category.name, 'new_title': title, 'first_post': body},
  );

  @override
  Future<void> reply(int topicId, String body) =>
      _call('forum_reply', {'topic': topicId, 'reply': body});

  @override
  Future<void> delete(int postId) =>
      _call('forum_delete_post', {'post': postId});
}

ForumTopic forumTopicFromRow(Map<dynamic, dynamic> row) => (
  id: row['id'] as int,
  // One added on the server since this version: with the general ones.
  category:
      ForumCategory.values.asNameMap()[row['category']] ?? ForumCategory.talk,
  title: row['title'] as String,
  author: row['author'] as String?,
  pinned: row['pinned'] as bool,
  locked: row['locked'] as bool,
  lastPostAt: DateTime.parse(row['last_post_at'] as String),
  posts: row['posts'] as int,
);

ForumPost forumPostFromRow(Map<dynamic, dynamic> row) => (
  id: row['id'] as int,
  author: row['author'] as String?,
  mine: row['mine'] as bool,
  body: row['body'] as String,
  createdAt: DateTime.parse(row['created_at'] as String),
  deleted: row['deleted'] as bool,
);

/// [problem] in words for the player.
String explainForumProblem(Object problem) => switch (problem) {
  // The server doesn't have the forum's functions (yet).
  PostgrestException(code: 'PGRST202') => "The forum isn't open yet.",
  // Raised by those functions, for the player to read.
  PostgrestException(code: 'P0001', :final message) => message,
  PostgrestException() => 'The server refused it. Try again later.',
  _ => "Can't reach the server. Check your connection and try again.",
};

/// How long before [now] [then] was: "just now", "5 min ago", "3 h ago",
/// "2 d ago", then the date, "14/11/2026".
String formatAgo(DateTime then, DateTime now) {
  final ago = now.difference(then);
  if (ago.inMinutes < 1) return 'just now';
  if (ago.inHours < 1) return '${ago.inMinutes} min ago';
  if (ago.inDays < 1) return '${ago.inHours} h ago';
  if (ago.inDays < 30) return '${ago.inDays} d ago';
  final day = then.toLocal();
  return '${day.day}/${day.month}/${day.year}';
}
