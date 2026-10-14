import 'package:flutter/material.dart';

import '../../models/profile_basics.dart';
import '../../services/auth_service.dart';
import '../../theme/app_theme.dart';
import '../home/home_screen.dart';
import '../splash/splash_screen.dart';
import '../../routing/app_routes.dart';

/// Asks a brand-new account for the details the rest of the app needs.
///
/// This file existed but was empty, and nothing imported it - so a new
/// user went straight from the OTP screen to Home with an empty
/// profile row. Every screen then fell back to the part of their email
/// before the "@", which is why the app greeted people as
/// "lokeshalla8964" and showed a one-letter avatar.
///
/// The name, date of birth, gender and at least one language are
/// required - the date because Batasari is 18+ (see
/// [AuthService.minimumAge]), gender and languages because they show on
/// every profile card so travellers know who they're meeting. City and
/// phone are genuinely optional and can be filled in later from Edit
/// Profile. Phone is worth asking for here because the payment screen
/// pre-fills Razorpay with it.
///
/// The date of birth and gender can't be changed once saved (only staff
/// can correct them), so a saved one is shown, not offered again.
///
/// There is no "Skip for now" any more: it skipped the age check too.
/// Someone who doesn't want to continue can sign out instead.
class UserDetailsScreen extends StatefulWidget {
  const UserDetailsScreen({super.key, this.fromHome = false});

  /// Opened over Home for an account that is missing a detail (made
  /// before one was asked): saving goes back to Home rather than
  /// starting it again, and Back can't skip it.
  final bool fromHome;

  @override
  State<UserDetailsScreen> createState() => _UserDetailsScreenState();
}

class _UserDetailsScreenState extends State<UserDetailsScreen> {
  final TextEditingController nameController = TextEditingController();
  final TextEditingController cityController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();

  DateTime? dateOfBirth;

  /// Already saved, so shown but not changeable here.
  bool dateOfBirthSaved = false;

  /// "woman", "man" or "unspecified".
  String? gender;

  /// Already saved (or confirmed by staff with the tick), so shown but
  /// not changeable here.
  bool genderSaved = false;

  /// In the profile's own gender column. A gender only confirmed with
  /// the tick (before sign-up asked) still has to be written there.
  bool genderStored = false;

  /// In the order they were picked; any not offered as a chip (added in
  /// Edit Profile) are kept.
  final List<String> languages = [];

  bool isSaving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  /// An existing account already has some of this - don't make them
  /// type it twice.
  Future<void> _prefill() async {
    final row = await AuthService.profile();

    if (!mounted || row == null) return;

    String text(String key) => (row[key] as String?)?.trim() ?? "";

    final savedBirth = DateTime.tryParse(text("date_of_birth"));
    final savedGender = Gender.of(row);

    setState(() {
      if (nameController.text.isEmpty) nameController.text = text("full_name");
      if (cityController.text.isEmpty) cityController.text = text("home_city");
      if (phoneController.text.isEmpty) phoneController.text = text("phone");

      if (savedBirth != null) {
        dateOfBirth = savedBirth;
        dateOfBirthSaved = true;
      }

      if (savedGender != null) {
        gender = savedGender;
        genderSaved = true;
        genderStored = Gender.isValid(row["gender"]);
      }

      if (languages.isEmpty) {
        languages.addAll(Languages.parse(text("languages")));
      }
    });
  }

  Future<void> _pickDateOfBirth() async {
    final latest = AuthService.latestAllowedBirthDate;
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: dateOfBirth ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: latest,
      helpText: "Date of birth - you must be 18 or older",
    );

