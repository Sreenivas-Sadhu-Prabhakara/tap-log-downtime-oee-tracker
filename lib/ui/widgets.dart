import 'package:flutter/material.dart';

import '../domain/format.dart';
import '../domain/model.dart';
import '../domain/oee.dart';
import '../domain/reasons.dart';
import 'theme.dart';

/// What a machine is doing right now, in words and a colour.
({String label, Color color}) machineStatus(
  Plant plant,
  String machineId,
  DateTime now,
) {
  final open = plant.openEvent(machineId);
  if (open != null) {
    final reason = reasonFor(open.reasonCode);
    final since = formatDuration(
      open.endAt(now).difference(open.start).inMilliseconds,
    );
    return reason.planned
        ? (label: '${reason.label} · $since', color: AppTheme.planned)
        : (label: 'Down — ${reason.label} · $since', color: AppTheme.down);
  }
  if (plant.activeShift(machineId, now) != null) {
    return (label: 'Running', color: AppTheme.running);
  }
  return (label: 'No shift running', color: AppTheme.planned);
}

/// One big number with its name under it.
class FigureTile extends StatelessWidget {
  const FigureTile({
    required this.label,
    required this.value,
    this.emphasis = false,
    super.key,
  });

  final String label;
  final String value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      width: 150,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: emphasis
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: text.headlineMedium?.copyWith(
              color: emphasis ? scheme.onPrimaryContainer : null,
            ),
          ),
          Text(label, style: text.bodyMedium),
        ],
      ),
    );
  }
}

/// OEE and its three factors, with the warnings that make a figure
/// untrustworthy said out loud next to it.
class OeeFigures extends StatelessWidget {
  const OeeFigures({required this.result, required this.counted, super.key});

  final OeeResult result;

  /// Whether part counts are in. Without them only availability is known.
  final bool counted;

  @override
  Widget build(BuildContext context) {
    String pct(double? r) => formatPercent(r);
    final warnings = <String>[
      if (!counted)
        'No part count entered yet, so performance, quality and OEE are '
            'not known. Availability is.',
      if (counted && result.performanceSuspect)
        'Performance is over 100%. The ideal cycle time is set slower than '
            'the machine really runs, or the part count is wrong.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FigureTile(
              label: 'OEE',
              value: counted ? pct(result.oee) : '—',
              emphasis: true,
            ),
            FigureTile(label: 'Availability', value: pct(result.availability)),
            FigureTile(
              label: 'Performance',
              value: counted ? pct(result.performance) : '—',
            ),
            FigureTile(
              label: 'Quality',
              value: counted ? pct(result.quality) : '—',
            ),
          ],
        ),
        for (final w in warnings)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(w)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Asks a yes/no question. Returns true only on an explicit yes.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}
