/// The OpenProvinces rules: pure Dart, no Flutter, no database, no network.
///
/// Used by the app (local games) and later by the server (online games).
/// Everything the engine offers is exported from this file; the code itself
/// lives in `src/`.
library;

export 'src/bots/bot.dart';
export 'src/model/events.dart';
export 'src/model/game_map.dart';
export 'src/model/game_state.dart';
export 'src/model/match_settings.dart';
export 'src/model/match_state.dart';
export 'src/model/save.dart';
export 'src/rules/advance.dart';
export 'src/rules/armies.dart';
export 'src/rules/battle.dart';
export 'src/rules/buildings.dart';
export 'src/rules/capture.dart';
export 'src/rules/economy.dart';
export 'src/rules/forced_march.dart';
export 'src/rules/gather.dart';
export 'src/rules/guns.dart';
export 'src/rules/heights.dart';
export 'src/rules/high_ground.dart';
export 'src/rules/history.dart';
export 'src/rules/luck.dart';
export 'src/rules/merge.dart';
export 'src/rules/morale.dart';
export 'src/rules/movement.dart';
export 'src/rules/new_game.dart';
export 'src/rules/order.dart';
export 'src/rules/orders.dart';
export 'src/rules/pathfinding.dart';
export 'src/rules/points.dart';
export 'src/rules/position.dart';
export 'src/rules/rail_links.dart';
export 'src/rules/railways.dart';
export 'src/rules/range_fire.dart';
export 'src/rules/recruitment.dart';
export 'src/rules/road_control.dart';
export 'src/rules/road_meetings.dart';
export 'src/rules/trains.dart';
export 'src/rules/trenches.dart';
export 'src/rules/upkeep.dart';
export 'src/rules/victory.dart';
