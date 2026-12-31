import 'dart:async' show StreamController;

import 'package:engine/engine.dart';
import 'package:flutter/foundation.dart' show listEquals; // not in material_ui
import 'package:flutter/scheduler.dart' show Ticker; // not in material_ui
import 'package:material_ui/material_ui.dart';

import '../map/player_colors.dart' show playerName;
import 'backend.dart';

/// Runs a game: holds its state and advances it every frame by the real
/// time elapsed × speed. Where the game's truth lives (this app, or a
/// server) is its [backend]'s business. Widgets listen to it and rebuild;
/// the map also listens to [frame], to move on every frame.
class GameController extends ChangeNotifier {
  GameController({
    required this.map,
    required this.playerId,
    // A private field set from a named parameter: callers still write
    // `state:` (Dart drops the underscore for the parameter's name).
    required this._state,
    required TickerProvider vsync,
    this._paused = false, // callers write `paused:`
    this.backend = const LocalBackend(),
  }) {
    _ticker = vsync.createTicker(_onTick)..start();
    backend.start(replace: _replace, notice: _notices.add);
  }

  final GameMap map;

  /// The player at this screen: ours locally, the signed-in one's nation
  /// online.
  final String playerId;

  /// Where the game's truth lives: this app ([LocalBackend]), or a server.
  final GameBackend backend;

  /// Messages for the player from the backend (e.g. an order the server
  /// refused), to show as notes.
  Stream<String> get notices => _notices.stream;
  final _notices = StreamController<String>.broadcast();

  /// A newer state from the backend, in place of ours.
  void _replace(GameState state) {
    _state = state;
    _frame.fire();
    notifyListeners();
  }

  /// Called when the game crosses a story midnight (for the autosave).
  VoidCallback? onStoryMidnight;

  GameState _state;
  GameState get state => _state;

  // What is selected, by id: armies and battles are new objects after every
  // frame, so the id is what stays the same. At most one of the four is set.
  String? _selectedArmyId;
  String? _selectedProvinceId;
  List<String> _selectedGroupIds = const [];
  String? _selectedBattleId;

  /// The selected army: clicked, or the last one left of a selected group
  /// (the others merged into it, or are gone).
  Army? get selectedArmy {
    if (_groupLeft case [final last]) return last;
    return state.armies.where((a) => a.id == _selectedArmyId).firstOrNull;
  }

  /// The selected road battle (from a click on its swords), while it lasts.
  Battle? get selectedBattle =>
      state.battles.where((b) => b.id == _selectedBattleId).firstOrNull;
  MapProvince? get selectedProvince =>
      _selectedProvinceId == null ? null : map.province(_selectedProvinceId!);

  /// The armies of the selected group box (those still alive), to pick one
  /// from; empty if no group is selected, or a single one is left (then it
  /// is the [selectedArmy]).
  List<Army> get selectedGroup {
    final left = _groupLeft;
    return left.length > 1 ? left : const [];
  }

  List<Army> get _groupLeft => [
    for (final a in state.armies)
      if (_selectedGroupIds.contains(a.id)) a,
  ];

  // What the pointer is on, shown in the side panel over the selection:
  // an army's id, a group's ids, a MapProvince, a Road, or null. Armies by
  // id, like the selection.
  Object? _hover;

  /// What the pointer is on: an Army, a group (`List<Army>`), a Battle, a
  /// MapProvince, a Road, or null (also when the hovered armies or battle
  /// are gone).
  Object? get hovered => switch (_hover) {
    String id => state.armies.where((a) => a.id == id).firstOrNull,
    List<String> ids => _armiesOrNull([
      for (final a in state.armies)
        if (ids.contains(a.id)) a,
    ]),
    (battleId: final String id) =>
      state.battles.where((b) => b.id == id).firstOrNull,
    final other => other,
  };

  static List<Army>? _armiesOrNull(List<Army> armies) =>
      armies.isEmpty ? null : armies;

  /// The pointer moved onto [item] (see [hovered]), or off everything.
  void hover(Object? item) {
    final next = switch (item) {
      Army a => a.id,
      List<Army> group => [for (final a in group) a.id],
      Battle b => (battleId: b.id),
      final other => other,
    };
    final same = next is List<String> && _hover is List<String>
        ? listEquals(next, _hover as List<String>)
        : next == _hover;
    if (same) return; // the panel doesn't need to rebuild
    _hover = next;
    notifyListeners();
  }

