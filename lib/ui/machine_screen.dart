import 'package:flutter/material.dart';

import '../domain/format.dart';
import '../domain/model.dart';
import '../domain/oee.dart';
import '../domain/reasons.dart';
import 'app_scope.dart';
import 'machine_form.dart';
import 'theme.dart';
import 'widgets.dart';

/// The screen left open on the tablet beside one machine.
///
/// Its whole job is the one tap: the machine stops, the operator taps why.
/// The reason buttons are always there and always big; everything else is
/// below them.
class MachineScreen extends StatelessWidget {
  const MachineScreen({required this.machineId, super.key});

  final String machineId;

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.of(context);
    final machine = store.plant.machineById(machineId);
    if (machine == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This machine has been deleted.')),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(machine.name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Machine options',
            onSelected: (v) async {
              if (v == 'edit') {
                await showMachineForm(context, existing: machine);
              } else if (v == 'delete') {
                final ok = await confirm(
                  context,
                  title: 'Delete ${machine.name}?',
                  body:
                      'Its shifts and every stop logged on it are deleted '
                      'too. This cannot be undone.',
                  action: 'Delete',
                );
                if (!ok || !context.mounted) return;
                Navigator.pop(context);
                await store.deleteMachine(machine.id);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit machine')),
              PopupMenuItem(value: 'delete', child: Text('Delete machine')),
            ],
          ),
        ],
      ),
      body: LiveRebuild(
        builder: (context) {
          final now = store.now();
          final plant = store.plant;
          final open = plant.openEvent(machineId);
          final active = plant.activeShift(machineId, now);
          final status = machineStatus(plant, machineId, now);
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: status.color,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  status.label,
                  style: Theme.of(
                    context,
                  ).textTheme.headlineMedium?.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(height: 12),
              if (open != null)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.running,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(80),
                  ),
                  onPressed: () => store.endStop(machineId),
                  icon: const Icon(Icons.play_arrow, size: 32),
                  label: const Text('Running again'),
                ),
              const SizedBox(height: 16),
              Text(
                open == null
                    ? 'Machine stopped? Tap why.'
                    : 'Reason changed? Tap the new one.',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _ReasonGrid(
                current: open?.reasonCode,
                onTap: (code) => store.startStop(machineId, code),
              ),
              const SizedBox(height: 24),
              _ShiftSection(
                machine: machine,
                active: active,
                latest: plant.latestShift(machineId),
                now: now,
              ),
              const SizedBox(height: 24),
              _TodayStops(machineId: machineId, now: now),
            ],
          );
        },
      ),
    );
  }
}

class _ReasonGrid extends StatelessWidget {
  const _ReasonGrid({required this.current, required this.onTap});

  final String? current;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 720
            ? 4
            : box.maxWidth >= 480
            ? 3
            : 2;
        const gap = 10.0;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final r in reasons)
              SizedBox(
                width: width,
                height: 72,
                child: r.code == current
                    ? FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: r.planned
                              ? AppTheme.planned
                              : AppTheme.down,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => onTap(r.code),
                        child: Text(r.label, textAlign: TextAlign.center),
                      )
                    : OutlinedButton(
                        onPressed: () => onTap(r.code),
                        child: Text(r.label, textAlign: TextAlign.center),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class _ShiftSection extends StatelessWidget {
  const _ShiftSection({
    required this.machine,
    required this.active,
    required this.latest,
    required this.now,
  });

  final Machine machine;
  final Shift? active;
  final Shift? latest;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.read(context);
    final text = Theme.of(context).textTheme;
    final shift = active ?? latest;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (active == null) ...[
              FilledButton.icon(
                onPressed: () => _startShift(context),
                icon: const Icon(Icons.schedule),
                label: const Text('Start shift'),
              ),
              const SizedBox(height: 8),
              const Text(
                'OEE is measured over shifts. Stops are logged either way.',
              ),
            ],
            if (shift != null) ...[
              const SizedBox(height: 8),
              Text(
                '${active == null ? 'Last shift' : 'This shift'} · '
                '${formatDay(shift.start)} ${formatClock(shift.start)}–'
                '${formatClock(shift.end)}'
                '${shift.ended ? ' (ended)' : ''}',
                style: text.titleMedium,
              ),
              const SizedBox(height: 12),
              OeeFigures(
                result: shiftOee(shift, store.plant.events, now),
                counted: shift.hasCounts,
              ),
              const SizedBox(height: 16),
              _CountsForm(key: ValueKey(shift.id), shift: shift),
              if (active != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    final ok = await confirm(
                      context,
                      title: 'End the shift now?',
                      body:
                          'The rest of the planned time stops counting as '
                          'production time.',
                      action: 'End shift',
                    );
                    if (ok) await store.endShift(active!.id);
                  },
                  child: const Text('End shift now'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _startShift(BuildContext context) async {
    final store = PlantScope.read(context);
    final hours = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('How long is this shift?'),
        children: [
          for (final h in const [4, 6, 8, 10, 12])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, h),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Text('$h hours', style: const TextStyle(fontSize: 18)),
            ),
        ],
      ),
    );
    if (hours != null) {
      await store.startShift(machine.id, Duration(hours: hours));
    }
  }
}

