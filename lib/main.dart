import 'package:material_ui/material_ui.dart';

import 'data/app_database.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  // Required before using plugins (sqflite) ahead of runApp().
  WidgetsFlutterBinding.ensureInitialized();
  // Open the DB (and create the device id on first launch) before any
  // screen tries to read from it.
  await AppDatabase.open();
  runApp(const PageSnapApp());
}

/// Root of the app. Material 3, one accent colour, follows the phone's
/// light/dark setting (dark matters: people read in bed).
class PageSnapApp extends StatelessWidget {
  const PageSnapApp({super.key});

  static const _accent = Colors.teal;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PageSnap',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _accent),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.dark,
        ),
      ),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}