  /// Selects [province], never ordering a march there (unlike clickOn
  /// while choosing where an army goes), and asks the map to look at it:
  /// for lists, such as the events list.
  void selectProvince(MapProvince province) {
    _choosingMove = false;
    _addingStop = false;
    _selectedProvinceId = province.id;
    _selectedBattleId = null;
    _selectedArmyId = null;
    _selectedGroupIds = const [];
    _look.ask(province.city);
    notifyListeners();
  }

  /// Selects [army] (as a click on it) and asks the map to look at it: for
  /// lists, such as the player's armies.
  void selectArmyFromList(Army army) {
    clickOn(army: army);
    _look.ask(positionOf(army, map));
  }

  /// Fires when a list asks the map to look at a spot ([lookTarget]): the
  /// map glides there if it isn't in view.
  Listenable get lookRequests => _look;
  Point? get lookTarget => _look.target;
  final _look = _Look();

  /// A click on a road battle's swords: while choosing where our selected
  /// army or group goes (Move to, Gather, Add stop, Shift), they march to
  /// the battle's spot (to join it); otherwise the battle is selected, to
  /// see it.
  void clickOnBattle(Battle battle, {bool addStop = false}) {
    final roadId = battle.roadId;
    final choosing = addStop || addingStop || choosingMove || choosingGather;
    if (_oursSelected && choosing && roadId != null) {
      return clickOn(road: map.road(roadId), km: battle.atKm, addStop: addStop);
    }
    _selectedBattleId = battle.id;
    _selectedArmyId = null;
    _selectedProvinceId = null;
    _selectedGroupIds = const [];
    notifyListeners();
  }

  /// A click on a box grouping several armies: selects the group, so the
  /// side panel lists them. One army: same as clickOn(army:).
  void clickOnGroup(List<Army> armies) {
    if (armies.length == 1) return clickOn(army: armies.single);
    _addingStop = false;
    _choosingMove = false;
    _choosingGather = false;
    _selectedGroupIds = [for (final a in armies) a.id];
    _selectedArmyId = null;
    _selectedProvinceId = null;
    _selectedBattleId = null;
    notifyListeners();
  }

  /// Gives [orders] as our player, in turn: the one way our orders reach
  /// the game. Each is applied to our copy at once, then handed to the
  /// [backend] (online, it sends them to the server). Throws, like
  /// [Order.apply], if one isn't allowed: then none is handed on. Once the
  /// match is over, none is given: a notice says so, and it returns false.
  bool _give(List<Order> orders) {
    if (_state.victory != null) {
      _notices.add('The match is over: no more orders');
      return false;
    }
    var next = _state;
    for (final order in orders) {
      next = order.give(next, map, playerId);
    }
    _state = next;
    backend.gave(orders);
    return true;
  }

  /// Raises an army of [men] from the selected province's garrison, and
  /// selects it.
  void raiseArmyFromSelected(int men) {
    final province = selectedProvince;
    if (province == null) return;
    final newId = 'army-${_state.nextArmyNumber}'; // the id it will get
    _choosingMove = false;
    _addingStop = false;
    if (!_give([RaiseArmyOrder(province.id, men)])) return;
    _selectedArmyId = newId;
    _selectedProvinceId = null;
    _selectedBattleId = null;
    _selectedGroupIds = const [];
    notifyListeners();
  }

  /// Moves [men] from the city's garrison into the selected army.
  void reinforceSelected(int men) {
    final army = selectedArmy;
    if (army == null) return;
    _give([ReinforceOrder(army.id, men)]);
    notifyListeners();
  }

  /// Leaves [men] of the selected army in the city's garrison (all of them
  /// disbands it).
  void leaveGarrisonFromSelected(int men) {
    final army = selectedArmy;
    if (army == null) return;
    _give([LeaveGarrisonOrder(army.id, men)]);
    notifyListeners();
  }

  /// Orders [building] (or its repair) in the selected city: started and
  /// paid now if it can be, else queued (see orderBuild). Nothing happens
  /// if it can't be ordered (see buildProblem).
  void buildInSelected(Building building) {
    final province = selectedProvince;
    if (province == null) return;
    if (buildProblem(_state, playerId, province.id, building) != null) return;
    _give([BuildOrder(province.id, building)]);
    notifyListeners();
  }

