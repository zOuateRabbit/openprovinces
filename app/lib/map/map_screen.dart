import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import 'map_loader.dart';
import 'map_view.dart';

/// The game screen: for now, loads the test map and draws it.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  // Started once, when the screen is created, not on every rebuild.
  late final Future<GameMap> _map = loadMap('test_map');

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<GameMap>(
      future: _map,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return MapView(map: snapshot.data!);
      },
    );
  }
}
