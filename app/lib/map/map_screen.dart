import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart';
import '../game/game_controller.dart';
import '../game/resource_bar.dart';
import '../game/side_panel.dart';
import 'map_loader.dart';
import 'map_view.dart';

/// The game screen: for now, loads the test map, starts a test game on it
/// and runs it.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen>
    with SingleTickerProviderStateMixin {
  // SingleTickerProviderStateMixin gives `this` as the controller's vsync.
  GameController? _game; // null while loading
  Object? _error;

  @override
  void initState() {
    super.initState();
    _startTestGame().then(
      (game) {
        if (mounted) setState(() => _game = game);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = e);
      },
    );
  }

  Future<GameController> _startTestGame() async {
    final map = await loadMap('test_map');
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
      ],
      start: DateTime.utc(1914, 6, 1), // placeholder until eras
      extraOwners: {'B': 'p1', 'D': 'p2'},
    );

    return GameController(
      map: map,
      playerId: 'p1', // you play Westmark
      state: state,
      vsync: this,
    );
  }

  @override
  void dispose() {
    _game?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenProvinces'),
        actions: [if (game != null) ClockBar(game: game)],
      ),
      body: switch ((game, _error)) {
        (_, final Object e) => Center(child: Text('Error: $e')),
        (null, _) => const Center(child: CircularProgressIndicator()),
        (final GameController g, _) => Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  // The map takes the rest, and moves on every frame.
                  Expanded(
                    child: ListenableBuilder(
                      listenable: Listenable.merge([g, g.frame]),
                      builder: (context, _) => MapView(game: g),
                    ),
                  ),
                  // The rest: at once on actions, else once a second.
                  ListenableBuilder(
                    listenable: g,
                    builder: (context, _) => SidePanel(game: g),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListenableBuilder(
              listenable: g,
              builder: (context, _) => ResourceBar(game: g), // the stocks
            ),
          ],
        ),
      },
    );
  }
}