  /// Takes the [index]th building out of the selected city's queue.
  void cancelQueuedInSelected(int index) {
    final province = selectedProvince;
    if (province == null) return;
    _give([CancelBuildOrder(province.id, index)]);
    notifyListeners();
  }

  /// Sets how many guns the selected city of ours should keep: its factory
  /// makes guns while it has fewer (see setGunTarget).
  void setSelectedCityGunTarget(int guns) {
    final province = selectedProvince;
    if (province == null) return;
    if (_state.provinces[province.id]!.ownerId != playerId) return;
    _give([CityGunTargetOrder(province.id, guns)]);
    notifyListeners();
  }

  /// Moves [guns] of its city's guns into the selected army (see takeGuns).
  void takeGunsIntoSelected(int guns) {
    final army = selectedArmy;
    if (army == null) return;
    _give([TakeGunsOrder(army.id, guns)]);
    notifyListeners();
  }

  /// Leaves [guns] of the selected army's guns in its city (see leaveGuns).
  void leaveGunsFromSelected(int guns) {
    final army = selectedArmy;
    if (army == null) return;
    _give([LeaveGunsOrder(army.id, guns)]);
    notifyListeners();
  }

  /// Pays for the selected city's construction to go faster (see
  /// orderRush). Nothing happens if it can't (see rushProblem).
  void rushSelected(Rush rush) {
    final province = selectedProvince;
    if (province == null) return;
    if (rushProblem(_state, playerId, province.id, rush) != null) return;
    _give([RushOrder(province.id, rush)]);
    notifyListeners();
  }

  /// Pauses (or resumes) recruitment in the selected city.
  void setSelectedRecruitmentPaused(bool paused) {
    final province = selectedProvince;
    if (province == null) return;
    _give([PauseRecruitmentOrder(province.id, paused)]);
    notifyListeners();
  }

  /// Pauses the selected city's railway station, or puts it to work.
  void setSelectedRailwaysPaused(bool paused) {
    final province = selectedProvince;
    if (province == null) return;
    _give([PauseRailwaysOrder(province.id, paused)]);
    notifyListeners();
  }

  /// Has the selected city's railway station convert the track of another
  /// gauge it reaches, or keep it.
  void setSelectedConvertsTrack(bool convert) {
    final province = selectedProvince;
    if (province == null) return;
    _give([ConvertTrackOrder(province.id, convert)]);
    notifyListeners();
  }

  /// Sets the selected army's troop target to [men] (null: it no longer
  /// refills), if it is ours.
  void setSelectedTroopTarget(int? men) {
    final army = selectedArmy;
    if (army == null || army.ownerId != playerId) return;
    _give([TroopTargetOrder(army.id, men)]);
    notifyListeners();
  }

  /// Sets the selected army's gun target to [guns] (null: it neither takes
  /// nor leaves guns), if it is ours.
  void setSelectedArmyGunTarget(int? guns) {
    final army = selectedArmy;
    if (army == null || army.ownerId != playerId) return;
    _give([ArmyGunTargetOrder(army.id, guns)]);
    notifyListeners();
  }

  /// Halts the selected army where it is, if it is ours.
  void stopSelected() {
    final army = selectedArmy;
    if (army == null || army.ownerId != playerId) return;
    _give([StopOrder(army.id)]);
    notifyListeners();
  }

  /// Whether [army] is ours and can be split where it is: standing still,
  /// out of any battle.
  bool canSplit(Army army) =>
      army.ownerId == playerId &&
      !army.moving &&
      battleOf(_state, army) == null;

  /// Splits [men] and [guns] off the selected army into a new one (see
  /// splitArmy), and selects the new one.
  void splitSelected(int men, int guns) {
    final army = selectedArmy;
    if (army == null || !canSplit(army)) return;
    final newId = 'army-${_state.nextArmyNumber}'; // the id it will get
    if (!_give([SplitOrder(army.id, men, guns)])) return;
    clickOn(army: _state.armies.firstWhere((a) => a.id == newId));
  }

  /// Our armies that [army] of ours can merge with, where it stands.
  List<Army> mergeableWith(Army army) => [
    for (final a in _state.armies)
      if (a.id != army.id && whyNotMerge(_state, map, [army, a]) == null) a,
  ];

