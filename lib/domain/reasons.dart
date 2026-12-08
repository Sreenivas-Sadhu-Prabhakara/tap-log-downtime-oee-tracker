/// The reason codes an operator taps when a machine stops.
///
/// Two kinds, and the difference matters to the arithmetic:
///
/// * **Unplanned** stops (no material, breakdown, no power, …) are
///   *availability losses*. They sit inside planned production time and pull
///   availability down.
/// * **Planned** stops (a scheduled break, planned maintenance) are not losses
///   at all. They are taken out of planned production time before availability
///   is worked out, which is the standard OEE convention.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

class Reason {
  const Reason(this.code, this.label, {this.planned = false});

  /// Stable string kept in storage and export files. Never shown.
  final String code;

  /// What the button says.
  final String label;

  /// Planned stops are excluded from planned production time, not counted as
  /// a loss.
  final bool planned;
}

/// The buttons on the machine screen, in the order they are shown. The five
/// the problem statement names come first.
const List<Reason> reasons = <Reason>[
  Reason('no_material', 'No material'),
  Reason('tool_change', 'Tool change'),
  Reason('no_power', 'No power'),
  Reason('breakdown', 'Breakdown'),
  Reason('no_operator', 'No operator'),
  Reason('setup', 'Setup / changeover'),
  Reason('quality', 'Quality check'),
  Reason('other', 'Other stop'),
  Reason('break', 'Planned break', planned: true),
  Reason('maintenance', 'Planned maintenance', planned: true),
];

/// Looks a code up. An unknown code (from an older or edited file) is treated
/// as an unplanned stop labelled with the code itself, so it still counts as
/// a loss rather than silently vanishing from the Pareto.
Reason reasonFor(String code) {
  for (final r in reasons) {
    if (r.code == code) return r;
  }
  return Reason(code, code);
}
