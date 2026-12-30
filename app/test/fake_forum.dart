import 'package:openprovinces/forum/forum.dart';
import 'package:openprovinces/online/account.dart';
import 'package:openprovinces/online/match_server.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A forum in memory, for the tests. Its clock doesn't matter: all is new.
class FakeForum implements Forum {
  String? myName;
  final _topics = <({int id, ForumCategory category, String title})>[];
  final _posts = <int, List<ForumPost>>{}; // by topic
  int _nextId = 1;

  /// Thrown at every call, if set.
  Object? problem;

  /// Refuses the next thing written, saying this.
  String? refusal;

  void _check() {
    if (problem case final p?) throw p;
  }

  void _checkWrite() {
    _check();
    if (refusal case final words?) {
      refusal = null;
      throw PostgrestException(message: words, code: 'P0001');
    }
  }

  ForumPost _post(String author, String body, {required bool mine}) => (
    id: _nextId++,
    author: author,
    mine: mine,
    body: body,
    createdAt: DateTime.now(),
    deleted: false,
  );

  /// A topic by someone else, with [posts].
  int add(ForumCategory category, String title, List<String> posts) {
    final id = _nextId++;
    _topics.insert(0, (id: id, category: category, title: title));
    _posts[id] = [for (final p in posts) _post('Bob', p, mine: false)];
    return id;
  }

  @override
  Future<String?> name() async {
    _check();
    return myName;
  }

  @override
  Future<void> chooseName(String name) async {
    _checkWrite();
    myName = name;
  }

  @override
  Future<List<ForumTopic>> topics(
    ForumCategory? category, {
    int skip = 0,
  }) async {
    _check();
    return [
      for (final t in _topics)
        if (category == null || t.category == category)
          (
            id: t.id,
            category: t.category,
            title: t.title,
            author: _posts[t.id]!.first.author,
            pinned: false,
            locked: false,
            lastPostAt: _posts[t.id]!.last.createdAt,
            posts: _posts[t.id]!.where((p) => !p.deleted).length,
          ),
    ].skip(skip).take(forumPage).toList();
  }

  @override
  Future<List<ForumPost>> posts(int topicId, {int skip = 0}) async {
    _check();
    return _posts[topicId]!.skip(skip).take(forumPage).toList();
  }

  @override
  Future<int> start(ForumCategory category, String title, String body) async {
    _checkWrite();
    final id = add(category, title, const []);
    _posts[id]!.add(_post(myName!, body, mine: true));
    return id;
  }

  @override
  Future<void> reply(int topicId, String body) async {
    _checkWrite();
    _posts[topicId]!.add(_post(myName!, body, mine: true));
  }

  @override
  Future<void> delete(int postId) async {
    _checkWrite();
    for (final posts in _posts.values) {
      final i = posts.indexWhere((p) => p.id == postId);
      if (i < 0) continue;
      final p = posts[i];
      posts[i] = (
        id: p.id,
        author: p.author,
        mine: p.mine,
        body: '',
        createdAt: p.createdAt,
        deleted: true,
      );
    }
  }
}

/// An account that only has a forum (no matches).
class ForumAccount implements OnlineAccount {
  ForumAccount({this.email});

  @override
  String? email;
  @override
  final FakeForum forum = FakeForum();
  @override
  MatchServer get server => throw UnimplementedError();

  @override
  Future<void> signIn(String email, String password) async =>
      this.email = email;
  @override
  Future<void> signUp(String email, String password, String code) async =>
      this.email = email;
  @override
  Future<void> signOut() async => email = null;
}