  /// Merges [armies] of ours into one (see mergeArmies), and selects it.
  /// Nothing happens if they can't (see whyNotMerge).
  void merge(List<Army> armies) {
    if (armies.any((a) => a.ownerId != playerId)) return;
    if (whyNotMerge(_state, map, armies) != null) return;
    final into = mergedArmy(armies).id;
    _give([
      MergeOrder([for (final a in armies) a.id]),
    ]);
    clickOn(army: _state.armies.firstWhere((a) => a.id == into));
  }

  /// Our selected armies: the selected army, or the selected group.
  List<Army> get _ourSelectedArmies => [
    for (final a in [?selectedArmy, ...selectedGroup])
      if (a.ownerId == playerId) a,
  ];

  /// Whether the selected army, or every army of the selected group, is on
  /// a forced march.
  bool get selectedForced {
    final armies = _ourSelectedArmies;
    return armies.isNotEmpty && armies.every((a) => a.forcedMarch);
  }

  /// Puts the selected army (or group) on a forced march, or back to a
  /// normal one if it already is (key F). Armies too tired to start one
  /// stay as they are.
  void toggleForcedMarch() {
    final armies = _ourSelectedArmies;
    if (armies.isEmpty) return;
    final on = !selectedForced;
    _give([for (final a in armies) ForcedMarchOrder(a.id, on)]);
    notifyListeners();
  }

  /// The fire mode of our selected army, or of the selected group if all
  /// its armies share one; null if they don't, or nothing of ours is
  /// selected.
  FireMode? get selectedFireMode {
    final armies = _ourSelectedArmies;
    if (armies.isEmpty) return null;
    final mode = armies.first.fireMode;
    return armies.every((a) => a.fireMode == mode) ? mode : null;
  }

  /// Sets the fire mode of our selected army, or of every army of the
  /// selected group, to [mode].
  void setSelectedFireMode(FireMode mode) {
    final armies = _ourSelectedArmies;
    if (armies.isEmpty) return;
    _give([for (final a in armies) FireModeOrder(a.id, mode)]);
    notifyListeners();
  }

  /// Whether one of our armies, or a group of ours, is selected.
  bool get _oursSelected =>
      selectedArmy?.ownerId == playerId ||
      (selectedGroup.isNotEmpty && selectedGroup.first.ownerId == playerId);

  /// Whether a click on a city or a road spot adds a stop to the selected
  /// army's (or group's) route, instead of selecting it: the "Add stop"
  /// button's mode. It lasts while that army or group stays selected.
  bool get addingStop => _addingStop && _oursSelected;
  bool _addingStop = false;
  void toggleAddingStop() {
    _addingStop = !addingStop;
    if (_addingStop) {
      _choosingGather = false;
      _circling = false;
      _choosingMove = false;
      _choosingBombard = false;
    }
    notifyListeners();
  }

  /// Whether the next click on a city or a road spot sends the selected
  /// army (or group) there: the "Move to" button's mode (key M). It ends
  /// with that order, which leaves the army selected, or with Esc.
  bool get choosingMove => _choosingMove && _oursSelected;
  bool _choosingMove = false;
  void toggleChoosingMove() {
    _choosingMove = !choosingMove;
    if (_choosingMove) {
      _choosingGather = false;
      _circling = false;
      _addingStop = false;
      _choosingBombard = false;
    }
    notifyListeners();
  }

  /// Whether the next click on a city or a road spot sends the selected
  /// group there to merge into one army: the "Gather" button's mode (key
  /// G). It ends with that order, or with Esc.
  bool get choosingGather =>
      _choosingGather && _oursSelected && selectedGroup.length > 1;
  bool _choosingGather = false;
  void toggleChoosingGather() {
    final on = !choosingGather;
    _choosingGather = on && _oursSelected && selectedGroup.length > 1;
    if (_choosingGather) {
      _circling = false;
      _choosingMove = false;
      _addingStop = false;
      _choosingBombard = false;
    }
    notifyListeners();
  }

  /// Whether [province] is a city where armies of ours sent to gather would
  /// have to fight.
  bool hostileAt(MapProvince province) =>
      hasEnemiesIn(_state, province.id, playerId);

  /// Whether the next drag on the map draws a loop around armies to select
  /// them: the map's "Select several" button's mode (Shift+drag does it
  /// without). It ends with that loop, a click, or Esc.
  bool get circling => _circling;
  bool _circling = false;
  void toggleCircling() {
    _circling = !_circling;
    if (_circling) {
      _choosingGather = false;
      _choosingMove = false;
      _addingStop = false;
      _choosingBombard = false;
    }
    notifyListeners();
  }

