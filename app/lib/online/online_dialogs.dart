import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../game/clock_bar.dart' show formatStoryTime;
import 'match_server.dart';

/// Asks for an email and a password and signs in; true once signed in,
/// false if cancelled. A refusal shows in the dialog.
Future<bool> showSignInDialog(BuildContext context, SupabaseClient client) =>
    showDialog<bool>(
      context: context,
      builder: (context) => _SignIn(client: client),
    ).then((signedIn) => signedIn ?? false);

class _SignIn extends StatefulWidget {
  const _SignIn({required this.client});

  final SupabaseClient client;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _problem;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } on Object catch (e) {
      if (mounted) setState(() => _problem = "Can't reach the server: $e");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sign in to play online'),
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            autofocus: true,
          ),
          TextField(
            controller: _password,
            decoration: const InputDecoration(labelText: 'Password'),
            obscureText: true,
            onSubmitted: (_) => _busy ? null : _signIn(),
          ),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                problem,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _signIn,
        child: const Text('Sign in'),
      ),
    ],
  );
}

/// What the matches dialog chose: a match to open, or to sign out.
sealed class MatchChoice {}

class OpenMatch extends MatchChoice {
  OpenMatch(this.match);
  final MyMatch match;
}

class SignOut extends MatchChoice {}

/// Lists our matches ([email] signed in) to pick one; null if cancelled.
Future<MatchChoice?> showMatchesDialog(
  BuildContext context,
  MatchServer server, {
  required String email,
}) => showDialog<MatchChoice>(
  context: context,
  builder: (context) => AlertDialog(
    title: const Text('Online matches'),
    content: SizedBox(
      width: 380,
      child: FutureBuilder(
        future: server.myMatches(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text("Couldn't list them: ${snapshot.error}");
          }
          final matches = snapshot.data;
          if (matches == null) {
            return const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (matches.isEmpty) return Text('$email plays in no match yet.');
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final m in matches)
                ListTile(
                  leading: const Icon(Icons.public),
                  title: Text('${m.mapId} · ${formatStoryTime(m.storyTime)}'),
                  subtitle: Text('As ${m.playerId} · ${m.status}'),
                  enabled: m.status == 'running',
                  onTap: () => Navigator.of(context).pop(OpenMatch(m)),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(SignOut()),
        child: Text('Sign out ($email)'),
      ),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  ),
);
