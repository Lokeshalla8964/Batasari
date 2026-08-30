import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/photo_picker_service.dart';
import '../../widgets/user_avatar.dart';

class EditProfileScreen extends StatefulWidget {
  final String userName;
  final String email;
  final String phone;
  final String city;
  final String favouriteDestination;
  final String languages;
  final String travelInterests;

  const EditProfileScreen({
    super.key,
    required this.userName,
    required this.email,
    required this.phone,
    required this.city,
    required this.favouriteDestination,
    required this.languages,
    required this.travelInterests,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController nameController;
  late TextEditingController emailController;
  late TextEditingController phoneController;
  late TextEditingController cityController;
  late TextEditingController destinationController;
  late TextEditingController languageController;
  late TextEditingController interestController;

  bool _isUploadingPhoto = false;

  /// Pick, upload, and point the profile at the new photo. Every avatar
  /// in the app updates on its own - they all listen to
  /// AuthService.avatarUrl.
  Future<void> _changePhoto() async {
    if (_isUploadingPhoto) {
      return;
    }

    final picked = await PhotoPickerService.pick(context);

    if (picked == null || !mounted) {
      return;
    }

    setState(() => _isUploadingPhoto = true);

    final url = await AuthService.uploadAvatar(
      bytes: picked.bytes,
      fileName: picked.fileName,
    );

    if (!mounted) {
      return;
    }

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

  @override
  void initState() {
    super.initState();

    nameController = TextEditingController(text: widget.userName);

    emailController = TextEditingController(text: widget.email);

    phoneController = TextEditingController(text: widget.phone);

    cityController = TextEditingController(text: widget.city);

    destinationController = TextEditingController(
      text: widget.favouriteDestination,
    );

    languageController = TextEditingController(text: widget.languages);

    interestController = TextEditingController(text: widget.travelInterests);
  }

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    cityController.dispose();
    destinationController.dispose();
    languageController.dispose();
    interestController.dispose();

    super.dispose();
  }

  Widget buildField(
    String label,
    IconData icon,
    TextEditingController controller,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Edit Profile"), centerTitle: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            // Real photo with a working camera badge. This used to be a
            // generic person icon plus a camera button whose onPressed
            // was an empty no-op, so there was no way to set a photo.
            Stack(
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

            const SizedBox(height: 25),

            buildField("Full Name", Icons.person, nameController),

            buildField("Email", Icons.email, emailController),

            buildField("Phone", Icons.phone, phoneController),

            buildField("Home City", Icons.location_city, cityController),
            buildField(
              "Favourite Destination",
              Icons.favorite,
              destinationController,
            ),

            buildField("Languages", Icons.language, languageController),

            buildField(
              "Travel Interests",
              Icons.travel_explore,
              interestController,
            ),

            const SizedBox(height: 10),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.save),
                label: const Text(
                  "Save Changes",
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  Navigator.pop(context, {
                    "userName": nameController.text,
                    "email": emailController.text,
                    "phone": phoneController.text,
                    "city": cityController.text,
                    "favouriteDestination": destinationController.text,
                    "languages": languageController.text,
                    "travelInterests": interestController.text,
                  });
                },
              ),
            ),

            const SizedBox(height: 20),

            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(context);
              },
              icon: const Icon(Icons.close),
              label: const Text("Cancel"),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