  /// A loop was drawn around [armies]: ours in it are selected. None: the
  /// selection stays.
  void circle(List<Army> armies) {
    _circling = false;
    _choosingBombard = false;
    final ours = [
      for (final a in armies)
        if (a.ownerId == playerId) a,
    ];
    if (ours.isEmpty) return notifyListeners();
    clickOnGroup(ours);
  }

  /// Whether the next click on an enemy army, or on a city with a hostile
  /// garrison, picks what the selected army (or group) bombards: the
  /// "Bombard" button's mode. The pick asks for the distance (see
  /// [pendingBombard]); Esc cancels.
  bool get choosingBombard => _choosingBombard && _oursSelected;
  bool _choosingBombard = false;
  void toggleChoosingBombard() {
    _choosingBombard = !choosingBombard;
    if (_choosingBombard) {
      _choosingGather = false;
      _circling = false;
      _choosingMove = false;
      _addingStop = false;
    }
    notifyListeners();
  }

  /// The target just picked to bombard, waiting for its distance (the map
  /// screen asks for it): then [bombardSelected], or [cancelBombard].
  BombardTarget? get pendingBombard => _pendingBombard;
  BombardTarget? _pendingBombard;

  /// Our selected armies with guns: those a bombard order is for.
  List<Army> get selectedGunners => [
    for (final a in _ourSelectedArmies)
      if (a.guns > 0) a,
  ];

  /// What [target] is, for people: "Midvale", or "Eastholm's 1st Army".
  String bombardTargetName(BombardTarget target) {
    final armyId = target.armyId;
    if (armyId == null) return map.province(target.provinceId).name;
    final army = _state.armies.where((a) => a.id == armyId).firstOrNull;
    if (army == null) return 'an army';
    return "${playerName(_state, army.ownerId)}'s ${army.name}";
  }

  /// How far the nearest of [selectedGunners] is from [target] now, in
  /// km; null if there is none, or the target is gone.
  double? bombardDistance(BombardTarget target) {
    final at = bombardSpot(_state, map, target);
    if (at == null) return null;
    double? best;
    for (final a in selectedGunners) {
      final km = positionOf(a, map).distanceTo(at);
      if (best == null || km < best) best = km;
    }
    return best;
  }

  /// [target]'s cover now (see coverOf): a garrison, or an army standing
  /// in a city, has the city's; an army on a road its trenches' (none
  /// while marching).
  double bombardCover(BombardTarget target) {
    final armyId = target.armyId;
    if (armyId == null) return coverOf(_state, map, target.provinceId);
    final army = _state.armies.where((a) => a.id == armyId).firstOrNull;
    if (army == null) return 1;
    if (army.roadId != null) return trenchCover(army);
    return coverOf(_state, map, army.provinceId);
  }

  /// The farthest [target] can be bombarded from, in km.
  double farthestBombardOf(BombardTarget target) =>
      farthestBombard(_state, map, target);

  /// Where each of our armies would bombard [target] from, if ordered from
  /// so many km away (see bombardFrom), as the match is now.
  BombardSpotOf bombardSpotOf(BombardTarget target) {
    final now = _state;
    return (army, km) => bombardFrom(now, map, army, target, km);
  }

  /// Every selected army of ours with guns sent to bombard
  /// [pendingBombard] from [km] away (see orderBombard).
  void bombardSelected(double km) {
    final target = _pendingBombard;
    _pendingBombard = null;
    if (target != null && bombardSpot(_state, map, target) != null) {
      _give([for (final a in selectedGunners) BombardOrder(a.id, target, km)]);
    }
    notifyListeners();
  }

  /// The distance was not given: no bombard order.
  void cancelBombard() {
    _pendingBombard = null;
    notifyListeners();
  }

  /// Esc: ends the Move to, Gather, Add stop, Bombard or Select several mode
  /// if one is on; otherwise clears the selection.
  void escape() {
    if (choosingMove ||
        choosingGather ||
        addingStop ||
        choosingBombard ||
        circling) {
      _choosingGather = false;
      _circling = false;
      _choosingMove = false;
      _addingStop = false;
      _choosingBombard = false;
      return notifyListeners();
    }
    clickOn();
  }

