import 'package:flutter/material.dart';

import 'group_chat_screen.dart';
import '../groups/group_model.dart';
import '../groups/group_data.dart';

class CreateGroupScreen extends StatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  State<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends State<CreateGroupScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController groupNameController = TextEditingController();
  final TextEditingController destinationController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController customMembersController = TextEditingController();

  bool isPublic = true;

  String joinMethod = "Anyone Can Join";

  String maxMembers = "20";

  bool useCustomMembers = false;
  bool acceptedRules = false;

  @override
  void dispose() {
    groupNameController.dispose();
    destinationController.dispose();
    descriptionController.dispose();
    customMembersController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Create Group',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ============================================================
              // GROUP PHOTO
              // ============================================================
              Center(
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 45,
                      backgroundColor: Colors.blue.shade50,
                      child: const Icon(Icons.camera_alt, size: 35),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Add Group Photo',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 25),

              // ============================================================
              // GROUP NAME
              // ============================================================
              TextFormField(
                controller: groupNameController,
                decoration: const InputDecoration(
                  labelText: 'Group Name',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Group Name is required';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // ============================================================
              // DESTINATION
              // ============================================================
              TextFormField(
                controller: destinationController,
                decoration: const InputDecoration(
                  labelText: 'Destination',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Destination is required';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 18),

              // ============================================================
              // DESCRIPTION
              // ============================================================
              TextFormField(
                controller: descriptionController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Description is required';
                  }

                  return null;
                },
              ),

              const SizedBox(height: 25),

              // ============================================================
              // PRIVACY
              // ============================================================
              const Text(
                'Privacy',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),

              const SizedBox(height: 8),

              RadioGroup<bool>(
                groupValue: isPublic,
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }

                  setState(() {
                    isPublic = value;
                  });

                  debugPrint(
                    'CreateGroupScreen: Privacy changed to '
                    '${value ? "Public" : "Private"}',
                  );
                },
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      value: true,
                      title: const Text('🌍 Public Group'),
                      subtitle: const Text(
                        'Anyone can find and join/request to join',
                      ),
                    ),

                    RadioListTile<bool>(
                      value: false,
                      title: const Text('🔒 Private Group'),
                      subtitle: const Text('Only invited members can join'),
                    ),
                  ],
                ),
              ),

              // ============================================================
              // JOIN METHOD
              // ============================================================
              if (isPublic) ...[
                const SizedBox(height: 15),

                DropdownButtonFormField<String>(
                  initialValue: joinMethod,
                  decoration: const InputDecoration(
                    labelText: 'Join Method',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem<String>(
                      value: 'Anyone Can Join',
                      child: Text('Anyone Can Join'),
                    ),
                    DropdownMenuItem<String>(
                      value: 'Admin Approval',
                      child: Text('Admin Approval Required'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }

                    setState(() {
                      joinMethod = value;
                    });

                    debugPrint(
                      'CreateGroupScreen: Join method changed to $value',
                    );
                  },
                ),

                const SizedBox(height: 18),
              ],

              // ============================================================
              // MAXIMUM MEMBERS
              // ============================================================
              DropdownButtonFormField<String>(
                initialValue: maxMembers,
                decoration: const InputDecoration(
                  labelText: 'Maximum Members',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem<String>(value: '10', child: Text('10')),
                  DropdownMenuItem<String>(value: '20', child: Text('20')),
                  DropdownMenuItem<String>(value: '50', child: Text('50')),
                  DropdownMenuItem<String>(value: '100', child: Text('100')),
                ],
                onChanged: (value) {
                  if (value == null) {
                    return;
                  }

                  setState(() {
                    maxMembers = value;
                  });

                  debugPrint(
                    'CreateGroupScreen: Maximum members changed to $value',
                  );
                },
              ),

              const SizedBox(height: 20),

              // ============================================================
              // COMMUNITY GUIDELINES
              // ============================================================
              CheckboxListTile(
                value: acceptedRules,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I agree to TripConnect Community Guidelines',
                ),
                onChanged: (value) {
                  setState(() {
                    acceptedRules = value ?? false;
                  });

                  debugPrint(
                    'CreateGroupScreen: Community guidelines '
                    'accepted = $acceptedRules',
                  );
                },
              ),

              const SizedBox(height: 25),

              // ============================================================
              // CREATE GROUP BUTTON
              // ============================================================
              SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton(
                  onPressed: _createGroup,
                  child: const Text(
                    'Create Group',
                    style: TextStyle(fontSize: 18),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CREATE GROUP
  // ============================================================

  void _createGroup() {
    debugPrint('CreateGroupScreen: Create Group button pressed');

    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      debugPrint('CreateGroupScreen: Form validation failed');

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill all required fields.')),
      );

      return;
    }

    if (!acceptedRules) {
      debugPrint('CreateGroupScreen: Community guidelines not accepted');

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the TripConnect Community Guidelines.'),
        ),
      );

      return;
    }

    final groupName = groupNameController.text.trim();
    final destination = destinationController.text.trim();
    final description = descriptionController.text.trim();

    debugPrint('CreateGroupScreen: Group name = $groupName');
    debugPrint('CreateGroupScreen: Destination = $destination');
    debugPrint('CreateGroupScreen: Public = $isPublic');
    debugPrint('CreateGroupScreen: Join method = $joinMethod');
    debugPrint('CreateGroupScreen: Maximum members = $maxMembers');
    debugPrint('CreateGroupScreen: Description = $description');

    groups.add(
      GroupModel(name: groupName, isPublic: isPublic, members: '1 Member'),
    );

    debugPrint('CreateGroupScreen: Group added successfully');

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Group Created Successfully 🎉')),
    );

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => GroupChatScreen(groupName: groupName)),
    );
  }
}
