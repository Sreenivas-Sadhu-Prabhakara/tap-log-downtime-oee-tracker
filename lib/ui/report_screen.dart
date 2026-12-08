import 'package:flutter/material.dart';

import '../domain/format.dart';
import '../domain/oee.dart';
import 'app_scope.dart';
import 'widgets.dart';

enum _Period { today, week, month }

/// OEE over a period, and the Pareto of where the time went: the answer to
/// "why is output low?" in one screen.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  _Period _period = _Period.today;
  String? _machineId;

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.of(context);
    final plant = store.plant;
    final now = store.now();
    final midnight = DateTime(now.year, now.month, now.day);
    final to = DateTime(now.year, now.month, now.day + 1);
    final from = switch (_period) {
      _Period.today => midnight,
      _Period.week => DateTime(now.year, now.month, now.day - 6),
      _Period.month => DateTime(now.year, now.month, now.day - 29),
    };
    if (_machineId != null && plant.machineById(_machineId!) == null) {
      _machineId = null;
    }
    final report = buildReport(
      plant,
      from: from,
      to: to,
      now: now,
      machineId: _machineId,
    );
    final text = Theme.of(context).textTheme;
    final machines = plant.machines.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      appBar: AppBar(title: const Text('Report')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<_Period>(
            segments: const [
              ButtonSegment(value: _Period.today, label: Text('Today')),
              ButtonSegment(value: _Period.week, label: Text('7 days')),
              ButtonSegment(value: _Period.month, label: Text('30 days')),
            ],
            selected: {_period},
            onSelectionChanged: (s) => setState(() => _period = s.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _machineId,
            decoration: const InputDecoration(labelText: 'Machine'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All machines')),
              for (final m in machines)
                DropdownMenuItem(value: m.id, child: Text(m.name)),
            ],
            onChanged: (v) => setState(() => _machineId = v),
          ),
          const SizedBox(height: 20),
          if (report.shiftCount == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No shifts in this period. Start a shift on a machine to '
                'measure its OEE.',
              ),
            )
          else ...[
            OeeFigures(result: report.headline, counted: report.hasOee),
            const SizedBox(height: 12),
            Text(
              '${report.shiftCount} '
              '${report.shiftCount == 1 ? 'shift' : 'shifts'}'
              '${report.uncountedShifts > 0 && report.hasOee ? ' · ${report.uncountedShifts} without part counts, left out of OEE (their stops are still in the Pareto)' : ''}',
            ),
            const SizedBox(height: 16),
            _TimeTable(result: report.headline),
            const SizedBox(height: 24),
            Text('Where the time went', style: text.titleLarge),
            const SizedBox(height: 4),
            const Text('Biggest loss first. Fix the top rows first.'),
            const SizedBox(height: 12),
            _Pareto(rows: report.lossPareto()),
            if (_machineId == null && machines.length > 1) ...[
              const SizedBox(height: 24),
              Text('By machine, lowest OEE first', style: text.titleLarge),
              const SizedBox(height: 8),
              _ByMachine(
                rows: [
                  for (final m in machines)
                    (
                      name: m.name,
                      report: buildReport(
                        plant,
                        from: from,
                        to: to,
                        now: now,
                        machineId: m.id,
                      ),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TimeTable extends StatelessWidget {
  const _TimeTable({required this.result});

  final OeeResult result;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, int)>[
      ('Shift time', result.shiftMs),
      ('Planned stops (breaks, planned maintenance)', result.plannedStopMs),
      ('Planned production time', result.plannedProductionMs),
      ('Unplanned downtime', result.downtimeMs),
      ('Run time', result.runMs),
    ];
    return Column(
      children: [
        for (final (label, ms) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(label)),
                Text(
                  formatDuration(ms),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        if (result.totalCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                const Expanded(child: Text('Parts made / rejected')),
                Text(
                  '${result.totalCount} / ${result.rejectCount}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Pareto extends StatelessWidget {
  const _Pareto({required this.rows});

  final List<ParetoRow> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Text('No lost time recorded in this period.');
    }
    final scheme = Theme.of(context).colorScheme;
    final top = rows.first.share;
    return Column(
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(formatDuration(r.ms)),
                  ],
                ),
                const SizedBox(height: 4),
                Semantics(
                  label: '${formatPercent(r.share)} of lost time',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: r.share / top,
                      minHeight: 14,
                      color: r.key.startsWith('_')
                          ? scheme.tertiary
                          : scheme.primary,
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatPercent(r.share)} of lost time · '
                  'running total ${formatPercent(r.cumulative)}'
                  '${r.stops == null ? '' : ' · ${r.stops} ${r.stops == 1 ? 'stop' : 'stops'}'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ByMachine extends StatelessWidget {
  const _ByMachine({required this.rows});

  final List<({String name, Report report})> rows;

  @override
  Widget build(BuildContext context) {
    double key(Report r) => r.hasOee ? (r.counted.oee ?? 0) : double.infinity;
    final sorted = rows.where((r) => r.report.shiftCount > 0).toList()
      ..sort((a, b) => key(a.report).compareTo(key(b.report)));
    return Column(
      children: [
        for (final r in sorted)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r.name),
            subtitle: Text(
              'A ${formatPercent(r.report.headline.availability)} · '
              'P ${r.report.hasOee ? formatPercent(r.report.counted.performance) : '—'} · '
              'Q ${r.report.hasOee ? formatPercent(r.report.counted.quality) : '—'}',
            ),
            trailing: Text(
              r.report.hasOee
                  ? formatPercent(r.report.counted.oee)
                  : 'no count',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
      ],
    );
  }
}
