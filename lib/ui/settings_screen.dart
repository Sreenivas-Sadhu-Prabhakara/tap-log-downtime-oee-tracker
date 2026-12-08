import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/export.dart';
import 'app_scope.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = PlantScope.of(context);
    final text = Theme.of(context).textTheme;

    Future<void> copy(String what, String csv) async {
      await Clipboard.setData(ClipboardData(text: csv));
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$what copied. Paste into a spreadsheet.')),
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Your data', style: text.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Everything is kept on this device only. There is no cloud backup '
            'and no sync, so copy the CSVs out now and then.',
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.copy),
            title: const Text('Copy every stop (CSV)'),
            onTap: () => copy('Stops', stopsCsv(store.plant, store.now())),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.copy),
            title: const Text('Copy every shift with its OEE (CSV)'),
            onTap: () => copy('Shifts', shiftsCsv(store.plant, store.now())),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.delete_forever,
              color: Theme.of(context).colorScheme.error,
            ),
            title: const Text('Delete everything on this device'),
            onTap: () async {
              final ok = await confirm(
                context,
                title: 'Delete everything?',
                body:
                    'Every machine, shift and stop on this device is deleted. '
                    'There is no copy anywhere else.',
                action: 'Delete everything',
              );
              if (ok) await store.deleteEverything();
            },
          ),
          const SizedBox(height: 24),
          Text('How OEE is worked out', style: text.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Planned production time = shift time − planned breaks and planned '
            'maintenance.\n'
            'Availability = run time ÷ planned production time.\n'
            'Performance = ideal cycle time × parts made ÷ run time.\n'
            'Quality = good parts ÷ parts made.\n'
            'OEE = availability × performance × quality.',
          ),
          const SizedBox(height: 24),
          Text('What this app does not do', style: text.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'No account, no cloud, no sync: each device keeps its own record, '
            'so a tablet per machine means a report per tablet. It does not '
            'read the machine itself — no sensors, no PLC — so it only knows '
            'about stops someone tapped. Short stops nobody taps show up as '
            'slow running (speed loss), not as a reason.',
          ),
        ],
      ),
    );
  }
}
