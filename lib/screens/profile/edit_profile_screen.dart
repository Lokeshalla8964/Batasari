import 'package:flutter/material.dart';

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
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                const CircleAvatar(
                  radius: 55,
                  backgroundImage: AssetImage("assets/profile.jpg"),
                ),

                CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.blue,
                  child: IconButton(
                    icon: const Icon(
                      Icons.camera_alt,
                      size: 18,
                      color: Colors.white,
                    ),
                    onPressed: () {},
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
