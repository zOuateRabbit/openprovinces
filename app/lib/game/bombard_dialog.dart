import 'package:engine/engine.dart';
import 'package:material_ui/material_ui.dart';

import '../map/details.dart' show coverNote, formatMen;

/// Asks from how far [gunners] (our armies with guns) should bombard
/// [targetName], now [nowKm] away, behind [cover]: a slider from 0 to just
/// under the guns' range, starting at [initialKm], showing the share of
/// full damage and the men a day they would kill there. Returns the
/// distance in km, or null if cancelled.
Future<double?> showBombardDialog(
  BuildContext context, {
  required String targetName,
  required List<Army> gunners,
  required double initialKm,
  double? nowKm,
  double cover = 1,
}) => showDialog<double>(
  context: context,
  builder: (context) => BombardDialog(
    targetName: targetName,
    gunners: gunners,
    initialKm: initialKm,
    nowKm: nowKm,
    cover: cover,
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
    this.cover = 1,
  });

  final String targetName;
  final List<Army> gunners;
  final double initialKm;
  final double? nowKm;
  final double cover; // the target's: range fire is divided by it

  /// The farthest it can be asked for: beyond, the guns do nothing.
  static const maxKm = gunRangeKm - 0.5;

  @override
  State<BombardDialog> createState() => _BombardDialogState();
}

class _BombardDialogState extends State<BombardDialog> {
  late double _km = widget.initialKm.clamp(0.0, BombardDialog.maxKm);

  @override
  Widget build(BuildContext context) {
    final guns = widget.gunners.fold(0, (n, a) => n + a.guns);
    final perDay = widget.gunners.fold(
      0.0,
      (sum, a) =>
          sum + rangeDamageAt(a.guns, a.morale, _km, cover: widget.cover),
    );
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
            max: BombardDialog.maxKm,
            divisions: (BombardDialog.maxKm * 2).round(), // half km steps
            label: '${_km.toStringAsFixed(1)} km',
            onChanged: (km) => setState(() => _km = km),
          ),
          Text(
            '${_km.toStringAsFixed(1)} km · '
            '${(rangeFactor(_km) * 100).round()} % damage · '
            '~${formatMen(perDay.round())} men a day ($guns guns)',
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
