import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../game/local_games.dart';
import '../game/open_game.dart';
import '../map/map_screen.dart';

/// Opens the game that [prepare] gives, and waits until the player leaves
/// it. If it can't be opened, a note says why.
Future<void> playGame(
  BuildContext context,
  LocalGames games,
  Future<OpenGame> Function(LocalGames games) prepare,
) async {
  void note(String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  try {
    final game = await prepare(games);
    if (!context.mounted) return game.backend.dispose();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MapScreen(open: game, games: games),
      ),
    );
  } on PostgrestException catch (e) {
    note(e.message); // the server's answer, e.g. a nation just taken
  } on Object catch (e) {
    note("Couldn't open the game: $e");
  }
}