class _CountsForm extends StatefulWidget {
  const _CountsForm({required this.shift, super.key});

  final Shift shift;

  @override
  State<_CountsForm> createState() => _CountsFormState();
}

class _CountsFormState extends State<_CountsForm> {
  late final TextEditingController _total = TextEditingController(
    text: widget.shift.totalCount?.toString() ?? '',
  );
  late final TextEditingController _rejects = TextEditingController(
    text: widget.shift.hasCounts ? widget.shift.rejectCount.toString() : '',
  );

  @override
  void dispose() {
    _total.dispose();
    _rejects.dispose();
    super.dispose();
  }

  int? get _totalValue => parseCount(_total.text);

  int? get _rejectsValue =>
      _rejects.text.trim().isEmpty ? 0 : parseCount(_rejects.text);

  String? get _error {
    if (_total.text.trim().isNotEmpty && _totalValue == null) {
      return 'Parts made must be a whole number.';
    }
    if (_rejectsValue == null) return 'Rejects must be a whole number.';
    final t = _totalValue;
    if (t != null && _rejectsValue! > t) {
      return 'More rejects than parts made.';
    }
    return null;
  }

  bool get _canSave => _totalValue != null && _error == null;

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _total,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Parts made (good + bad)',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _rejects,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Rejected'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: _canSave
              ? () async {
                  await PlantScope.read(
                    context,
                  ).setCounts(widget.shift.id, _totalValue!, _rejectsValue!);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Counts saved')),
                    );
                  }
                }
              : null,
          child: const Text('Save counts'),
        ),
      ],
    );
  }
}

class _TodayStops extends StatelessWidget {
  const _TodayStops({required this.machineId, required this.now});

  final String machineId;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.read(context);
    final midnight = DateTime(now.year, now.month, now.day);
    final stops =
        store.plant
            .eventsFor(machineId)
            .where((e) => e.isOpen || !e.start.isBefore(midnight))
            .toList()
          ..sort((a, b) => b.start.compareTo(a.start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Stops today', style: Theme.of(context).textTheme.titleMedium),
        if (stops.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No stops logged today.'),
          ),
        for (final e in stops)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(reasonFor(e.reasonCode).label),
            subtitle: Text(
              e.isOpen
                  ? 'Since ${formatClock(e.start)} · still stopped'
                  : '${formatClock(e.start)}–${formatClock(e.end!)} · '
                        '${formatDuration(e.end!.difference(e.start).inMilliseconds)}',
            ),
            trailing: IconButton(
              tooltip: 'Delete this stop',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete this stop?',
                  body: 'Use this only for a stop tapped by mistake.',
                  action: 'Delete',
                );
                if (ok) await store.deleteStop(e.id);
              },
            ),
          ),
      ],
    );
  }
}
