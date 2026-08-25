import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/splash/splash_screen.dart';

// Supplied at build time so the keys stay out of the repository:
//   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_KEY=...
const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const String supabaseKey = String.fromEnvironment('SUPABASE_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Without credentials the app still runs; only the Supabase-backed
  // screens are unavailable. This keeps payments and the trip planner
  // testable before the backend project is wired up.
  if (supabaseUrl.isEmpty || supabaseKey.isEmpty) {
    debugPrint(
      'Supabase credentials not provided - starting without Supabase. '
      'Pass --dart-define=SUPABASE_URL=... and --dart-define=SUPABASE_KEY=... '
      'to enable it.',
    );
  } else {
    try {
      await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
    } catch (e) {
      debugPrint('Supabase failed to initialize: $e');
    }
  }

  runApp(const Batasari());
}

class Batasari extends StatelessWidget {
  const Batasari({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Batasari',
      home: const SplashScreen(),
    );
  }
}
