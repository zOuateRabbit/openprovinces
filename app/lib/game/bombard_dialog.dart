import 'dart:math' as math;

import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show coverNote, formatMen;
import 'resource_bar.dart' show ShellsOutlook, enoughShells, shellsNote;

/// Asks from how far [gunners] (our armies with guns) should bombard
/// [targetName], now [nowKm] away, behind [cover]: a slider from 0 to
/// [maxKm], starting at [initialKm], showing the share of full damage and
/// the men a day they would kill from where [spotOf] says they would stand
/// (null: that far, at the target's height), at the strength [shells] pays.
/// Returns the distance in km, or null if cancelled.
Future<double?> showBombardDialog(
  BuildContext context, {
  required String targetName,
  required List<Army> gunners,
  required double initialKm,
  double? nowKm,
  double maxKm = BombardDialog.flatMaxKm,
  BombardSpotOf? spotOf,
  double cover = 1,
  ShellsOutlook shells = enoughShells,
}) => showDialog<double>(
  context: context,
  builder: (context) => BombardDialog(
    targetName: targetName,
    gunners: gunners,
    initialKm: initialKm,
    nowKm: nowKm,
    maxKm: maxKm,
    spotOf: spotOf,
    cover: cover,
    shells: shells,
  ),
);

/// The Bombard popup (see [showBombardDialog]).
class BombardDialog extends StatefulWidget {
  const BombardDialog({
    super.key,
    required this.targetName,
    required this.gunners,
    required this.initialKm,
    this.nowKm,
    this.maxKm = flatMaxKm,
    this.spotOf,
    this.cover = 1,
    this.shells = enoughShells,
  });

  final String targetName;
  final List<Army> gunners;
  final double initialKm;
  final double? nowKm;

  /// The farthest it can be asked for: beyond, the guns do nothing.
  final double maxKm;
  final BombardSpotOf? spotOf; // where each army would really stand
  final double cover; // the target's: range fire is divided by it
  final ShellsOutlook shells; // what the materials pay

  /// [maxKm] where all is at one height.
  static const flatMaxKm = gunRangeKm - bombardMarginKm;

  @override
  State<BombardDialog> createState() => _BombardDialogState();
}

class _BombardDialogState extends State<BombardDialog> {
  late double _km = widget.initialKm.clamp(0.0, widget.maxKm);

  /// Where [army] would stand, ordered from [_km] away.
  ({double km, double range}) _spot(Army army) =>
      widget.spotOf?.call(army, _km) ?? (km: _km, range: gunRangeKm);

  @override
  Widget build(BuildContext context) {
    final guns = widget.gunners.fold(0, (n, a) => n + a.guns);
    final spots = [for (final a in widget.gunners) (a, _spot(a))];
    // The men a day all of them kill from their spots, and right by it.
    var there = 0.0;
    var close = 0.0;
    for (final (a, spot) in spots) {
      there += rangeDamageAt(
        a.guns,
        a.morale,
        spot.km,
        cover: widget.cover,
        range: spot.range,
      );
      close += rangeDamageAt(a.guns, a.morale, 0, cover: widget.cover);
    }
    final perDay = there * widget.shells.share;
    final damage = close == 0 ? 0 : (there / close * 100).round();
    // Already closer, or no spot that far is high enough.
    final closer = spots.map((x) => x.$2.km).where((km) => km < _km - 0.05);
    final shells = shellsNote(widget.shells);
    final hint = Theme.of(context).textTheme.bodySmall;
    final now = widget.nowKm;
    return AlertDialog(
      title: Text('Bombard ${widget.targetName}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'From how far? Closer hits harder, but the enemy can reach '
            'you more easily.',
            style: hint,
          ),
          if (now != null)
            Text('Now ${now.toStringAsFixed(1)} km away.', style: hint),
          if (coverNote(widget.cover) case final note when note.isNotEmpty)
            Text('Behind its walls: $note.', style: hint),
          Slider(
            value: _km,
            max: widget.maxKm,
            divisions: math.max(1, (widget.maxKm * 2).round()), // half km steps
            label: '${_km.toStringAsFixed(1)} km',
            onChanged: (km) => setState(() => _km = km),
          ),
          Text(
            '${_km.toStringAsFixed(1)} km · '
            '$damage % damage · '
            '~${formatMen(perDay.round())} men a day ($guns guns)',
          ),
          if (closer.isNotEmpty)
            Text(
              '${closer.length == spots.length ? 'They' : 'Some'} would fire '
              'from ${closer.reduce(math.min).toStringAsFixed(1)} km: already '
              'closer, or the ground farther off is too low.',
              style: hint,
            ),
          if (shells.isNotEmpty)
            Text(
              'Short of materials: $shells.',
              style: hint?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _km),
          child: const Text('Bombard'),
        ),
      ],
    );
  }
}
