import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'home/home_screen.dart';
import '../theme/app_theme.dart';

class LocationAccessScreen extends StatelessWidget {
  const LocationAccessScreen({super.key});

  Future<void> _requestLocation(BuildContext context) async {
    final status = await Permission.location.request();

    // The permission dialog is async, so this screen may already
    // be gone by the time it resolves. Using a dead context here
    // throws, so bail out first.
    if (!context.mounted) return;

    if (status.isGranted) {
      // Clear the whole auth stack, so Home becomes the first and
      // only route.
      //
      // pushReplacement only swapped the top entry, leaving
      // [Login, Home]. That made LoginScreen `route.isFirst`, so
      // popUntil(isFirst) after a booking - and the hardware back
      // button on Home - both dropped the user back onto the login
      // screen mid-session.
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
        (route) => false,
      );
    } else {
      _showPermissionDialog(context);
    }
  }

  void _showPermissionDialog(BuildContext context) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text("Location Access Required"),
        content: const Text(
          "Batasari requires location access to connect you with nearby travelers and provide safety features.\n\nPlease enable location access in your device settings.",
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await openAppSettings();
            },
            child: const Text("Open Settings"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.location_on, size: 100, color: AppTheme.primary),
                  const SizedBox(height: 30),

                  const Text(
                    "Enable Location Access",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 16),

                  const Text(
                    "Batasari uses your location to:",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 17, color: Colors.black87),
                  ),

                  const SizedBox(height: 24),

                  const ListTile(
                    leading: Icon(Icons.people, color: AppTheme.primary),
                    title: Text("Find nearby travelers"),
                  ),

                  const ListTile(
                    leading: Icon(Icons.route, color: Colors.green),
                    title: Text("Match your travel route"),
                  ),

                  const ListTile(
                    leading: Icon(Icons.shield, color: Colors.orange),
                    title: Text("Enable Safe Mode"),
                  ),

                  const ListTile(
                    leading: Icon(Icons.explore, color: Colors.purple),
                    title: Text("Improve your travel experience"),
                  ),

                  const SizedBox(height: 20),

                  const Text(
                    "Your location is never shared with other users unless you choose features like Live Location Sharing.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),

                  const SizedBox(height: 40),

                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: () => _requestLocation(context),
                      child: const Text(
                        "Allow Location",
                        style: TextStyle(fontSize: 18),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: const Text("Exit"),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
