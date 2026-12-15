import 'package:material_ui/material_ui.dart';

void main() {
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
      home: const Scaffold(
        body: Center(child: Text('PageSnap — Step 0 OK')),
      ),
    );
  }
}
