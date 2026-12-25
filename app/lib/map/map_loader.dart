import 'dart:convert';

import 'package:engine/engine.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Loads a map shipped with the app, from assets/maps/[name].json.
Future<GameMap> loadMap(String name) async {
  final text = await rootBundle.loadString('assets/maps/$name.json');
  return GameMap.fromJson(jsonDecode(text) as Map<String, dynamic>);
}
