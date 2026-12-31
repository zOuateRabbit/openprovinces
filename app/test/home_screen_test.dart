import 'package:engine/engine.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:openprovinces/game/local_games.dart';
import 'package:openprovinces/game/open_game.dart';
import 'package:openprovinces/home/game_card.dart';
import 'package:openprovinces/home/home_screen.dart';
import 'package:openprovinces/map/map_loader.dart';
import 'package:openprovinces/map/map_view.dart';
import 'package:openprovinces/online/account.dart';
import 'package:openprovinces/online/match_server.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthException, PostgrestException;

import 'fake_forum.dart';

/// The home screen: this device's games, the matches online, and going
/// into a game and back.
void main() {
  // An asset read in one test would wait for that test's clock in the next.
  setUp(rootBundle.clear);

  /// Lets real file reading (the maps) finish, then the screens settle.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> openHome(
    WidgetTester tester, {
    LocalGames? games,
    OnlineAccount? account,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          openGames: () async => games ?? MemoryGames(),
          openAccount: () => account,
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('a new game, played, left, then gone on with, paused', (
    tester,
  ) async {
    final games = MemoryGames();
    await openHome(tester, games: games);
    expect(find.byType(GameCard), findsNothing);
    expect(find.text('Online'), findsNothing); // this build is local only

    await tester.tap(find.text('New game'));
    await settle(tester);
    await tester.tap(find.text('Start'));
    await settle(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(game.paused, isTrue);
    game.togglePause();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);

    final left = (await games.games()).single.game.state;
    expect(left.gameTime.isAfter(DateTime.utc(1914, 6, 1)), isTrue);
    expect(find.byType(MapView), findsNothing);
    expect(find.byType(GameCard), findsOneWidget);
    expect(find.text('Westmark'), findsOneWidget);
    expect(find.text('Test map (5 provinces)'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    await settle(tester);
    final again = tester.widget<MapView>(find.byType(MapView)).game;
    expect(again.paused, isTrue);
    expect(again.state.gameTime, left.gameTime); // it didn't run meanwhile
  });

  testWidgets('deleting a local game: only once confirmed', (tester) async {
    final games = MemoryGames();
    final open = await tester.runAsync(() => newTestGame(games));
    await games.keep(open!.game);
    await openHome(tester, games: games);

    Future<void> ask(String answer) async {
      await tester.tap(find.byTooltip('More'));
      await settle(tester);
      await tester.tap(find.text('Delete…'));
      await settle(tester);
      expect(find.text('Delete this game?'), findsOneWidget);
      await tester.tap(find.text(answer));
      await settle(tester);
    }

    await ask('Cancel');
    expect(find.byType(GameCard), findsOneWidget);
    await ask('Delete');
    expect(find.byType(GameCard), findsNothing);
    expect(await games.games(), isEmpty);
  });

  testWidgets('a new game left untouched is not kept', (tester) async {
    final games = MemoryGames();
    await openHome(tester, games: games);
    await tester.tap(find.text('New game'));
    await settle(tester);
    await tester.tap(find.text('Start'));
    await settle(tester);
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    expect(find.text('New game'), findsOneWidget);
    expect(await games.games(), isEmpty);
  });

  testWidgets("a game that can't be saved: asks before leaving it", (
    tester,
  ) async {
    await openHome(tester, games: _FullDisk());
    await tester.tap(find.text('New game'));
    await settle(tester);
    await tester.tap(find.text('Start'));
    await settle(tester);
    tester.widget<MapView>(find.byType(MapView)).game.togglePause();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    expect(find.text("The game couldn't be saved"), findsOneWidget);
    await tester.tap(find.text('Stay'));
    await settle(tester);
    expect(find.byType(MapView), findsOneWidget);

    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    await tester.tap(find.text('Leave anyway'));
    await settle(tester);
    expect(find.byType(MapView), findsNothing);
  });

  testWidgets("the saves folder can't be used: said, a game still starts", (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          openGames: () async => throw StateError('no folder'),
          openAccount: () => null,
        ),
      ),
    );
    await settle(tester);
    expect(find.textContaining('no folder'), findsOneWidget);
    await tester.tap(find.text('New game'));
    await settle(tester);
    await tester.tap(find.text('Start'));
    await settle(tester);
    expect(find.byType(MapView), findsOneWidget);
  });

  testWidgets('online: sign in, the matches (only a running one opens), '
      'sign out', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = _FakeAccount();
    await openHome(tester, account: account);
    expect(find.text('Sign in to see your matches.'), findsOneWidget);

    await tester.tap(find.text('Sign in'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, ' me@example.org ');
    await tester.enterText(find.byType(TextField).last, 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in').last);
    await settle(tester);

    expect(account.email, 'me@example.org');
    expect(find.byType(GameCard), findsNWidgets(2));
    expect(find.text('Running'), findsOneWidget);
    expect(find.text('Finished'), findsOneWidget);
    // The one that is over still opens, to look at it.
    for (final action in ['Open', 'Look']) {
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, action),
      );
      expect(button.onPressed, isNotNull);
    }

    await tester.tap(find.byTooltip('Account'));
    await settle(tester);
    await tester.tap(find.text('Sign out'));
    await settle(tester);
    expect(find.byType(GameCard), findsNothing);
    expect(find.text('Sign in to see your matches.'), findsOneWidget);
  });

  testWidgets('online: an account made with an invite code, then a free '
      'nation joined', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = _FakeAccount()
      ..server.mine = []
      ..server.free = true;
    await openHome(tester, account: account);
    await tester.tap(find.text('Create an account'));
    await settle(tester);

    Future<void> send() async {
      await tester.tap(find.text('Create my account'));
      await settle(tester);
    }

    // What's missing is said before anything is sent.
    await tester.enterText(find.byType(TextField).at(0), 'me');
    await tester.enterText(find.byType(TextField).at(1), 'short');
    await send();
    expect(find.text('Type your email address'), findsOneWidget);
    expect(find.text('At least 8 characters'), findsOneWidget);
    expect(find.text('Type your invite code'), findsOneWidget);
    expect(account.tries, 0);

    // A wrong code: the server's words, and what was typed stays.
    await tester.enterText(find.byType(TextField).at(0), 'me@example.org');
    await tester.enterText(find.byType(TextField).at(1), 'long enough');
    await tester.enterText(find.byType(TextField).at(2), 'NOPE-NOPE');
    await send();
    expect(find.text('This invite code is not valid.'), findsOneWidget);
    expect(find.text('me@example.org'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(2), 'GOOD-CODE');
    await send();
    expect(account.email, 'me@example.org');
    expect(find.text('You play in no match yet.'), findsOneWidget);
    expect(find.text('Free nation'), findsOneWidget);

    await tester.tap(find.text('Join'));
    await settle(tester);
    expect(find.byType(MapView), findsOneWidget);
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    expect(find.text('Running'), findsOneWidget); // ours now
    expect(find.text('Free nation'), findsNothing);
  });

  testWidgets('online: a nation someone else just took: said, and the '
      'list is asked again', (tester) async {
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = _FakeAccount()
      ..email = 'me@example.org'
      ..server.mine = []
      ..server.free = true;
    await openHome(tester, account: account);
    account.server.free = false;
    await tester.tap(find.text('Join'));
    await settle(tester);
    expect(find.text('This nation is not free any more.'), findsOneWidget);
    expect(find.byType(GameCard), findsNothing);
  });

  testWidgets('online: opening a match, and back', (tester) async {
    final account = _FakeAccount()..email = 'me@example.org';
    await openHome(tester, account: account);
    await tester.ensureVisible(find.text('Open').first);
    await tester.tap(find.text('Open').first);
    await settle(tester);
    final game = tester.widget<MapView>(find.byType(MapView)).game;
    expect(game.playerId, 'p2');
    expect(find.textContaining('Online ·'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await settle(tester);
    expect(find.text('This game'), findsNothing); // no Save online
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await tester.tap(find.byTooltip('Home'));
    await settle(tester);
    expect(find.byType(MapView), findsNothing);
    expect(find.byType(GameCard), findsNWidgets(2)); // no local copy
  });

  testWidgets('online: the server out of reach, said', (tester) async {
    final account = _FakeAccount()
      ..email = 'me@example.org'
      ..server.down = true;
    await openHome(tester, account: account);
    expect(find.textContaining("Can't list your matches"), findsOneWidget);
    expect(find.text('New game'), findsOneWidget);
  });

  test('a match read from its row', () {
    final match = myMatchFromRow({
      'player_id': 'p1',
      'matches': {
        'id': 'm1',
        'map_id': 'test_map',
        'status': 'running',
        'story_time': '1914-06-20T10:00:00+00:00',
        'players': [
          {'id': 'p1', 'name': 'Westmark'},
          {'id': 'p2', 'name': 'Eastholm'},
        ],
        'provinces': {
          'A': {'ownerId': 'p1', 'morale': 70},
          'C': {'ownerId': null},
        },
      },
    })!;
    expect(match.nations, {'p1': 'Westmark', 'p2': 'Eastholm'});
    expect(match.owners, {'A': 'p1', 'C': null});
    expect(match.storyTime, DateTime.utc(1914, 6, 20, 10));
  });

  test('matches to join: one per free nation of a row', () {
    final open = openMatchesFromRow({
      'id': 'm1',
      'map_id': 'test_map',
      'status': 'running',
      'story_time': '1914-06-20T10:00:00+00:00',
      'players': [
        {'id': 'p1', 'name': 'Westmark'},
        {'id': 'p2', 'name': 'Eastholm'},
      ],
      'provinces': {
        'A': {'ownerId': 'p1'},
      },
      'free': ['p1', 'p2'],
    });
    expect([for (final m in open) m.playerId], ['p1', 'p2']);
    expect(open.first.nations.values, ['Westmark', 'Eastholm']);
  });

  testWidgets('fits a phone', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openHome(tester, account: _FakeAccount()..email = 'me@example.org');
    expect(tester.takeException(), isNull); // nothing overflows
    expect(find.byType(GameCard), findsNWidgets(2));
  });
}

