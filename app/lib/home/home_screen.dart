import 'package:engine/engine.dart' show GameMap;
import 'package:flutter/foundation.dart' show kIsWeb; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../game/load_dialog.dart';
import '../game/local_games.dart';
import '../game/open_game.dart';
import '../game/save_files.dart';
import '../game/clock_bar.dart' show formatStoryTime;
import '../map/map_loader.dart';
import '../map/player_colors.dart' show playerName;
import '../online/account.dart';
import '../online/account_screen.dart';
import '../online/match_server.dart';
import '../online/open_match.dart';
import '../settings_screen.dart';
import 'game_card.dart';
import 'new_game_screen.dart';
import 'play_game.dart';

/// Where this device keeps its games: files, or in a browser (which has
/// none) the memory.
Future<LocalGames> standardGames() async =>
    kIsWeb ? MemoryGames() : await SaveStore.standard();

/// Why [games] won't outlive the app, for the player; null if they are
/// kept. [problem]: what is wrong with the saves folder, if anything.
String? notKeptNote(LocalGames games, String? problem) => switch (games) {
  MemoryGames() when kIsWeb =>
    "Games in this browser aren't saved: closing or reloading the page "
        'loses them.',
  MemoryGames() =>
    "Games on this device can't be saved: closing the app loses them"
        '${problem == null ? '' : ' ($problem)'}.',
  _ => null,
};

