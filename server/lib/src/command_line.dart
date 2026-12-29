import 'dart:convert';
import 'dart:io';

import 'package:engine/engine.dart';
import 'package:postgres/postgres.dart';

import 'database.dart';

/// The maps folder when `--maps` isn't given: the app's, seen from server/.
const defaultMaps = '../app/assets/maps';

/// The value after [option] in [args] (both taken out of it), [fallback]
/// if it isn't there, or null if it is there without a value.
String? takeOption(List<String> args, String option, String fallback) {
  final at = args.indexOf(option);
  if (at < 0) return fallback;
  if (at + 1 >= args.length) return null;
  final value = args[at + 1];
  args.removeRange(at, at + 2);
  return value;
}

/// Whether [flag] is in [args] (taken out of it).
bool takeFlag(List<String> args, String flag) => args.remove(flag);

/// A connection to the database named by [databaseUrlVariable], or null
/// (said on stderr) if that variable isn't set.
Future<Connection?> openDatabase() async {
  final url = Platform.environment[databaseUrlVariable];
  if (url == null || url.isEmpty) {
    stderr.writeln('Set $databaseUrlVariable to the database URL');
    return null;
  }
  return Connection.openFromUrl(url);
}

/// The order written as JSON in [text] (see [Order.fromJson]); a
/// FormatException saying what's wrong if it isn't one.
Order readOrder(String text) {
  final json = jsonDecode(text);
  if (json is! Map<String, dynamic>) {
    throw const FormatException('An order is a JSON object: {"kind": ...}');
  }
  return Order.fromJson(json);
}

/// "1914-06-03 08:12", a story time.
String storyTime(DateTime t) =>
    t.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