  /// A click on the map: on [army], on [province], on [road] at [km] from
  /// its provinceA end, or on nothing. It selects what it is on, except
  /// while choosing where the selected army (or group) of ours goes: in
  /// the Move to mode it is sent there; in the Add stop mode, or with
  /// [addStop] (Shift held), that spot is added as a stop at the end of
  /// its route. Either way it stays selected, so its new route shows.
  void clickOn({
    Army? army,
    MapProvince? province,
    Road? road,
    double? km,
    bool addStop = false,
  }) {
    // Choosing what to bombard: an enemy army, or a hostile garrison.
    if (choosingBombard) {
      final target = _bombardTargetAt(army: army, province: province);
      if (target != null) {
        _pendingBombard = target;
        _choosingBombard = false;
        notifyListeners();
        return;
      }
    }
    final adding = addStop || addingStop;
    final mine = selectedArmy?.ownerId == playerId ? selectedArmy : null;
    final ours = mine != null
        ? [mine]
        : _oursSelected
        ? selectedGroup
        : const <Army>[];
    if (army == null &&
        ours.isNotEmpty &&
        (adding || choosingMove || choosingGather)) {
      final orders = choosingGather
          ? _gatherOrders(ours, province: province, road: road, km: km)
          : _moveOrders(
              ours,
              province: province,
              road: road,
              km: km,
              addStop: adding,
            );
      if (orders != null) {
        _give(orders);
        _choosingMove = false; // done; an Add stop mode goes on
        _choosingGather = false;
        notifyListeners();
        return;
      }
    }
    // Anything else selects what was clicked, which ends the modes.
    _choosingMove = false;
    _choosingGather = false;
    _addingStop = false;
    _choosingBombard = false;
    _selectedGroupIds = const [];
    _selectedArmyId = army?.id; // any army (an enemy's only to read it)
    _selectedProvinceId = army == null ? province?.id : null;
    _selectedBattleId = null;
    notifyListeners();
  }

  /// What a click on [army] or [province] picks to bombard: another
  /// player's army, or a city whose garrison is hostile and has men; null
  /// for anything else.
  BombardTarget? _bombardTargetAt({Army? army, MapProvince? province}) {
    if (army != null) {
      return army.ownerId == playerId
          ? null
          : BombardTarget(armyId: army.id, provinceId: army.provinceId);
    }
    if (province == null) return null;
    final p = _state.provinces[province.id]!;
    if (garrisonSide(p) == playerId || troopCount(p.garrison) == 0) {
      return null;
    }
    return BombardTarget(provinceId: province.id);
  }

  /// [armies] as they would be if sent to [province], or to [road] at [km]
  /// from its provinceA end: for the preview while they are dragged. Empty
  /// if that gives no order (not ours, nothing there).
  List<Army> plannedMoves(
    List<Army> armies, {
    MapProvince? province,
    Road? road,
    double? km,
    bool addStop = false,
  }) {
    final orders = _moveOrders(
      armies,
      province: province,
      road: road,
      km: km,
      addStop: addStop || addingStop,
    );
    if (orders == null) return const [];
    // Applied to a copy only: a preview, not given
    var next = _state;
    for (final order in orders) {
      next = order.apply(next, map, playerId);
    }
    final ids = {for (final a in armies) a.id};
    return [
      for (final a in next.armies)
        if (ids.contains(a.id)) a,
    ];
  }

  /// Dragged [armies] (one, or a group box's) dropped on [province], or on
  /// [road] at [km]: each sent there by its own fastest route; the order
  /// done, they are selected (the army, or the group), so their routes
  /// show. With [addStop] (Shift held), that spot
  /// is added as a stop at the end of each one's route instead. Nothing
  /// happens if that gives no order.
  void dropArmies(
    List<Army> armies, {
    MapProvince? province,
    Road? road,
    double? km,
    bool addStop = false,
  }) {
    final orders = _moveOrders(
      armies,
      province: province,
      road: road,
      km: km,
      addStop: addStop || addingStop,
    );
    if (orders == null) return;
    _give(orders);
    _selectedArmyId = armies.length == 1 ? armies.single.id : null;
    _selectedGroupIds = armies.length == 1
        ? const []
        : [for (final a in armies) a.id];
    _selectedProvinceId = null;
    _selectedBattleId = null;
    _choosingMove = false;
    notifyListeners();
  }

