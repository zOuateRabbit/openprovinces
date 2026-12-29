import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';

import 'match_file.dart';

/// [match] after a tick at real time [now]: advanced by the real time since
/// its last tick × its speed (1× = 24 story minutes per real minute), the
/// bots playing on the way. Not ticked yet (a copied save): only stamped,
/// it starts from now. A clock gone back: nothing moves.
ServerMatch tickMatch(ServerMatch match, GameMap map, DateTime now) {
  final last = match.updatedAt;
  if (last != null && !now.isAfter(last)) return match;
  if (last == null) {
    return (map: match.map, updatedAt: now, state: match.state);
  }
  final story = now.difference(last) * (24 * match.state.settings.speed);
  return (
    map: match.map,
    updatedAt: now,
    state: advanceWithBots(match.state, map, story),
  );
}

/// What a tick did to one match, for the log: its [name] (its file, or its
/// id in the database), its story time before and after, or the [error]
/// that left it untouched.
typedef TickResult = ({
  String name,
  DateTime? from,
  DateTime? to,
  Object? error,
});

/// Reads the maps in [maps] by name (the map's name + ".json"), each once.
GameMap Function(String name) mapReader(Directory maps) {
  final loaded = <String, GameMap>{};
  return (name) => loaded[name] ??= GameMap.fromJson(
    jsonDecode(File('${maps.path}/$name.json').readAsStringSync())
        as Map<String, dynamic>,
  );
}

/// Ticks every match file ("*.json") in [matches] at real time [now],
/// their maps read from [maps]. Each file is written back whole or not at
/// all (a new file renamed over it), and one that fails leaves the others
/// ticking.
List<TickResult> tickFolder(Directory matches, Directory maps, DateTime now) {
  final mapNamed = mapReader(maps);
  final files =
      matches
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final file in files)
      () {
        final name = file.uri.pathSegments.last;
        try {
          final match = matchFromJson(
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
          );
          final ticked = tickMatch(match, mapNamed(match.map), now);
          final temp = File('${file.path}.tmp')
            ..writeAsStringSync(jsonEncode(matchToJson(ticked)), flush: true);
          temp.renameSync(file.path);
          return (
            name: name,
            from: match.state.gameTime,
            to: ticked.state.gameTime,
            error: null,
          );
        } catch (e) {
          return (name: name, from: null, to: null, error: e);
        }
      }(),
  ];
}
