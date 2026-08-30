import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'routing/app_navigator.dart';
import 'routing/payment_route_observer.dart';
import 'screens/splash/splash_screen.dart';
import 'services/supabase_config.dart';
import 'theme/app_theme.dart';
import 'widgets/support_chat_bubble.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Wrapped: a failed init used to take the whole app down before
  // the first frame. The app still opens offline - it just cannot sign
  // anyone in, which AuthService reports plainly.
  try {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.publishableKey,
    );
  } catch (e) {
    debugPrint("Supabase init failed: $e");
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
      theme: AppTheme.light,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [PaymentRouteObserver()],
      home: const SplashScreen(),
      builder: (context, child) {
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            const SupportChatBubble(),
          ],
        );
      },
    );
  }
}
