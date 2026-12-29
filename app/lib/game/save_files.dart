import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:path_provider/path_provider.dart';

/// A saved game, as the app writes it: the engine's state (see
/// gameStateToJson), who plays at this screen, and the map's asset.
typedef SavedGame = ({GameState state, String playerId, String mapAsset});

/// One save file in the folder, for the Load list.
typedef SaveEntry = ({
  File file,
  bool autosave,
  DateTime storyTime,
  DateTime savedAt,
});

/// The saves folder: one JSON file per save, and [autosaveName], the one
/// autosave slot, overwritten at every story midnight.
class SaveStore {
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

  static const autosaveName = 'autosave.json';

  /// [game] written to a new file named after its story time and [now]
  /// ("1914-06-03 08h - saved 2026-12-29 10-42.json"), or to the autosave
  /// slot. Returns the file.
  Future<File> save(
    SavedGame game, {
    DateTime? now,
    bool autosave = false,
  }) async {
    await folder.create(recursive: true);
    final name = autosave
        ? autosaveName
        : saveName(game.state.gameTime, now ?? DateTime.now());
    final file = File('${folder.path}${Platform.pathSeparator}$name');
    await file.writeAsString(
      jsonEncode(toFileJson(game, now ?? DateTime.now())),
    );
    return file;
  }

  /// The saves in the folder, newest first (by when they were saved).
  /// Files that can't be read are left out.
  Future<List<SaveEntry>> list() async {
    if (!await folder.exists()) return const [];
    final entries = <SaveEntry>[];
    await for (final f in folder.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        entries.add((
          file: f,
          autosave: f.uri.pathSegments.last == autosaveName,
          storyTime: DateTime.parse(json['storyTime'] as String),
          savedAt: DateTime.parse(json['savedAt'] as String),
        ));
      } on Object {
        continue; // not one of ours, or damaged
      }
    }
    return entries..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  }

  /// The game saved in [file].
  Future<SavedGame> load(File file) async => fromFileJson(
    jsonDecode(await file.readAsString()) as Map<String, dynamic>,
  );
}

/// A save's file name: "1914-06-03 08h - saved 2026-12-29 10-42.json".
String saveName(DateTime storyTime, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  String day(DateTime t) => '${t.year}-${two(t.month)}-${two(t.day)}';
  return '${day(storyTime)} ${two(storyTime.hour)}h - '
      'saved ${day(now)} ${two(now.hour)}-${two(now.minute)}.json';
}

/// [game] as a save file's JSON, saved at [now]: the story time and when
/// it was saved first (for the Load list), then who plays, the map's
/// asset, and the engine's state.
Map<String, dynamic> toFileJson(SavedGame game, DateTime now) => {
  'storyTime': game.state.gameTime.toIso8601String(),
  'savedAt': now.toIso8601String(),
  'playerId': game.playerId,
  'mapAsset': game.mapAsset,
  'game': gameStateToJson(game.state),
};

/// The game in a save file's [json] (see [toFileJson]).
SavedGame fromFileJson(Map<String, dynamic> json) => (
  state: gameStateFromJson(json['game'] as Map<String, dynamic>),
  playerId: json['playerId'] as String,
  mapAsset: json['mapAsset'] as String,
);