/// Keeps nothing: as a full disk.
class _FullDisk implements LocalGames {
  @override
  Future<List<LocalGame>> games() async => const [];
  @override
  Future<void> keep(SavedGame game) async => throw StateError('disk full');
  @override
  Future<void> delete(String gameId) async {}
}

class _FakeAccount implements OnlineAccount {
  @override
  String? email;
  @override
  final _FakeServer server = _FakeServer();
  @override
  final FakeForum forum = FakeForum();

  @override
  Future<void> signIn(String email, String password) async =>
      this.email = email;
  int tries = 0; // at creating an account
  @override
  Future<void> signUp(String email, String password, String inviteCode) async {
    tries++;
    if (inviteCode != 'GOOD-CODE') {
      throw const AuthException(
        'This invite code is not valid.',
        statusCode: '400',
      );
    }
    this.email = email;
  }

  @override
  Future<void> signOut() async => email = null;
}

/// Two matches as Eastholm: one runs, one is finished. If [free], one more
/// to join.
class _FakeServer implements MatchServer {
  bool down = false;
  bool free = false;
  late List<MyMatch> mine = [_match('m1', 'running'), _match('m2', 'finished')];

  @override
  Future<List<MyMatch>> openMatches() async => [
    if (free) _match('m3', 'running'),
  ];

