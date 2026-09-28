import 'package:flutter/material.dart';

import '../../services/about_service.dart';
import '../../services/auth_service.dart';
import '../../services/photo_picker_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/user_avatar.dart';

/// Edit your profile, including "About me" - the part other travellers
/// see on your trips and join requests.
///
/// Loads and saves the profile itself. It used to hand the fields back
/// to ProfileScreen, which saved only name, city and phone - so edits
/// to languages, interests and favourite destination were silently
/// lost. Email is shown but not editable here: it's the sign-in
/// address.
///
/// Never asks for income, religion or caste.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _occupation = TextEditingController();
  final _bio = TextEditingController();
  final _languages = TextEditingController();
  final _interests = TextEditingController();
  final _favourite = TextEditingController();

  String _email = "";
  DateTime? _dateOfBirth;
  String? _budget;
  String? _pace;

  bool _loading = true;
  bool _saving = false;
  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final row = await AuthService.profile();

    if (!mounted) return;

    String value(String key) {
      final v = row?[key];
      return v is String ? v : "";
    }

    setState(() {
      _name.text = value("full_name").isNotEmpty
          ? value("full_name")
          : AuthService.displayName;
      _email = value("email").isNotEmpty
          ? value("email")
          : (AuthService.email ?? "");
      _phone.text = value("phone");
      _city.text = value("home_city");
      _occupation.text = value("occupation");
      _bio.text = value("bio");
      _languages.text = value("languages");
      _interests.text = value("travel_interests");
      _favourite.text = value("favourite_destination");
      _dateOfBirth = DateTime.tryParse(value("date_of_birth"));
      _budget = row?["travel_budget"] as String?;
      _pace = row?["travel_pace"] as String?;
      _loading = false;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _city,
      _occupation,
      _bio,
      _languages,
      _interests,
      _favourite,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _changePhoto() async {
    if (_isUploadingPhoto) return;

    final picked = await PhotoPickerService.pick(context);

    if (picked == null || !mounted) return;

    setState(() => _isUploadingPhoto = true);

    final url = await AuthService.uploadAvatar(
      bytes: picked.bytes,
      fileName: picked.fileName,
    );

    if (!mounted) return;

    setState(() => _isUploadingPhoto = false);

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

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();

    final picked = await showDatePicker(
      context: context,
      initialDate: _dateOfBirth ?? DateTime(now.year - 25, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: DateTime(now.year - 16, now.month, now.day),
      helpText: "Date of birth - only your age is shown",
    );

    if (picked != null) setState(() => _dateOfBirth = picked);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Please add your name.")));
      return;
    }

    setState(() => _saving = true);

    final basics = await AuthService.updateProfile(
      displayName: _name.text.trim(),
      homeCity: _city.text.trim(),
      phone: _phone.text.trim(),
    );

    final details = await AuthService.saveProfileDetails({
      "occupation": _occupation.text,
      "bio": _bio.text,
      "languages": _languages.text,
      "travel_interests": _interests.text,
      "favourite_destination": _favourite.text,
      "date_of_birth": _dateOfBirth?.toIso8601String().substring(0, 10),
      "travel_budget": _budget,
      "travel_pace": _pace,
    });

    final me = AuthService.user?.id;
    if (me != null) AboutService.forget(me);

    if (!mounted) return;

    setState(() => _saving = false);

    if (basics && details) {
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Could not save your profile. Please try again."),
        ),
      );
    }
  }

  Widget _field(
    String label,
    IconData icon,
    TextEditingController controller, {
    String? hint,
    int maxLines = 1,
    int? maxLength,
    TextInputType? keyboard,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        maxLength: maxLength,
        keyboardType: keyboard,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  Widget _heading(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppTheme.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }

  Widget _choice(
    String? current,
    List<(String, String)> options,
    ValueChanged<String?> onChanged,
  ) {
    return Wrap(
      spacing: 8,
      children: [
        for (final (value, label) in options)
          ChoiceChip(
            label: Text(label),
            selected: current == value,
            onSelected: (on) => onChanged(on ? value : null),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    const months = [
      "Jan",
      "Feb",
      "Mar",
      "Apr",
      "May",
      "Jun",
      "Jul",
      "Aug",
      "Sep",
      "Oct",
      "Nov",
      "Dec",
    ];

    return Scaffold(
      appBar: AppBar(title: const Text("Edit Profile"), centerTitle: true),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        UserAvatar(radius: 55, onEdit: _changePhoto),
                        if (_isUploadingPhoto)
                          Container(
                            width: 110,
                            height: 110,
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

                  const SizedBox(height: 22),

                  _heading(
                    "Your details",
                    "Your name and photo are what other travellers see first.",
                  ),
                  _field("Full name", Icons.person_outline, _name),
                  _field(
                    "Phone",
                    Icons.phone_outlined,
                    _phone,
                    keyboard: TextInputType.phone,
                    hint: "Shared only after a join request is accepted",
                  ),
                  if (_email.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: "Email (sign-in address)",
                          prefixIcon: const Icon(Icons.alternate_email),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(_email),
                      ),
                    ),

                  _heading(
                    "About me",
                    "Shown to travellers on your trips and join requests, "
                        "so they know who they'd travel with. All optional.",
                  ),
                  _field(
                    "A line about you",
                    Icons.format_quote_outlined,
                    _bio,
                    hint: "e.g. Weekend trekker, love temples and street food",
                    maxLines: 3,
                    maxLength: 200,
                  ),
                  _field(
                    "Occupation or employer",
                    Icons.work_outline,
                    _occupation,
                    hint: "e.g. Student, Software engineer at Infosys",
                    maxLength: 60,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: InkWell(
                      onTap: _pickDateOfBirth,
                      borderRadius: BorderRadius.circular(14),
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: "Date of birth",
                          helperText: "Only your age is shown - never the date",
                          prefixIcon: const Icon(Icons.cake_outlined),
                          suffixIcon: _dateOfBirth == null
                              ? null
                              : IconButton(
                                  tooltip: "Remove",
                                  icon: const Icon(Icons.close),
                                  onPressed: () =>
                                      setState(() => _dateOfBirth = null),
                                ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          _dateOfBirth == null
                              ? "Not added"
                              : "${_dateOfBirth!.day} ${months[_dateOfBirth!.month - 1]} ${_dateOfBirth!.year}",
                        ),
                      ),
                    ),
                  ),
                  _field("Home city", Icons.home_outlined, _city),
                  _field(
                    "Languages you speak",
                    Icons.translate,
                    _languages,
                    hint: "e.g. Telugu, Hindi, English",
                  ),
                  _field(
                    "Travel interests",
                    Icons.travel_explore,
                    _interests,
                    hint: "e.g. Treks, temples, beaches, food",
                  ),
                  _field(
                    "Favourite destination",
                    Icons.favorite_border,
                    _favourite,
                  ),

                  const Text(
                    "How you like to travel",
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  _choice(_budget, const [
                    ("budget", "Budget"),
                    ("comfort", "Comfort"),
                  ], (v) => setState(() => _budget = v)),
                  const SizedBox(height: 8),
                  _choice(_pace, const [
                    ("planner", "Planner"),
                    ("spontaneous", "Spontaneous"),
                  ], (v) => setState(() => _pace = v)),

                  const SizedBox(height: 26),

                  SizedBox(
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined),
                      label: const Text(
                        "Save changes",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 50),
                    ),
                    child: const Text("Cancel"),
                  ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}
