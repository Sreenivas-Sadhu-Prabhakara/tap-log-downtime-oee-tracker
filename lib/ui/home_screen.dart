import 'package:flutter/material.dart';

import '../domain/format.dart';
import '../domain/oee.dart';
import 'app_scope.dart';
import 'machine_form.dart';
import 'machine_screen.dart';
import 'report_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

/// Every machine and what it is doing right now. On a supervisor's phone this
/// is the floor at a glance; on a machine's own tablet it is one tap away from
/// that machine's screen.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.of(context);
    final machines = store.plant.machines.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Downtime & OEE'),
        actions: [
          IconButton(
            tooltip: 'Report',
            icon: const Icon(Icons.bar_chart),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ReportScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: machines.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showMachineForm(context),
              icon: const Icon(Icons.add),
              label: const Text('Add machine'),
            ),
      body: LiveRebuild(
        builder: (context) {
          final now = store.now();
          final plant = store.plant;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              if (store.saveError != null || !store.isPersistent)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      store.saveError ??
                          'This device gave the app no storage. Nothing you '
                              'log will be kept after the app closes.',
                    ),
                  ),
                ),
              if (machines.isEmpty) const _EmptyState(),
              for (final m in machines)
                Builder(
                  builder: (context) {
                    final status = machineStatus(plant, m.id, now);
                    final shift = plant.activeShift(m.id, now);
                    final shiftResult = shift == null
                        ? null
                        : shiftOee(shift, plant.events, now);
                    final figure = shiftResult == null
                        ? null
                        : shift!.hasCounts
                        ? 'Shift OEE ${formatPercent(shiftResult.oee)}'
                        : 'Availability '
                              '${formatPercent(shiftResult.availability)}';
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => MachineScreen(machineId: m.id),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 14,
                              height: 88,
                              color: status.color,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleLarge,
                                    ),
                                    Text(status.label),
                                    if (figure != null) Text(figure),
                                  ],
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_right),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          const Icon(Icons.precision_manufacturing_outlined, size: 64),
          const SizedBox(height: 12),
          Text(
            'No machines yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Add each machine once, with how fast it can make one part. Then '
            'open it on the tablet beside it and tap a reason whenever it '
            'stops.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => showMachineForm(context),
            icon: const Icon(Icons.add),
            label: const Text('Add your first machine'),
          ),
        ],
      ),
    );
  }
}
