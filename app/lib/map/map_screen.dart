import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'map_loader.dart';
import 'map_view.dart';

/// The game screen: for now, loads the test map, starts a test game on it
/// and draws it.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Started once, when the screen is created, not on every rebuild: loads
  // the map, then sets up the test game on it.
  late final Future<(GameMap, GameState)> _game = _startTestGame();

  Future<(GameMap, GameState)> _startTestGame() async {
    final map = await loadMap('test_map');
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
      ],
      start: DateTime.utc(1914, 6, 1), // placeholder until eras
      extraOwners: {'B': 'p1', 'D': 'p2'},
    );
    return (map, state);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(GameMap, GameState)>(
      future: _game,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final (map, state) = snapshot.data!; // a record, unpacked in one line
        return MapView(map: map, state: state);
      },
    );
  }
}
