import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:path_provider/path_provider.dart';

import 'local_games.dart';

/// One save file in the folder, for the Load list.
typedef SaveEntry = ({
  File file,
  bool autosave,
  DateTime storyTime,
  DateTime savedAt,
});

/// The saves folder: one JSON file per save, and one autosave per game
/// (see [autosaveName]), overwritten at every story midnight and when the
/// game is left.
class SaveStore implements LocalGames {
  SaveStore(this.folder);

  /// The folder in the player's Documents: Documents/OpenProvinces/saves.
  static Future<SaveStore> standard() async {
    final documents = await getApplicationDocumentsDirectory();
    return SaveStore(
      Directory(
        '${documents.path}${Platform.pathSeparator}OpenProvinces'
        '${Platform.pathSeparator}saves',
      ),
    );
  }

  final Directory folder;

  /// [game] written to a new file named after its story time and [now]
  /// ("1914-06-03 08h - saved 2026-12-29 10-42.json"). Returns the file.
  Future<File> save(SavedGame game, {DateTime? now}) {
    final at = now ?? DateTime.now();
    return _write(saveName(game.state.gameTime, at), game, at);
  }

  /// [game] written to its autosave.
  @override
  Future<void> keep(SavedGame game, {DateTime? now}) =>
      _write(autosaveName(game.gameId), game, now ?? DateTime.now());

  Future<void> _last = Future.value(); // the last write: one at a time

  /// Written beside, then put in place, so a crash halfway can't damage
  /// the file that was there.
  Future<File> _write(String name, SavedGame game, DateTime now) {
    final text = jsonEncode(toFileJson(game, now));
    final path = '${folder.path}${Platform.pathSeparator}$name';
    final written = _last.then((_) async {
      await folder.create(recursive: true);
      final beside = await File('$path.tmp').writeAsString(text, flush: true);
      return beside.rename(path);
    });
    _last = written.then((_) {}, onError: (_) {}); // its caller is told
    return written;
  }

  /// The saves in the folder, newest first (by when they were saved).
  /// Files that can't be read are left out.
  Future<List<SaveEntry>> list() async {
    final entries = <SaveEntry>[];
    for (final f in await _files()) {
      try {
        final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        entries.add((
          file: f,
          autosave: _isAutosave(f),
          storyTime: DateTime.parse(json['storyTime'] as String),
          savedAt: DateTime.parse(json['savedAt'] as String),
        ));
      } on Object {
        continue; // not one of ours, or damaged
      }
    }
    return entries..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  }

  /// The games' autosaves; of a game with several (a copy, e.g. made by a
  /// folder sync), the last one. Files that can't be read are left out.
  @override
  Future<List<LocalGame>> games() async {
    final all = lastPlayedFirst([for (final (_, g) in await _autosaves()) g]);
    final seen = <String>{};
    return [
      for (final g in all)
        if (seen.add(g.game.gameId)) g,
    ];
  }

  /// Deletes the autosaves of game [gameId]: only those.
  @override
  Future<void> delete(String gameId) {
    final deleted = _last.then((_) async {
      for (final (file, g) in await _autosaves()) {
        if (g.game.gameId == gameId) await file.delete();
      }
    });
    _last = deleted.then((_) {}, onError: (_) {}); // its caller is told
    return deleted;
  }

  Future<List<(File, LocalGame)>> _autosaves() async {
    final games = <(File, LocalGame)>[];
    for (final f in await _files()) {
      if (!_isAutosave(f)) continue;
      try {
        final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final game = fromFileJson(json, unnamed: _baseName(f));
        final savedAt = DateTime.parse(json['savedAt'] as String);
        games.add((f, (game: game, savedAt: savedAt)));
      } on Object {
        continue; // not one of ours, or damaged
      }
    }
    return games;
  }

  /// The game saved in [file].
  Future<SavedGame> load(File file) async => fromFileJson(
    jsonDecode(await file.readAsString()) as Map<String, dynamic>,
    unnamed: _baseName(file),
  );

  Future<List<File>> _files() async => [
    if (await folder.exists())
      await for (final f in folder.list())
        if (f is File && f.path.endsWith('.json')) f,
  ];

  static String _baseName(File f) =>
      f.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), '');

  static bool _isAutosave(File f) {
    final name = _baseName(f);
    return name == _oldAutosave || name.startsWith('$_oldAutosave ');
  }
}

/// The one autosave there was before each game had its own: still a game
/// to go on with, whose id is this name.
const _oldAutosave = 'autosave';

/// The file name of game [gameId]'s autosave: "autosave", then the id.
String autosaveName(String gameId) {
  if (gameId == _oldAutosave) return '$_oldAutosave.json';
  // The id may come from a file somebody sent: never a path.
  final safe = gameId.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_');
  return '$_oldAutosave $safe.json';
}

/// A save's file name: "1914-06-03 08h - saved 2026-12-29 10-42.json".
String saveName(DateTime storyTime, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  String day(DateTime t) => '${t.year}-${two(t.month)}-${two(t.day)}';
  return '${day(storyTime)} ${two(storyTime.hour)}h - '
      'saved ${day(now)} ${two(now.hour)}-${two(now.minute)}.json';
}

/// [game] as a save file's JSON, saved at [now]: the story time and when
/// it was saved first (for the Load list), then which game it is, who
/// plays, the map's asset, and the engine's state.
Map<String, dynamic> toFileJson(SavedGame game, DateTime now) => {
  'storyTime': game.state.gameTime.toIso8601String(),
  'savedAt': now.toIso8601String(),
  'gameId': game.gameId,
  'playerId': game.playerId,
  'mapAsset': game.mapAsset,
  'game': gameStateToJson(game.state),
};

/// The game in a save file's [json] (see [toFileJson]). Older files don't
/// say which game they are: [unnamed] is then its id.
SavedGame fromFileJson(Map<String, dynamic> json, {required String unnamed}) =>
    (
      gameId: json['gameId'] as String? ?? unnamed,
      state: gameStateFromJson(json['game'] as Map<String, dynamic>),
      playerId: json['playerId'] as String,
      mapAsset: json['mapAsset'] as String,
    );
