import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'YOUR_SUPABASE_PROJECT_URL',
    publishableKey: 'YOUR_SUPABASE_PUBLISHABLE_KEY',
  );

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
