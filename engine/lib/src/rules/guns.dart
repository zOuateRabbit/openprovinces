import 'dart:math' as math;

import '../model/events.dart';
import '../model/game_state.dart';
import '../model/match_state.dart';
import 'buildings.dart';

/// What one gun costs, from the national stock. (placeholders)
const gunCost = {Resource.money: 2000.0, Resource.materials: 3000.0};

/// How long a factory at [level] takes to make one gun: 12 h at level 1,
/// each level twice as fast (6 h, then 3 h at level 3). (placeholders)
Duration gunTime(int level) =>
    Duration(minutes: 12 * 60 ~/ math.pow(2, math.max(0, level - 1)));

/// The share of a city's guns its new owner takes when it changes hands
/// (captured, or rebelled); the rest are lost. (placeholder)
const capturedGunShare = 0.5;

/// The guns [province]'s new owner takes: [capturedGunShare] of them,
/// rounded down.
int capturedGuns(ProvinceState province) =>
    (province.guns * capturedGunShare).floor();

/// [state] with [provinceId]'s gun target set to [guns] by its owner,
/// [playerId]: its factory makes guns while the city has fewer (see
/// [makeGuns]), starting at once if it can. A gun being made goes on even
/// if the target is lowered (it is paid). Throws a StateError if the city
/// isn't theirs, an ArgumentError if [guns] is below 0.
GameState setGunTarget(
  GameState state,
  String playerId,
  String provinceId,
  int guns,
) {
  final province = state.provinces[provinceId];
  if (province == null) throw ArgumentError('No province $provinceId');
  if (province.ownerId != playerId) throw StateError('Not your province');
  if (guns < 0) throw ArgumentError('A gun target of $guns');
  return makeGuns(
    state.copyWith(
      provinces: {
        ...state.provinces,
        provinceId: province.copyWith(targetGuns: guns),
      },
    ),
  );
}

/// How far [provinceId]'s gun being made is, from 0 to 1; null if it is
/// making none.
double? gunProgress(GameState state, String provinceId) {
  final gun = state.provinces[provinceId]?.makingGun;
  if (gun == null) return null;
  final total = gun.readyAt.difference(gun.startedAt).inMicroseconds;
  if (total <= 0) return 1;
  final done = state.gameTime.difference(gun.startedAt).inMicroseconds;
  return (done / total).clamp(0.0, 1.0);
}

/// [state] with every city's factory making guns up to the current story
/// time. A gun done by now joins the city's guns (with an event when that
/// brings the city to its target). Then, while the city has fewer guns
/// than its target, its factory works and its owner's stock can pay
/// [gunCost], the next gun starts, paid then: when the gun before was done
/// (so none is lost between two advances), or now if none was being made.
/// It takes [gunTime] at the factory's level.
GameState makeGuns(GameState state) {
  final now = state.gameTime;
  var next = state;
  for (final id in state.provinces.keys) {
    var from = now; // when the next gun may start
    while (true) {
      final p = next.provinces[id]!;
      final owner = p.ownerId;
      final gun = p.makingGun;
      if (gun != null) {
        if (gun.readyAt.isAfter(now)) break; // still being made
        // Done: into the city.
        next = _withProvince(
          next,
          id,
          p.copyWith(guns: p.guns + 1).withMakingGun(null),
        );
        if (owner != null && p.guns + 1 == p.targetGuns) {
          next = next.withEvents([
            GunTargetReached(gun.readyAt, id, owner, p.targetGuns),
          ]);
        }
        from = gun.readyAt;
        continue;
      }
      if (owner == null ||
          p.guns >= p.targetGuns ||
          !p.works(Building.factory) ||
          !canPay(next, owner, gunCost)) {
        break;
      }
      final time = gunTime(p.levelOf(Building.factory));
      next = _withProvince(
        next.copyWith(
          stocks: {
            ...next.stocks,
            owner: {
              for (final r in Resource.values)
                r: next.stockOf(owner, r) - (gunCost[r] ?? 0),
            },
          },
        ),
        id,
        p.withMakingGun(MakingGun(from, from.add(time))),
      );
    }
  }
  return next;
}

/// [state] with [province] as [id]'s state.
GameState _withProvince(GameState state, String id, ProvinceState province) =>
    state.copyWith(provinces: {...state.provinces, id: province});

