import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/plant_store.dart';

/// Hands the store down the widget tree and rebuilds what depends on it. One
/// [InheritedNotifier] instead of a state-management package: the app has one
/// piece of shared state.
class PlantScope extends InheritedNotifier<PlantStore> {
  const PlantScope({
    required PlantStore super.notifier,
    required super.child,
    super.key,
  });

  static PlantStore of(BuildContext context) {
    final store = context
        .dependOnInheritedWidgetOfExactType<PlantScope>()
        ?.notifier;
    assert(store != null, 'No PlantScope above this widget');
    return store!;
  }

  /// For callbacks that only act, not rebuild.
  static PlantStore read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<PlantScope>();
    assert(scope?.notifier != null, 'No PlantScope above this widget');
    return scope!.notifier!;
  }
}

/// Rebuilds its child every [period] so running timers ("down 12 min") stay
/// current on a screen nobody touches.
class LiveRebuild extends StatefulWidget {
  const LiveRebuild({
    required this.builder,
    this.period = const Duration(seconds: 15),
    super.key,
  });

  final WidgetBuilder builder;
  final Duration period;

  @override
  State<LiveRebuild> createState() => _LiveRebuildState();
}

class _LiveRebuildState extends State<LiveRebuild> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.period, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
