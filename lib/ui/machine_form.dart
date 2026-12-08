import 'package:flutter/material.dart';

import '../domain/format.dart';
import '../domain/model.dart';
import 'app_scope.dart';

/// Adds a machine, or edits one when [existing] is given.
Future<void> showMachineForm(BuildContext context, {Machine? existing}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _MachineForm(existing: existing),
    );

class _MachineForm extends StatefulWidget {
  const _MachineForm({this.existing});

  final Machine? existing;

  @override
  State<_MachineForm> createState() => _MachineFormState();
}

class _MachineFormState extends State<_MachineForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _cycle = TextEditingController(
    text: widget.existing == null
        ? ''
        : cycleSecondsText(widget.existing!.idealCycleMs),
  );

  @override
  void dispose() {
    _name.dispose();
    _cycle.dispose();
    super.dispose();
  }

  String? get _cycleError {
    if (_cycle.text.trim().isEmpty) return null;
    return parseCycleSeconds(_cycle.text) == null
        ? 'Seconds per part, like 45 or 12.5'
        : null;
  }

  bool get _canSave =>
      _name.text.trim().isNotEmpty && parseCycleSeconds(_cycle.text) != null;

  Future<void> _save() async {
    final store = PlantScope.read(context);
    final cycle = parseCycleSeconds(_cycle.text)!;
    final existing = widget.existing;
    if (existing == null) {
      await store.addMachine(_name.text, cycle);
    } else {
      await store.updateMachine(
        existing.copyWith(name: _name.text.trim(), idealCycleMs: cycle),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add a machine' : 'Edit machine'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: widget.existing == null,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Machine name',
                hintText: 'CNC lathe 2',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _cycle,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Ideal cycle time (seconds per part)',
                helperText:
                    'The fastest this machine makes one part of your usual job.',
                helperMaxLines: 3,
                errorText: _cycleError,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (widget.existing != null)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'A new cycle time applies to the next shift. Shifts already '
                  'started keep the one they began with.',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _canSave ? _save : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
