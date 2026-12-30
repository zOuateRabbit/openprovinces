import 'dart:async' show StreamSubscription;

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show kIsWeb; // not in material_ui
import 'package:flutter/services.dart' // not in material_ui
    show HardwareKeyboard, KeyDownEvent, KeyEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../about.dart';
import '../game/backend.dart';
import '../game/bombard_dialog.dart';
import '../game/clock_bar.dart';
import '../game/load_dialog.dart';
import '../game/save_files.dart';
import '../game/event_toasts.dart';
import '../game/game_controller.dart';
import '../game/history_sheet.dart';
import '../game/resource_bar.dart';
import '../game/side_panel.dart';
import '../online/match_server.dart';
import '../online/online_backend.dart';
import '../online/online_config.dart';
import '../online/online_dialogs.dart';
import 'player_colors.dart' show playerName;
import 'unit_symbols.dart' show UnitSymbolStyle;
import '../settings.dart'
    show bombardKm, nextThemeMode, panelOpen, themeMode, unitSymbols;
import 'map_loader.dart';
import 'map_view.dart';

/// The game screen: for now, loads the test map, starts a test game on it
/// and runs it.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, this.files = !kIsWeb});

  /// Whether games can be saved to files, and loaded: not in a browser.
  final bool files;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  // TickerProviderStateMixin gives `this` as the controller's vsync (one
  // ticker per game: a loaded game gets a new controller).
  GameController? _game; // null while loading
  Object? _error;

  /// The map's asset the test game is played on (saved with the game).
  static const _mapAsset = 'test_map';
  String _playingAsset = _mapAsset;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _playTestGame();
  }

  /// Starts a new test game, in place of the game shown (if any).
  Future<void> _playTestGame() => _startTestGame().then(
    (game) {
      if (!mounted) return game.dispose();
      _attach(game, _mapAsset);
    },
    onError: (Object e) {
      if (mounted) setState(() => _error = e);
    },
  );

  /// [game], on the map [asset], becomes the one shown, in place of the
  /// one before (if any), which stops.
  void _attach(GameController game, String asset) {
    final old = _game;
    old?.removeListener(_askBombardDistance);
    _notices?.cancel();
    _notices = game.notices.listen(_note); // e.g. an order refused online
    game.addListener(_askBombardDistance);
    if (game.backend.canSave) {
      game.onStoryMidnight = () => _save(autosave: true);
    }
    setState(() {
      _game = game;
      _playingAsset = asset;
    });
    // Once its widgets are gone (the next frame), not while they listen.
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  StreamSubscription<String>? _notices; // the shown game's notices

  /// Plays a match online: signs in if needed, lists our matches, then
  /// opens the one picked in place of the game shown (Load goes back to a
  /// local game).
  Future<void> _playOnline() async {
    final client = onlineClient;
    if (client == null || ModalRoute.of(context)?.isCurrent != true) return;
    try {
      if (client.auth.currentUser == null &&
          !await showSignInDialog(context, client)) {
        return;
      }
      if (!mounted) return;
      final server = SupabaseMatchServer(client);
      final choice = await showMatchesDialog(
        context,
        server,
        email: client.auth.currentUser?.email ?? '',
      );
      switch (choice) {
        case null:
          return;
        case SignOut():
          await client.auth.signOut();
          return _note('Signed out');
        case OpenMatch(:final match):
          final snapshot = await server.load(match.id);
          final map = await loadMap(match.mapId);
          if (!mounted) return;
          final backend = OnlineBackend(
            server: server,
            matchId: match.id,
            playerId: match.playerId,
            map: map,
            first: snapshot,
          );
          _attach(
            GameController(
              map: map,
              playerId: match.playerId,
              state: OnlineBackend.present(
                snapshot,
                map,
                DateTime.now().toUtc(),
              ),
              vsync: this,
              backend: backend,
            ),
            match.mapId,
          );
          _note('Online: ${playerName(snapshot.state, match.playerId)}');
      }
    } on Object catch (e) {
      _note("Couldn't play online: $e");
    }
  }

  Future<SaveStore>? _store; // the saves folder, found once

  /// Saves the game: to a new file, or to the autosave slot. A note says
  /// where (not for the autosave), or what went wrong. Not online: the
  /// server keeps the match.
  Future<void> _save({bool autosave = false}) async {
    final game = _game;
    if (game == null || !game.backend.canSave) return;
    final saved = (
      state: game.state,
      playerId: game.playerId,
      mapAsset: _playingAsset,
    );
    try {
      final store = await (_store ??= SaveStore.standard());
      final file = await store.save(saved, autosave: autosave);
      if (!autosave) _note('Saved: ${file.uri.pathSegments.last}');
    } on Object catch (e) {
      _note("Couldn't save: $e");
    }
  }

  /// Asks which save to load, then plays it (paused) in place of the
  /// running game.
  Future<void> _load() async {
    if (!widget.files || _game == null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    try {
      final store = await (_store ??= SaveStore.standard());
      if (!mounted) return;
      final entry = await showLoadDialog(context, store);
      if (entry == null) return;
      final saved = await store.load(entry.file);
      final map = await loadMap(saved.mapAsset);
      if (!mounted) return;
      _attach(
        GameController(
          map: map,
          playerId: saved.playerId,
          state: saved.state,
          vsync: this,
          paused: true,
          backend: LocalBackend(canSave: widget.files),
        ),
        saved.mapAsset,
      );
      _note('Loaded: ${formatStoryTime(saved.state.gameTime)}');
    } on Object catch (e) {
      _note("Couldn't load: $e");
    }
  }

  /// A short note at the bottom of the screen.
  void _note(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<GameController> _startTestGame() async {
    final map = await loadMap(_mapAsset);
    final state = newGame(
      map: map,
      players: const [
        Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
        Player(id: 'p2', name: 'Eastholm', capitalId: 'E', isBot: true),
      ],
      start: DateTime.utc(1914, 6, 1), // placeholder until eras
      extraOwners: {'B': 'p1', 'D': 'p2'},
      cityGarrison: 1000, // to try: every other city defends
      startingGuns: 50,
    );

    return GameController(
      map: map,
      playerId: 'p1', // you play Westmark
      state: state,
      vsync: this,
      paused: true, // the player looks first, then presses play (Space)
      backend: LocalBackend(canSave: widget.files),
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _notices?.cancel();
    _game?.removeListener(_askBombardDistance);
    _game?.dispose();
    super.dispose();
  }

  bool _askingBombard = false; // the popup is open

  /// Once a target to bombard is picked, asks from how far (starting at
  /// the last distance chosen), then gives the order, or cancels it.
  Future<void> _askBombardDistance() async {
    final game = _game;
    final target = game?.pendingBombard;
    if (game == null || target == null || _askingBombard) return;
    _askingBombard = true;
    final km = await showBombardDialog(
      context,
      targetName: game.bombardTargetName(target),
      gunners: game.selectedGunners,
      initialKm: bombardKm.value,
      nowKm: game.bombardDistance(target),
      cover: game.bombardCover(target),
      shells: shellsOutlook(
        game.state,
        game.map,
        game.playerId,
        game.selectedGunners,
      ),
    );
    _askingBombard = false;
    if (!mounted) return;
    if (km == null) return game.cancelBombard();
    bombardKm.value = km; // the next popup starts there
    game.bombardSelected(km);
  }

  /// How long the panel takes to slide open or shut.
  static const panelSlide = Duration(milliseconds: 250);

  /// Hides or shows the side panel (kept between runs: see settings).
  void _togglePanel() => setState(() => panelOpen.value = !panelOpen.value);

  /// Opens the History (unless a sheet is already open over the map).
  void _openHistory() {
    final game = _game;
    if (game == null || ModalRoute.of(context)?.isCurrent != true) return;
    showHistory(context, game);
  }

  /// The game's keys, wherever the keyboard focus is: Space pauses or
  /// plays, 1 to 4 pick a speed, S stops the selected army, M chooses
  /// where it goes (Move to), F forces its march (or not), Escape ends that (or Add stop), else clears
  /// the selection, P hides or shows the panel, H opens the History,
  /// Ctrl+S saves, Ctrl+O loads (where there are files; a browser keeps
  /// its own). While typing in a text field, keys are only text. (Home,
  /// for the camera, is in MapView.)
  bool _onKey(KeyEvent e) {
    final game = _game;
    if (game == null || e is! KeyDownEvent || _typing) return false;
    final key = e.logicalKey;
    if (HardwareKeyboard.instance.isControlPressed) {
      if (!widget.files) return false;
      if (key == LogicalKeyboardKey.keyS) {
        _save();
      } else if (key == LogicalKeyboardKey.keyO) {
        _load();
      } else {
        return false;
      }
      return true;
    }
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
    } else if (key == LogicalKeyboardKey.keyM) {
      game.toggleChoosingMove();
    } else if (key == LogicalKeyboardKey.keyF) {
      game.toggleForcedMarch();
    } else if (key == LogicalKeyboardKey.escape) {
      game.escape();
    } else if (key == LogicalKeyboardKey.keyP) {
      _togglePanel();
    } else if (key == LogicalKeyboardKey.keyH) {
      _openHistory();
    } else {
      return false; // not ours: let others have it
    }
    return true;
  }

  /// Whether the keyboard focus is in a text field (e.g. to sign in).
  bool get _typing =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<EditableText>() !=
      null;

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      appBar: AppBar(
        title: const Text('OpenProvinces'),
        actions: [
          if (game != null) ClockBar(game: game),
          if (game != null)
            IconButton(
              icon: const Icon(Icons.timeline),
              tooltip: 'History (H)',
              onPressed: _openHistory,
            ),
          if (game != null && game.backend.canSave)
            IconButton(
              icon: const Icon(Icons.save_outlined),
              tooltip: 'Save (Ctrl+S)',
              onPressed: _save,
            ),
          if (game != null && widget.files)
            IconButton(
              icon: const Icon(Icons.folder_open_outlined),
              tooltip: 'Load (Ctrl+O)',
              onPressed: _load,
            ),
          if (game != null && onlineConfigured)
            IconButton(
              icon: const Icon(Icons.cloud_outlined),
              tooltip: 'Play online',
              onPressed: _playOnline,
            ),
          // Without files, there is no Load to leave an online match.
          if (game != null && !widget.files && game.backend is OnlineBackend)
            IconButton(
              icon: const Icon(Icons.home_outlined),
              tooltip: 'New local game',
              onPressed: _playTestGame,
            ),
          // How army boxes show what armies are made of.
          ValueListenableBuilder(
            valueListenable: unitSymbols,
            builder: (context, style, _) => PopupMenuButton<UnitSymbolStyle>(
              icon: const Icon(Icons.military_tech),
              tooltip: 'Unit symbols',
              initialValue: style,
              onSelected: (s) => unitSymbols.value = s,
              itemBuilder: (context) => [
                for (final s in UnitSymbolStyle.values)
                  CheckedPopupMenuItem(
                    value: s,
                    checked: s == style,
                    child: Text(s.label),
                  ),
              ],
            ),
          ),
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
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'About, source code',
            onPressed: () => showAbout(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: switch ((game, _error)) {
        (_, final Object e) => Center(child: Text('Error: $e')),
        (null, _) => const Center(child: CircularProgressIndicator()),
        // Keyed by the game: a loaded game starts its widgets afresh.
        (final GameController g, _) => Column(
          key: ObjectKey(g),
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
                        // While choosing where an army goes: what to do.
                        Positioned(
                          bottom: 16,
                          left: 56,
                          right: 56,
                          child: Center(
                            child: ListenableBuilder(
                              listenable: g,
                              builder: (context, _) => _ChoosingBanner(game: g),
                            ),
                          ),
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

/// While choosing where the selected army (or group) goes, a note at the
/// bottom of the map: "Click where 1st Army should go · Esc to cancel",
/// or, adding stops, "Click cities or road spots to add stops · Esc when
/// done". Nothing otherwise.
class _ChoosingBanner extends StatelessWidget {
  const _ChoosingBanner({required this.game});

  final GameController game;

  @override
  Widget build(BuildContext context) {
    final who =
        game.selectedArmy?.name ?? '${game.selectedGroup.length} armies';
    final text = game.choosingMove
        ? 'Click where $who should go · Esc to cancel'
        : game.addingStop
        ? 'Click cities or road spots to add stops · Esc when done'
        : game.choosingBombard
        ? 'Click the enemy army or city $who should bombard · Esc to cancel'
        : null;
    if (text == null) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.inverseSurface,
      borderRadius: BorderRadius.circular(8),
      elevation: 3,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.ads_click, size: 18, color: scheme.onInverseSurface),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                text,
                style: TextStyle(color: scheme.onInverseSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