  @override
  Future<void> join(String matchId, String playerId) async {
    if (!free) {
      throw const PostgrestException(
        message: 'This nation is not free any more.',
      );
    }
    free = false;
    mine = [...mine, _match(matchId, 'running')];
  }

  MyMatch _match(String id, String status) => (
    id: id,
    mapId: 'test_map',
    playerId: 'p2',
    status: status,
    storyTime: DateTime.utc(1914, 6, 20),
    nations: const {'p1': 'Westmark', 'p2': 'Eastholm'},
    owners: const {'A': 'p1', 'E': 'p2'},
  );

  @override
  Future<List<MyMatch>> myMatches() async =>
      down ? throw StateError('down') : mine;

  @override
  Future<MatchSnapshot> load(String matchId) async {
    return (
      state: newGame(
        map: await loadMap('test_map'),
        players: const [
          Player(id: 'p1', name: 'Westmark', capitalId: 'A'),
          Player(id: 'p2', name: 'Eastholm', capitalId: 'E'),
        ],
        start: DateTime.utc(1914, 6, 20),
      ),
      updatedAt: null,
    );
  }

  @override
  Future<DateTime?> updatedAt(String matchId) async => null;
  @override
  Future<int> send(String matchId, String playerId, Order order) async => 1;
  @override
  Future<Map<int, OrderStatus>> statuses(List<int> ids) async => const {};
}