    if (picked != null) setState(() => dateOfBirth = picked);
  }

  void _toggleLanguage(String language) {
    setState(() {
      if (!languages.remove(language)) languages.add(language);
      if (languages.isNotEmpty && error == _languagesError) error = null;
    });
  }

  Future<void> _signOut() async {
    final navigator = Navigator.of(context);

    await AuthService.signOut();

    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (route) => false,
    );
  }

  @override
  void dispose() {
    nameController.dispose();
    cityController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  static const String _genderError = "Please choose your gender.";
  static const String _languagesError =
      "Please pick at least one language you speak.";

  Future<void> _save() async {
    final name = nameController.text.trim();

    if (name.isEmpty) {
      setState(() => error = "Please enter your name.");
      return;
    }

    final born = dateOfBirth;

    if (born == null) {
      setState(
        () => error =
            "Please add your date of birth - Batasari is for people 18 "
            "and older.",
      );
      return;
    }

    if (!dateOfBirthSaved && born.isAfter(AuthService.latestAllowedBirthDate)) {
      setState(
        () => error = "Sorry - you need to be 18 or older to use Batasari.",
      );
      return;
    }

    if (!Gender.isValid(gender)) {
      setState(() => error = _genderError);
      return;
    }

    if (languages.isEmpty) {
      setState(() => error = _languagesError);
      return;
    }

    setState(() {
      isSaving = true;
      error = null;
    });

    final ok = await AuthService.updateProfile(
      displayName: name,
      homeCity: cityController.text.trim(),
      phone: phoneController.text.trim(),
      // Saved ones are locked in the database; sending them again would
      // only risk tripping that lock.
      dateOfBirth: dateOfBirthSaved ? null : born,
      gender: genderStored ? null : gender,
      languages: Languages.join(languages),
    );

    if (!mounted) {
      return;
    }

    if (!ok) {
      setState(() {
        isSaving = false;
        error = "Could not save your details. Please try again.";
      });

      return;
    }

    if (widget.fromHome) {
      Navigator.pop(context);
      return;
    }

    _goHome();
  }

  void _goHome() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: AppRoutes.home),
        builder: (_) => const HomeScreen(justLoggedIn: true),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(canPop: !widget.fromHome, child: _page(context));
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 28),

          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Almost there",
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
              ),

              const SizedBox(height: 8),

              Text(
                "A few details so travellers know who they're going with. "
                "You must be 18 or older. You can change your name and "
                "city later from your profile.",
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.5,
                  color: Colors.grey.shade600,
                ),
              ),

              const SizedBox(height: 28),

              _field(
                controller: nameController,
                label: "Full name",
                icon: Icons.person_outline,
                textCapitalization: TextCapitalization.words,
                autofocus: true,
              ),

              const SizedBox(height: 14),

              InkWell(
                onTap: dateOfBirthSaved ? null : _pickDateOfBirth,
                borderRadius: BorderRadius.circular(14),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: "Date of birth",
                    helperText: dateOfBirthSaved
                        ? "Saved. It can't be changed - ask support if "
                              "it's wrong. Only your age is shown."
                        : "You must be 18 or older. Only your age is shown "
                              "to others, never the date.",
                    helperMaxLines: 2,
                    prefixIcon: const Icon(Icons.cake_outlined),
                    suffixIcon: dateOfBirthSaved
                        ? const Icon(Icons.lock_outline, size: 18)
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF7F8FC),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                  ),
                  child: Text(
                    dateOfBirth == null
                        ? "Tap to choose"
                        : "${dateOfBirth!.day}/${dateOfBirth!.month}/${dateOfBirth!.year}",
                    style: TextStyle(
                      fontSize: 15,
                      color: dateOfBirth == null
                          ? Colors.grey.shade600
                          : Colors.black87,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              _label("Gender"),

              const SizedBox(height: 10),

              if (genderSaved)
                Chip(
                  avatar: const Icon(Icons.lock_outline, size: 16),
                  label: Text(Gender.label(gender)!),
                  backgroundColor: AppTheme.primaryWash,
                  side: BorderSide.none,
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in Gender.values)
                      ChoiceChip(
                        label: Text(Gender.label(value)!),
                        selected: gender == value,
                        onSelected: (_) => setState(() {
                          gender = value;
                          if (error == _genderError) error = null;
                        }),
                      ),
                  ],
                ),

              const SizedBox(height: 8),

              _hint(
                genderSaved
                    ? "Shown on your profile. It can't be changed - ask "
                          "support if it's wrong."
                    : "Shown on your profile. It can't be changed later, "
                          "so please choose carefully.",
              ),

              const SizedBox(height: 24),

              _label("Languages you speak"),

              const SizedBox(height: 10),

              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final language in Languages.offered)
                    FilterChip(
                      label: Text(language),
                      selected: languages.contains(language),
                      onSelected: (_) => _toggleLanguage(language),
                    ),
                  // Ones added in Edit Profile that aren't offered here.
                  for (final language in languages)
                    if (!Languages.offered.contains(language))
                      FilterChip(
                        label: Text(language),
                        selected: true,
                        onSelected: (_) => _toggleLanguage(language),
                      ),
                ],
              ),

              const SizedBox(height: 8),

              _hint(
                "Pick at least one. Shown on your profile, so travellers "
                "know you can talk. Add others later in Edit Profile.",
              ),

              const SizedBox(height: 24),

              _field(
                controller: cityController,
                label: "Home city (optional)",
                icon: Icons.location_city_outlined,
                textCapitalization: TextCapitalization.words,
              ),

              const SizedBox(height: 14),

              _field(
                controller: phoneController,
                label: "Phone (optional)",
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),

              if (error != null) ...[
                const SizedBox(height: 14),

                Text(
                  error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ],

              const SizedBox(height: 28),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          "Continue",
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 10),

              Center(
                child: TextButton(
                  onPressed: isSaving ? null : _signOut,
                  child: const Text("Not now - sign out"),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    );
  }

  Widget _hint(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        height: 1.45,
        color: Colors.grey.shade600,
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextCapitalization textCapitalization = TextCapitalization.none,
    TextInputType? keyboardType,
    bool autofocus = false,
  }) {
    return TextField(
      controller: controller,
      textCapitalization: textCapitalization,
      keyboardType: keyboardType,
      autofocus: autofocus,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: const Color(0xFFF7F8FC),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
      ),
    );
  }
}
