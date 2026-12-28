import 'package:engine/engine.dart';
import 'package:flutter/services.dart' // not in material_ui
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../game/clock_bar.dart';
import '../game/event_toasts.dart';
import '../game/game_controller.dart';
import '../game/resource_bar.dart';
import '../game/side_panel.dart';
import '../settings.dart' show nextThemeMode, panelOpen, themeMode;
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
    HardwareKeyboard.instance.addHandler(_onKey);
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
      paused: true, // the player looks first, then presses play (Space)
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _game?.dispose();
    super.dispose();
  }

  /// How long the panel takes to slide open or shut.
  static const panelSlide = Duration(milliseconds: 250);

  /// Hides or shows the side panel (kept between runs: see settings).
  void _togglePanel() => setState(() => panelOpen.value = !panelOpen.value);

  /// The game's keys, wherever the keyboard focus is: Space pauses or
  /// plays, 1 to 4 pick a speed, S stops the selected army, Escape clears
  /// the selection, P hides or shows the panel. (Home, for the camera, is
  /// in MapView.)
  bool _onKey(KeyEvent e) {
    final game = _game;
    if (game == null || e is! KeyDownEvent) return false;
    final key = e.logicalKey;
    final speeds = {
      LogicalKeyboardKey.digit1: 0,
      LogicalKeyboardKey.digit2: 1,
      LogicalKeyboardKey.digit3: 2,
      LogicalKeyboardKey.digit4: 3,
    };
    if (key == LogicalKeyboardKey.space) {
      game.togglePause();
    } else if (speeds[key] case final i?) {
      game.speed = GameController.speeds[i];
    } else if (key == LogicalKeyboardKey.keyS) {
      game.stopSelected();
    } else if (key == LogicalKeyboardKey.escape) {
      game.clickOn(); // a click on nothing: clears the selection
    } else if (key == LogicalKeyboardKey.keyP) {
      _togglePanel();
    } else {
      return false; // not ours: let others have it
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenProvinces'),
        actions: [
          if (game != null) ClockBar(game: game),
          // Light, dark, or as the system is.
          ValueListenableBuilder(
            valueListenable: themeMode,
            builder: (context, mode, _) => IconButton(
              icon: Icon(switch (mode) {
                ThemeMode.system => Icons.brightness_auto,
                ThemeMode.light => Icons.light_mode,
                ThemeMode.dark => Icons.dark_mode,
              }),
              tooltip: switch (mode) {
                ThemeMode.system => 'Theme: as the system',
                ThemeMode.light => 'Theme: light',
                ThemeMode.dark => 'Theme: dark',
              },
              onPressed: () => themeMode.value = nextThemeMode(mode),
            ),
          ),
          const SizedBox(width: 8),
        ],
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
                    child: Stack(
                      children: [
                        ListenableBuilder(
                          listenable: Listenable.merge([g, g.frame]),
                          builder: (context, _) => MapView(game: g),
                        ),
                        // News, at the top of the map.
                        Positioned(
                          top: 8,
                          left: 56,
                          right: 56, // clear of the panel button
                          child: Center(child: EventToasts(game: g)),
                        ),
                        // Hides or shows the side panel (also the P key).
                        Positioned(
                          top: 8,
                          right: 8,
                          child: IconButton.filledTonal(
                            icon: Icon(
                              panelOpen.value
                                  ? Icons.chevron_right
                                  : Icons.chevron_left,
                            ),
                            tooltip: panelOpen.value
                                ? 'Hide the panel (P)'
                                : 'Show the panel (P)',
                            onPressed: _togglePanel,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // The rest: at once on actions, else once a second. It
                  // slides shut to give the map the whole width, keeping
                  // its state (tab, sliders) for when it comes back.
                  AnimatedContainer(
                    duration: panelSlide,
                    curve: Curves.easeInOut,
                    width: panelOpen.value ? SidePanel.width : 0,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: SidePanel.width,
                        maxWidth: SidePanel.width,
                        child: ListenableBuilder(
                          listenable: g,
                          builder: (context, _) => SidePanel(game: g),
                        ),
                      ),
                    ),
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
