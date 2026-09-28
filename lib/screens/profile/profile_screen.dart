import 'package:flutter/material.dart';
import 'safe_mode_screen.dart';
import 'edit_profile_screen.dart';
import '../../emergency_contacts_screen.dart';
import 'privacy_security_screen.dart';
import 'my_trip_screen.dart';
import 'settings_screen.dart';
import 'saved_travellers_screen.dart';
import '../splash/splash_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'help_support_screen.dart';
import '../premium/premium_checkout_screen.dart';
import '../../models/companion_trip_model.dart';
import '../../services/auth_service.dart';
import '../../services/companion_trip_service.dart';
import '../../services/membership_service.dart';
import '../../services/premium_gate.dart';
import '../../widgets/premium_renew_banner.dart' show premiumDate;
import '../../services/photo_picker_service.dart';
import '../../services/trip_store.dart';
import '../../widgets/user_avatar.dart';
import '../../theme/app_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Real signed-in identity, loaded in initState. These used to be
  // hardcoded to "Loki"/"lokesh@gmail.com"/"TC100001", which every
  // user saw regardless of who they were - and which contradicted the
  // real name the home screen was already showing.
  String userName = "";
  String email = "";
  String phone = "";
  String city = "";
  String favouriteDestination = "";
  String languages = "";
  String travelInterests = "";

  bool isVerified = false;
  bool isLoading = true;

  /// Photo upload in progress - blocks a second tap and shows a spinner
  /// over the avatar.
  bool isUploadingPhoto = false;

  bool safeMode = false;

  /// The member's Premium dates - null when they have never had it.
  /// Shown as a badge under the name, so buying Premium visibly
  /// changes the profile.
  PremiumStatus? premium;

  /// Real trips - the ones posted and asked to join, the same rows My
  /// trips shows. These used to come from a local planner store that
  /// nothing writes to any more, so they were always 0.
  List<CompanionTrip> _trips = const [];

  static bool _isPast(CompanionTrip t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    return (t.returnDate ?? t.tripDate).isBefore(today);
  }

  int get tripsCompleted => _trips.where(_isPast).length;

  int get upcomingTrips => _trips.where((t) => !_isPast(t)).length;

  /// Short, stable, and actually this user's - derived from the real
  /// Supabase uid instead of the invented "TC100001".
  String get userId => AuthService.shortUserId;

  /// Earned from real trips rather than hardcoded to "Gold Explorer".
  String get travelLevel {
    final trips = tripsCompleted;

    if (trips >= 15) return "Gold Explorer";
    if (trips >= 5) return "Silver Explorer";

    return "Bronze Explorer";
  }

  Color get levelColor {
    switch (travelLevel) {
      case "Bronze Explorer":
        return const Color(0xFFCD7F32);
      case "Silver Explorer":
        return Colors.grey;
      case "Gold Explorer":
        return Colors.amber;
      default:
        return AppTheme.primary;
    }
  }

  @override
  void initState() {
    super.initState();

    _load();
  }

  /// Pulls the real profile row. Falls back to the auth session's own
  /// name/email so the screen still shows the right person if the
  /// profiles row hasn't been filled in yet.
  Future<void> _load() async {
    await TripStore.load();

    final results = await Future.wait([
      AuthService.profile(),
      MembershipService.myStatus(),
      CompanionTripService.mine(),
      CompanionTripService.joined(),
    ]);

    final row = results[0] as Map<String, dynamic>?;
    final status = results[1] as PremiumStatus?;
    final trips = [
      ...results[2] as List<CompanionTrip>,
      ...results[3] as List<CompanionTrip>,
    ];

    if (!mounted) {
      return;
    }

    String value(String key) {
      final v = row?[key];
      return (v is String && v.trim().isNotEmpty) ? v.trim() : "";
    }

    setState(() {
      userName = value("full_name").isNotEmpty
          ? value("full_name")
          : AuthService.displayName;
      email = value("email").isNotEmpty
          ? value("email")
          : (AuthService.email ?? "");
      phone = value("phone");
      city = value("home_city");
      favouriteDestination = value("favourite_destination");
      languages = value("languages");
      travelInterests = value("travel_interests");
      isVerified = row?["is_verified"] == true;
      premium = status;
      _trips = trips;
      isLoading = false;
    });

    await AuthService.refreshAvatar();
  }

  /// Pick a photo (camera or gallery), upload it, point the profile at
  /// it. Every avatar in the app updates automatically because they all
  /// listen to AuthService.avatarUrl.
  Future<void> _changePhoto() async {
    if (isUploadingPhoto) {
      return;
    }

    final picked = await PhotoPickerService.pick(context);

    if (picked == null || !mounted) {
      return;
    }

    setState(() => isUploadingPhoto = true);

    final url = await AuthService.uploadAvatar(
      bytes: picked.bytes,
      fileName: picked.fileName,
    );

    if (!mounted) {
      return;
    }

    setState(() => isUploadingPhoto = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          url == null
              ? "Could not update your photo. Please try again."
              : "Profile photo updated.",
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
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

    if (result == null || !mounted) {
      return;
    }

    setState(() {
      userName = result["userName"] ?? userName;
      email = result["email"] ?? email;
      phone = result["phone"] ?? phone;
      city = result["city"] ?? city;
      favouriteDestination =
          result["favouriteDestination"] ?? favouriteDestination;
      languages = result["languages"] ?? languages;
      travelInterests = result["travelInterests"] ?? travelInterests;
    });

    // Previously the edit only lived in this widget's State, so every
    // change was silently lost the next time the screen was opened
    // (home_page pushes a fresh const ProfileScreen each time). Persist
    // it for real.
    final saved = await AuthService.updateProfile(
      displayName: userName,
      homeCity: city,
      phone: phone,
    );

    if (!mounted) {
      return;
    }

    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not save your profile. Please try again."),
          behavior: SnackBarBehavior.floating,
        ),
      );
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

                      // Real photo when the user has set one, initials
                      // otherwise. Tapping (or the camera badge) opens
                      // the camera/gallery picker.
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          UserAvatar(
                            radius: 50,
                            onEdit: _changePhoto,
                            backgroundColor: levelColor.withValues(alpha: 0.15),
                            foregroundColor: levelColor,
                          ),

                          if (isUploadingPhoto)
                            Container(
                              width: 100,
                              height: 100,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.45),
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                        ],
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

                        child: Row(
                          mainAxisSize: MainAxisSize.min,

                          children: [
                            Icon(
                              isVerified
                                  ? Icons.verified
                                  : Icons.verified_outlined,
                              color: Colors.green,
                              size: 18,
                            ),

                            const SizedBox(width: 6),

                            Text(
                              isVerified
                                  ? "Verified Traveler"
                                  : "Not verified yet",
                              style: const TextStyle(
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (premium?.isPremium == true &&
                        premium?.expiresAt != null) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: _openPremium,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.gold.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppTheme.gold.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.workspace_premium,
                                color: AppTheme.gold,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                premium!.inGrace
                                    ? "Premium ended ${premiumDate(premium!.expiresAt!)} - renew"
                                    : "Premium member · until ${premiumDate(premium!.expiresAt!)}",
                                style: const TextStyle(
                                  color: Color(0xFF8A5A0B),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 15),

                    Row(
                      children: [
                        // Was a hardcoded 4.9 "Rating" - the app has no
                        // way for anyone to rate a traveller, so that
                        // number could never become true. Upcoming
                        // trips is real and actionable.
                        Expanded(
                          child: Column(
                            children: [
                              const Icon(
                                Icons.event_available,
                                color: Colors.orange,
                              ),

                              const SizedBox(height: 4),

                              Text(
                                "$upcomingTrips",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),

                              const Text(
                                "Upcoming",
                                textAlign: TextAlign.center,
                              ),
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
                            color: AppTheme.primary,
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
                            Icons.event_available,
                            color: Colors.green,
                            size: 32,
                          ),

                          const SizedBox(height: 10),

                          Text(
                            "$upcomingTrips",
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          const SizedBox(height: 4),

                          const Text(
                            "Upcoming Trips",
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
                  menuTile(
                    Icons.workspace_premium,
                    "Batasari Premium",
                    subtitle:
                        premium?.isPremium == true && premium?.expiresAt != null
                        ? "Active until ${premiumDate(premium!.expiresAt!)}"
                        : "Message anyone, unlimited requests and more",
                  ),

                  const Divider(height: 1),

                  menuTile(Icons.people, "Emergency Contacts"),

                  const Divider(height: 1),

                  menuTile(Icons.people_alt_outlined, "Saved Travellers"),

                  const Divider(height: 1),

                  menuTile(Icons.lock, "Privacy & Security"),

                  const Divider(height: 1),

                  menuTile(Icons.card_giftcard, "Invite & Earn"),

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
        backgroundColor: AppTheme.primaryWash,

        child: Icon(icon, color: AppTheme.primary),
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

  Future<void> _openPremium() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PremiumCheckoutScreen()),
    );

    // A purchase on that screen should show here straight away.
    final status = await MembershipService.myStatus();
    await PremiumGate.refresh();

    if (mounted) setState(() => premium = status);
  }

  Widget menuTile(
    IconData icon,
    String title, {
    Color color = Colors.black,
    String? subtitle,
  }) {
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

      subtitle: subtitle == null
          ? null
          : Text(subtitle, style: const TextStyle(fontSize: 12.5)),

      trailing: const Icon(Icons.arrow_forward_ios, size: 18),

      onTap: () {
        switch (title) {
          case "Batasari Premium":
            _openPremium();

            break;

          case "Saved Travellers":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SavedTravellersScreen()),
            );

            break;

          case "Emergency Contacts":
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const EmergencyContactsScreen(),
              ),
            );

            break;

          case "Privacy & Security":
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PrivacySecurityScreen()),
            );

            break;

          // Referrals live here rather than on Home: a referral code
          // needs a real account, and accounts are Stage 2. On Home it
          // would be a dead button.
          case "Invite & Earn":
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  "Invite & Earn opens once real accounts are in - "
                  "a referral code needs an account behind it.",
                ),
              ),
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
                      // Capture the navigator BEFORE popping and
                      // awaiting. `context` here belongs to the
                      // dialog, which is gone by the time signOut
                      // resolves, so it cannot be used to navigate.
                      final navigator = Navigator.of(
                        context,
                        rootNavigator: true,
                      );

                      navigator.pop();

                      await Supabase.instance.client.auth.signOut();

                      navigator.pushAndRemoveUntil(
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