  /// The order sending [armies] of ours to gather in [province], or on
  /// [road] at [km]; null if there is no such order.
  List<Order>? _gatherOrders(
    List<Army> armies, {
    MapProvince? province,
    Road? road,
    double? km,
  }) {
    if (province == null && (road == null || km == null)) return null;
    return [
      GatherOrder(
        [for (final a in armies) a.id],
        province != null
            ? Waypoint.city(province.id)
            : Waypoint.onRoad(road!.id, km!),
      ),
    ];
  }

  /// The orders sending each of [armies] to [province] or to [road] at
  /// [km] (with [addStop]: adding it as a stop at the end of each one's
  /// route); null if there is no such order.
  List<Order>? _moveOrders(
    List<Army> armies, {
    MapProvince? province,
    Road? road,
    double? km,
    bool addStop = false,
  }) {
    if (armies.any((a) => a.ownerId != playerId)) return null;
    if (province == null && (road == null || km == null)) return null;
    final stop = province != null
        ? Waypoint.city(province.id)
        : Waypoint.onRoad(road!.id, km!);
    return [
      for (final a in armies)
        addStop
            ? AddStopOrder(a.id, stop)
            : province != null
            ? MarchOrder(a.id, province.id)
            : MarchToOrder(a.id, road!.id, km!),
    ];
  }

  /// Speeds on offer. 1× is real time, 24× a story day per real hour;
  /// 24000× is for developers (a story day in 3.6 s), hidden later.
  static const speeds = [1, 24, 240, 1440, 24000];

  /// The speed the player picked (one of [speeds]), at first the one
  /// chosen for the game; when the backend has the clock (online), the
  /// match's own speed instead.
  late int _speed = speeds.firstWhere(
    (s) => s == _state.settings.speed,
    orElse: () => defaultSpeed,
  );
  double get speed =>
      backend.controlsTime ? _speed.toDouble() : _state.settings.speed;
  set speed(num value) {
    if (!backend.controlsTime) return;
    _speed = value.toInt();
    notifyListeners(); // the speed selector shows the new value
  }

  /// Paused by the player; never when the backend has the clock.
  bool _paused;
  bool get paused => backend.controlsTime && _paused;
  void togglePause() {
    if (!backend.controlsTime) return;
    _paused = !_paused;
    notifyListeners();
  }

  /// A longer gap between two frames (window minimised, debugger stop)
  /// counts as this much, so the game never jumps ahead.
  static const maxFrame = Duration(milliseconds: 250);

  /// Fires on every frame the game moves: for the map, which must move
  /// smoothly. The controller itself (its listeners) fires at once on
  /// every action, but for the passing of time only every [slowRefresh]:
  /// enough for the panel, the stocks and the clock, and much lighter.
  Listenable get frame => _frame;
  final _frame = _Frame();

  /// How often, in real time, the passing of time notifies the
  /// controller's listeners.
  static const slowRefresh = Duration(seconds: 1);

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero; // ticker time of the previous frame
  Duration _lastSlow = Duration.zero; // ticker time of the last slow notify

  /// Called by Flutter once per frame (about 60 times a second).
  void _onTick(Duration now) {
    var real = now - _lastTick;
    _lastTick = now;
    if (paused) return;
    if (real > maxFrame) real = maxFrame;
    final from = _state.gameTime;
    _state = advance(_state, map, real * speed);
    // Every few story hours, the bots look at the game and give orders
    // (online, the server runs them).
    if (backend.runsBots && botsDue(from, _state.gameTime)) {
      _state = runBots(_state, map);
    }
    // A new story day: the autosave.
    if (!nextMidnight(from).isAfter(_state.gameTime)) onStoryMidnight?.call();
    _frame.fire();
    if (now - _lastSlow >= slowRefresh) {
      _lastSlow = now;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ticker.dispose(); // stop being called every frame
    backend.dispose();
    _notices.close();
    _frame.dispose();
    _look.dispose();
    super.dispose();
  }
}

/// A notifier the controller fires itself (notifyListeners is protected).
class _Frame extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// The last spot a list asked the map to look at; fires on every ask,
/// even for the same spot again.
class _Look extends ChangeNotifier {
  Point? target;
  void ask(Point spot) {
    target = spot;
    notifyListeners();
  }
}
