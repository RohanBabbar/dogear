import 'dart:async';

import 'package:home_widget/home_widget.dart';
import 'package:material_ui/material_ui.dart';

import 'data/app_database.dart';
import 'screens/book_detail_screen.dart';
import 'screens/home_screen.dart';
import 'services/home_widget_service.dart';

Future<void> main() async {
  // Required before using plugins (sqflite) ahead of runApp().
  WidgetsFlutterBinding.ensureInitialized();
  // Open the DB (and create the device id on first launch) before any
  // screen tries to read from it.
  await AppDatabase.open();
  runApp(const PageSnapApp());
  // Keeps the widget in sync after app updates / first install, and fetches
  // local covers for books added before the widget existed.
  unawaited(HomeWidgetService.refresh());
}

/// Root of the app. Material 3, one accent colour, follows the phone's
/// light/dark setting (dark matters: people read in bed).
class PageSnapApp extends StatefulWidget {
  const PageSnapApp({super.key});

  @override
  State<PageSnapApp> createState() => _PageSnapAppState();
}

class _PageSnapAppState extends State<PageSnapApp> {
  static const _accent = Colors.teal;

  // Lets us open a screen from outside the widget tree (a widget tap).
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<int>? _widgetTaps;

  @override
  void initState() {
    super.initState();
    // Emits the tap that launched the app (if any), then every later tap
    // while the app is running.
    _widgetTaps = HomeWidget.launches<int>(HomeWidgetService.bookIdFromUri)
        .listen((bookId) {
          _navigatorKey.currentState?.push(
            MaterialPageRoute(builder: (_) => BookDetailScreen(bookId: bookId)),
          );
        }, onError: (_) {}); // a bad tap URI just opens the app normally
  }

  @override
  void dispose() {
    _widgetTaps?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PageSnap',
      navigatorKey: _navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _accent)),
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