/// The games page: the player's games, online and on this device, one
/// card each, to open one; and a new game. Leaving a game comes back here.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.openGames = standardGames,
    this.openAccount = standardAccount,
    this.noFiles,
  });

  final Future<LocalGames> Function() openGames;
  final OnlineAccount? Function() openAccount;

  /// What is wrong with the saves folder, if the welcome page found out.
  final String? noFiles;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final OnlineAccount? _account = widget.openAccount();

  LocalGames? _games; // null until found
  String? _noFiles; // why the saves folder can't be used, if so
  Future<List<LocalGame>>? _local;
  Future<List<MyMatch>>? _matches; // ours; null: signed out
  Future<List<MyMatch>>? _toJoin; // the free nations; null: signed out
  bool _opening = false; // a game is being opened, or open

  final _maps = <String, Future<GameMap>>{};
  Future<GameMap> _map(String asset) => _maps[asset] ??= loadMap(asset);

  @override
  void initState() {
    super.initState();
    _findGames();
    _askMatches();
  }

  Future<void> _findGames() async {
    LocalGames games;
    var problem = widget.noFiles;
    try {
      games = await widget.openGames();
    } on Object catch (e) {
      games = MemoryGames();
      problem = '$e';
    }
    if (!mounted) return;
    setState(() {
      _games = games;
      _noFiles = problem;
      _local = games.games();
    });
  }

  /// Asks for the matches (again), if signed in: within a setState.
  void _askMatches() {
    final server = _account?.email == null ? null : _account!.server;
    _matches = server?.myMatches();
    _toJoin = server?.openMatches();
  }

  /// Opens the game [prepare] gives; once left, shows where things are.
  Future<void> _open(
    Future<OpenGame> Function(LocalGames games) prepare,
  ) async {
    final games = _games;
    if (games == null || _opening) return;
    setState(() => _opening = true);
    await playGame(context, games, prepare);
    if (!mounted) return;
    setState(() {
      _opening = false;
      _local = games.games();
      _askMatches();
    });
  }

  /// Asks how the new game should be, then opens it.
  Future<void> _newGame() async {
    final setup = await showNewGame(context);
    if (setup == null || !mounted) return;
    await _open((games) => newTestGame(games, setup));
  }

  /// Asks which save file to load, then opens it.
  Future<void> _load(SaveStore store) async {
    final entry = await showLoadDialog(context, store);
    if (entry == null) return;
    await _open(
      (games) async => openLocalGame(await store.load(entry.file), games),
    );
  }

  /// Deletes a local [game], once confirmed.
  Future<void> _delete(SavedGame game) async {
    final games = _games;
    if (games == null) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this game?'),
        content: Text(
          '${playerName(game.state, game.playerId)}, '
          '${formatStoryTime(game.state.gameTime)}.\n\n'
          "This can't be undone."
          '${games is SaveStore ? ' Saves you made of it stay.' : ''}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await games.delete(game.gameId);
    } on Object catch (e) {
      _note("Couldn't delete the game: $e");
    }
    if (mounted) {
      setState(() {
        _local = games.games();
      });
    }
  }

  /// The account page, to sign in or to [create] an account.
  Future<void> _signIn(OnlineAccount account, {required bool create}) async {
    if (await showAccountScreen(context, account, create: create) && mounted) {
      setState(_askMatches);
    }
  }

  /// Takes the free nation of [match], then opens it.
  Future<void> _join(OnlineAccount account, MyMatch match) => _open((_) async {
    await account.server.join(match.id, match.playerId);
    return openMatch(account.server, match);
  });

  Future<void> _signOut(OnlineAccount account) async {
    try {
      await account.signOut();
    } on Object catch (e) {
      _note("Couldn't sign out: $e");
    }
    if (mounted) setState(_askMatches);
  }

  void _note(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My games'),
        actions: [
          if (account != null)
            if (account.email case final email?)
              PopupMenuButton<void>(
                icon: const Icon(Icons.account_circle),
                tooltip: 'Account',
                itemBuilder: (context) => [
                  PopupMenuItem(enabled: false, child: Text(email)),
                  PopupMenuItem(
                    onTap: () => _signOut(account),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
          SettingsButton(
            onPressed: () async {
              await showSettings(context, account: account);
              if (mounted) setState(_askMatches); // signed in or out there
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            // Four cards side by side at most.
            constraints: const BoxConstraints(
              maxWidth: 4 * GameCard.width + 3 * _gap,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (account != null) ..._online(account),
                ..._onThisDevice(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _gap = 16.0; // pixels between cards

  List<Widget> _online(OnlineAccount account) => [
    _SectionTitle(
      'Online',
      action: account.email == null
          ? null
          : IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: () => setState(_askMatches),
            ),
    ),
    if (account.email == null)
      Wrap(
        spacing: _gap,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Sign in to see your matches.'),
          FilledButton(
            onPressed: () => _signIn(account, create: false),
            child: const Text('Sign in'),
          ),
          OutlinedButton(
            onPressed: () => _signIn(account, create: true),
            child: const Text('Create an account'),
          ),
        ],
      )
    else ...[
      _Cards(
        list: _matches,
        problem: "Can't list your matches",
        card: (match) => GameCard.online(
          match,
          map: _map(match.mapId),
          onOpen: _opening
              ? null
              : () => _open((_) => openMatch(account.server, match)),
        ),
        empty: const Text('You play in no match yet.'),
      ),
      const SizedBox(height: 16),
      const _SectionTitle('Matches to join'),
      _Cards(
        list: _toJoin,
        problem: "Can't list the matches to join",
        card: (match) => GameCard.toJoin(
          match,
          map: _map(match.mapId),
          onOpen: _opening ? null : () => _join(account, match),
        ),
        empty: const Text('No match has a free nation right now.'),
      ),
    ],
    const SizedBox(height: 24),
  ];

  List<Widget> _onThisDevice() {
    final games = _games;
    return [
      _SectionTitle(
        kIsWeb ? 'In this browser' : 'On this device',
        action: games is SaveStore
            ? TextButton.icon(
                icon: const Icon(Icons.folder_open_outlined),
                label: const Text('Load a save'),
                onPressed: _opening ? null : () => _load(games),
              )
            : null,
      ),
      if (games != null)
        if (notKeptNote(games, _noFiles) case final note?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(note),
          ),
      _Cards(
        list: _local,
        problem: "Can't read the games on this device",
        card: (local) => GameCard.local(
          local,
          map: _map(local.game.mapAsset),
          onOpen: _opening
              ? null
              : () => _open((games) => openLocalGame(local.game, games)),
          onDelete: _opening ? null : () => _delete(local.game),
        ),
        last: _NewGameCard(onTap: games == null || _opening ? null : _newGame),
      ),
    ];
  }
}

/// A section's title, with an [action] on the right.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Row(
      children: [
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.titleLarge),
        ),
        ?action,
      ],
    ),
  );
}

/// The cards of a [list] once it is there, then [last]; [empty] if there
/// are none, and what went wrong ([problem]) if it can't be read.
class _Cards<T> extends StatelessWidget {
  const _Cards({
    required this.list,
    required this.card,
    required this.problem,
    this.empty,
    this.last,
  });

  final Future<List<T>>? list;
  final Widget Function(T item) card;
  final String problem;
  final Widget? empty;
  final Widget? last;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: list,
    builder: (context, snapshot) => Wrap(
      spacing: _HomeScreenState._gap,
      runSpacing: _HomeScreenState._gap,
      children: [
        if (snapshot.hasError)
          Text(
            '$problem: ${snapshot.error}',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          )
        // While asking again, the cards from before stay.
        else if (snapshot.data case final items?) ...[
          for (final item in items) card(item),
          if (items.isEmpty) ?empty,
        ] else if (last == null)
          const CircularProgressIndicator(),
        ?last,
      ],
    ),
  );
}

class _NewGameCard extends StatelessWidget {
  const _NewGameCard({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: GameCard.width,
    child: Card.outlined(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.add, size: 40),
              SizedBox(height: 8),
              Text('New game'),
              Text('Against a bot'),
            ],
          ),
        ),
      ),
    ),
  );
}