/// What a gun is worth in a battle's strength, in men: an army's (or a
/// garrison's) strength is (men + guns × this) × morale. (placeholder)
const gunWorth = 100;

/// Materials a gun uses in shells per story day of firing, in a battle or
/// a barrage. (placeholder)
const shellsPerDay = 100.0;

/// [state] with [playerId] paying the shells [guns] guns fire over
/// [duration], from their materials, and the share of them paid: 1, or
/// less when the stock ran short (it pays what it has). The guns fire at
/// that share. A neutral side (no player) has no stock: its guns fire free.
(GameState, double) payShells(
  GameState state,
  String playerId,
  int guns,
  Duration duration,
) {
  final days = duration.inMicroseconds / Duration.microsecondsPerDay;
  final needed = guns * shellsPerDay * days;
  if (needed <= 0) return (state, 1.0);
  if (!state.players.any((p) => p.id == playerId)) return (state, 1.0);
  final stock = state.stockOf(playerId, Resource.materials);
  final paid = math.min(stock, needed);
  final next = state.copyWith(
    stocks: {
      ...state.stocks,
      playerId: {...?state.stocks[playerId], Resource.materials: stock - paid},
    },
  );
  return (next, paid / needed);
}

/// How fast guns march, in km per story day on a normal road: an army with
/// guns marches at this pace (slower than infantry). (placeholder)
const gunSpeedKmPerDay = 15.0;

/// [guns] (with [wear], the fraction of a gun lost before) after a troop
/// of [men] men loses [lost] of them: it loses the same share of its guns,
/// the fractions adding up in the wear until they make a whole gun. A troop
/// with no men left has no guns left.
({int guns, double wear}) gunsAfterLosses(
  int guns,
  double wear,
  int men,
  int lost,
) {
  if (guns == 0) return (guns: 0, wear: 0);
  if (lost >= men) return (guns: 0, wear: 0);
  final exact = guns * lost / men + wear;
  final whole = exact.floor();
  return (guns: guns - whole, wear: exact - whole);
}

/// [state] with [guns] of the city's guns taken into army [armyId], which
/// stands in one of [playerId]'s cities, not fighting. Its gun target (if
/// it has one) becomes its new number of guns, or it would leave them.
GameState takeGuns(GameState state, String playerId, String armyId, int guns) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkGuns(guns, province.guns, 'the city');
  return _moveGuns(state, army, province, guns);
}

/// [state] with [guns] of army [armyId]'s guns left in the city it stands
/// in, one of [playerId]'s. Its gun target (if it has one) becomes its new
/// number of guns, or it would take them back.
GameState leaveGuns(GameState state, String playerId, String armyId, int guns) {
  final (army, province) = _armyInOwnCity(state, playerId, armyId);
  _checkGuns(guns, army.guns, 'the army');
  return _moveGuns(state, army, province, -guns);
}

/// [state] with [guns] guns moved from [province]'s city into [army] (out
/// of it if negative), its gun target (if any) following.
GameState _moveGuns(
  GameState state,
  Army army,
  ProvinceState province,
  int guns,
) => state.copyWith(
  armies: [
    for (final a in state.armies)
      a.id == army.id
          ? a
                .copyWith(guns: a.guns + guns)
                .withGunTarget(a.targetGuns == null ? null : a.guns + guns)
          : a,
  ],
  provinces: {
    ...state.provinces,
    army.provinceId: province.copyWith(guns: province.guns - guns),
  },
);

/// Army [armyId] of [playerId], standing in one of [playerId]'s cities, and
/// that city's province state.
(Army, ProvinceState) _armyInOwnCity(
  GameState state,
  String playerId,
  String armyId,
) {
  final army = state.armies.firstWhere(
    (a) => a.id == armyId,
    orElse: () => throw ArgumentError('No army $armyId'),
  );
  if (army.ownerId != playerId) {
    throw StateError('Army $armyId does not belong to $playerId');
  }
  final province = state.provinces[army.provinceId]!;
  if (army.roadId != null || province.ownerId != playerId) {
    throw StateError('Army $armyId is not in one of your cities');
  }
  return (army, province);
}

/// Throws unless 0 < [guns] <= [available].
void _checkGuns(int guns, int available, String from) {
  if (guns <= 0 || guns > available) {
    throw StateError('Cannot move $guns guns: $from has $available');
  }
}
