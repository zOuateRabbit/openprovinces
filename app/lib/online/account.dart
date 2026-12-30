import 'package:supabase_flutter/supabase_flutter.dart';

import '../forum/forum.dart';
import 'match_server.dart';
import 'online_config.dart';

/// The player's account online, signed in or not, and the server it plays
/// on. An interface, so the home screen can be tested without a server.
abstract class OnlineAccount {
  /// Who is signed in (their email); null if nobody.
  String? get email;

  /// Signs in; throws an [AuthException] if refused.
  Future<void> signIn(String email, String password);

  /// Creates an account with an [inviteCode], and signs in to it; throws an
  /// [AuthException] if refused.
  Future<void> signUp(String email, String password, String inviteCode);

  Future<void> signOut();

  MatchServer get server;

  Forum get forum;
}

/// The [OnlineAccount] of a Supabase (its session is kept between runs).
class SupabaseAccount implements OnlineAccount {
  SupabaseAccount(this.client)
    : server = SupabaseMatchServer(client),
      forum = SupabaseForum(client);

  final SupabaseClient client;

  @override
  final MatchServer server;

  @override
  final Forum forum;

  @override
  String? get email => switch (client.auth.currentUser) {
    null => null,
    final user => user.email ?? 'your account',
  };

  @override
  Future<void> signIn(String email, String password) =>
      client.auth.signInWithPassword(email: email, password: password);

  @override
  Future<void> signUp(String email, String password, String inviteCode) =>
      client.auth.signUp(
        email: email,
        password: password,
        data: {'invite_code': inviteCode}, // the database checks it
      );

  @override
  Future<void> signOut() => client.auth.signOut();
}

/// The account of this build's online game; null if it plays locally only.
OnlineAccount? standardAccount() => switch (onlineClient) {
  null => null,
  final client => SupabaseAccount(client),
};
