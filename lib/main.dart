import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/plant_repository.dart';
import 'data/plant_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // If the device will not give the app storage, it still opens and still
  // adds up; it just cannot keep anything, and the home screen says so.
  PlantRepository repository;
  try {
    repository = PlantRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = PlantRepository.unavailable();
  }

  runApp(TapOeeApp(store: PlantStore(repository)));
}

class TapOeeApp extends StatefulWidget {
  const TapOeeApp({required this.store, super.key});

  final PlantStore store;

  @override
  State<TapOeeApp> createState() => _TapOeeAppState();
}

class _TapOeeAppState extends State<TapOeeApp> {
  @override
  void dispose() {
    widget.store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PlantScope(
      notifier: widget.store,
      child: MaterialApp(
        title: 'Downtime & OEE',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
