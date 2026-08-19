import 'package:flutter/material.dart';
import 'safe_mode_screen.dart';
import 'edit_profile_screen.dart';
import '../../emergency_contacts_screen.dart';
import 'quiet_hours_screen.dart';
import 'privacy_security_screen.dart';
import 'my_trip_screen.dart';
import 'settings_screen.dart';
import '../splash/splash_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'help_support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String userName = "Loki";
  String email = "lokesh@gmail.com";
  String phone = "+91 9876543210";
  String city = "Hyderabad";
  String favouriteDestination = "Goa";
  String languages = "English, Telugu";
  String travelInterests = "Road Trips, Beaches, Trekking";

  double rating = 4.9;
  int tripsCompleted = 24;
  int connectionsMade = 58;

  String userId = "TC100001";
  String travelLevel = "Gold Explorer";

  bool safeMode = false;

  Color get levelColor {
    switch (travelLevel) {
      case "Bronze Explorer":
        return const Color(0xFFCD7F32);
      case "Silver Explorer":
        return Colors.grey;
      case "Gold Explorer":
        return Colors.amber;
      default:
        return Colors.blue;
    }
  }

  Future<void> openEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          userName: userName,
          email: email,
          phone: phone,
          city: city,
          favouriteDestination: favouriteDestination,
          languages: languages,
          travelInterests: travelInterests,
        ),
      ),
    );

    if (result != null) {
      setState(() {
        userName = result["userName"];
        email = result["email"];
        phone = result["phone"];
        city = result["city"];
        favouriteDestination = result["favouriteDestination"];
        languages = result["languages"];
        travelInterests = result["travelInterests"];
      });
    }
  }

  void showVerifiedDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Verified Traveler"),
        content: const Text(
          "Verified Travelers have completed profile verification.\n\n"
          "Benefits:\n"
          "• More trusted by other travelers\n"
          "• Higher visibility\n"
          "• Better connection requests",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF7F9FC),

      appBar: AppBar(
        title: const Text("My Profile"),
        centerTitle: true,
        elevation: 0,
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),

        child: Column(
          children: [
            // -------------------------------------------------
            // PROFILE CARD
            // -------------------------------------------------
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),

              child: Padding(
                padding: const EdgeInsets.all(20),

                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(5),

                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: levelColor, width: 4),
                      ),

                      child: const CircleAvatar(
                        radius: 50,
                        backgroundImage: AssetImage("assets/profile.jpg"),
                      ),
                    ),

                    const SizedBox(height: 15),

                    Text(
                      userName,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 8),

                    InkWell(
                      onTap: showVerifiedDialog,
                      borderRadius: BorderRadius.circular(20),

                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),

                        decoration: BoxDecoration(
                          color: Colors.green.shade100,
                          borderRadius: BorderRadius.circular(20),
                        ),

                        child: const Row(
                          mainAxisSize: MainAxisSize.min,

                          children: [
                            Icon(Icons.verified, color: Colors.green, size: 18),

                            SizedBox(width: 6),

                            Text(
                              "Verified Traveler",
                              style: TextStyle(
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              const Icon(Icons.star, color: Colors.orange),

                              const SizedBox(height: 4),

                              Text(
                                rating.toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const Text("Rating"),
                            ],
                          ),
                        ),

                        Expanded(
                          child: Column(
                            children: [
                              const Icon(Icons.badge),

                              const SizedBox(height: 4),

                              Text(
                                userId,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const Text(
                                "User ID",
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),

                        Expanded(
                          child: Column(
                            children: [
                              Icon(Icons.workspace_premium, color: levelColor),

                              const SizedBox(height: 4),

                              Text(
                                travelLevel,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const Text(
                                "Travel Level",
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    SizedBox(
                      width: double.infinity,

                      child: ElevatedButton.icon(
                        onPressed: openEditProfile,

                        icon: const Icon(Icons.edit),

                        label: const Text("Edit Profile"),

                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),

                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // -------------------------------------------------
            // TRIPS & CONNECTIONS
            // -------------------------------------------------
            Row(
              children: [
                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),

                      child: Column(
                        children: [
                          const Icon(
                            Icons.card_travel,
                            color: Colors.blue,
                            size: 32,
                          ),

                          const SizedBox(height: 10),

                          Text(
                            "$tripsCompleted",
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 4),

                          const Text(
                            "Trips Completed",
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                Expanded(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),

                      child: Column(
                        children: [
                          const Icon(
                            Icons.people,
                            color: Colors.green,
                            size: 32,
                          ),

                          const SizedBox(height: 10),

                          Text(
                            "$connectionsMade",
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 4),

                          const Text(
                            "Connections Made",
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            // -------------------------------------------------
            // PERSONAL INFORMATION
            // -------------------------------------------------
            Card(
              elevation: 2,

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),

              child: Column(
                children: [
                  buildTile(Icons.email_outlined, "Email", email),

                  const Divider(height: 1),

                  buildTile(Icons.phone, "Phone", phone),

                  const Divider(height: 1),

                  buildTile(Icons.location_city, "Home City", city),

                  const Divider(height: 1),

                  buildTile(
                    Icons.favorite,
                    "Favourite Destination",
                    favouriteDestination,
                  ),

                  const Divider(height: 1),

                  buildTile(Icons.language, "Languages", languages),

                  const Divider(height: 1),

                  buildTile(
                    Icons.travel_explore,
                    "Travel Interests",
                    travelInterests,
                  ),

                  const Divider(height: 1),

                  // -------------------------------------------------
                  // HELP & SUPPORT
                  // -------------------------------------------------
                  buildTile(
                    Icons.support_agent,
                    "Help & Support",
                    "Complaints, enquiries and booking issues",

                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const HelpSupportScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // -------------------------------------------------
            // SAFE MODE
            // -------------------------------------------------
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),

              child: ListTile(
                leading: const Icon(Icons.shield, color: Colors.green),

                title: const Text("Safe Mode"),

                subtitle: const Text("Travel Safety Settings"),

                trailing: const Icon(Icons.arrow_forward_ios, size: 18),

                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SafeModeScreen()),
                  );
                },
              ),
            ),

            const SizedBox(height: 20),

            // -------------------------------------------------
            // OTHER SETTINGS
            // -------------------------------------------------
            Card(
              elevation: 2,

              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),

              child: Column(
                children: [
                  menuTile(Icons.people, "Emergency Contacts"),

                  const Divider(height: 1),

                  menuTile(Icons.nightlight_round, "Quiet Hours"),

                  const Divider(height: 1),

                  menuTile(Icons.lock, "Privacy & Security"),

                  const Divider(height: 1),

                  menuTile(Icons.card_travel, "My Trips"),

                  const Divider(height: 1),

                  menuTile(Icons.settings, "Settings"),

                  const Divider(height: 1),

                  menuTile(Icons.logout, "Logout", color: Colors.red),
                ],
              ),
            ),

            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // =========================================================
  // PROFILE INFORMATION TILE
  // =========================================================

  Widget buildTile(
    IconData icon,
    String title,
    String subtitle, {
    VoidCallback? onTap,
  }) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Colors.blue.shade50,

        child: Icon(icon, color: Colors.blue),
      ),

      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),

      subtitle: Text(subtitle),

      trailing: onTap != null
          ? const Icon(Icons.arrow_forward_ios, size: 16)
          : null,

      onTap: onTap,
    );
  }

  // =========================================================
  // MENU TILE
  // =========================================================

  Widget menuTile(IconData icon, String title, {Color color = Colors.black}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: color == Colors.red
            ? Colors.red.shade50
            : Colors.grey.shade100,

        child: Icon(icon, color: color),
      ),

      title: Text(
        title,
        style: TextStyle(color: color, fontWeight: FontWeight.w500),
      ),

      trailing: const Icon(Icons.arrow_forward_ios, size: 18),

      onTap: () {
        switch (title) {
          case "Emergency Contacts":
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const EmergencyContactsScreen(),
              ),
            );

            break;

          case "Quiet Hours":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const QuietHoursScreen()),
            );

            break;

          case "Privacy & Security":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PrivacySecurityScreen()),
            );

            break;

          case "My Trips":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MyTripsScreen()),
            );

            break;

          case "Settings":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            );

            break;

          case "Logout":
            showDialog(
              context: context,

              builder: (context) => AlertDialog(
                title: const Text("Logout"),

                content: const Text("Are you sure you want to logout?"),

                actions: [
                  TextButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },

                    child: const Text("Cancel"),
                  ),

                  ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);

                      await Supabase.instance.client.auth.signOut();

                      Navigator.pushAndRemoveUntil(
                        context,

                        MaterialPageRoute(builder: (_) => const SplashScreen()),

                        (route) => false,
                      );
                    },

                    child: const Text("Logout"),
                  ),
                ],
              ),
            );

            break;
        }
      },
    );
  }
}
