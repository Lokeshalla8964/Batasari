import 'package:flutter/material.dart';

import '../../data/member_data.dart';
import 'invite_member_screen.dart';
import '../../theme/app_theme.dart';

class GroupInfoScreen extends StatefulWidget {
  final String groupName;

  const GroupInfoScreen({super.key, required this.groupName});

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: const Text(
          "Group Info",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),

        child: Column(
          children: [
            const SizedBox(height: 10),

            // ============================================================
            // GROUP IMAGE
            // ============================================================
            Stack(
              children: [
                CircleAvatar(
                  radius: 55,
                  backgroundColor: AppTheme.primaryTint,
                  child: const Icon(Icons.groups, size: 55),
                ),

                Positioned(
                  bottom: 0,
                  right: 0,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppTheme.primary,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      onPressed: () {},
                      icon: const Icon(
                        Icons.camera_alt,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // ============================================================
            // GROUP NAME
            // ============================================================
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  widget.groupName,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(width: 8),

                IconButton(
                  icon: const Icon(Icons.edit, size: 22, color: AppTheme.primary),
                  onPressed: () {
                    // Rename functionality can be added later.
                  },
                ),
              ],
            ),

            const SizedBox(height: 6),

            // ============================================================
            // GROUP TYPE
            // ============================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),

              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(20),
              ),

              child: const Text(
                "🌍 Public Group",
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),

            const SizedBox(height: 30),

            // ============================================================
            // GROUP DETAILS
            // ============================================================
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),

              child: Padding(
                padding: const EdgeInsets.all(18),

                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.location_on, color: Colors.red),
                      title: const Text("Destination"),
                      subtitle: const Text("Hyderabad"),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(
                        Icons.calendar_month,
                        color: AppTheme.primary,
                      ),
                      title: const Text("Trip Date"),
                      subtitle: const Text("10 Aug 2026"),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(Icons.people, color: Colors.green),
                      title: const Text("Members"),
                      subtitle: const Text("1 / 20"),
                    ),

                    const Divider(),

                    ListTile(
                      leading: const Icon(
                        Icons.description,
                        color: Colors.orange,
                      ),
                      title: const Text("Description"),
                      subtitle: const Text(
                        "Weekend trip to Hyderabad. "
                        "Everyone is welcome!",
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            // ============================================================
            // QUICK ACTIONS
            // ============================================================
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                "Quick Actions",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),

            const SizedBox(height: 15),

            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),

              child: Column(
                children: [
                  // ======================================================
                  // VIEW MEMBERS
                  // ======================================================
                  ExpansionTile(
                    leading: const Icon(Icons.group),
                    title: const Text("View Members"),

                    children: [
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),

                        itemCount: groupMembers.length,

                        itemBuilder: (context, index) {
                          final member = groupMembers[index];

                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person),
                            ),

                            title: Text(member.name),

                            subtitle: Text(member.isAdmin ? "Admin" : "Member"),

                            trailing: member.isAdmin
                                ? const Icon(Icons.star, color: Colors.orange)
                                : null,
                          );
                        },
                      ),
                    ],
                  ),

                  const Divider(height: 1),

                  // ======================================================
                  // INVITE MEMBERS
                  // ======================================================
                  ListTile(
                    leading: const Icon(Icons.person_add),
                    title: const Text("Invite Members"),

                    trailing: const Icon(Icons.arrow_forward_ios, size: 18),

                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const InviteMemberScreen(),
                        ),
                      );
                    },
                  ),

                  const Divider(height: 1),

                  // ======================================================
                  // SHARED MEDIA
                  // ======================================================
                  ListTile(
                    leading: const Icon(Icons.photo_library),
                    title: const Text("Shared Media"),

                    trailing: const Icon(Icons.arrow_forward_ios, size: 18),

                    onTap: () {},
                  ),

                  const Divider(height: 1),

                  // ======================================================
                  // SHARE INVITE LINK
                  // ======================================================
                  ListTile(
                    leading: const Icon(Icons.link),
                    title: const Text("Share Invite Link"),

                    trailing: const Icon(Icons.arrow_forward_ios, size: 18),

                    onTap: () {},
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // ============================================================
            // GROUP MANAGEMENT
            // ============================================================
            Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),

              child: Column(
                children: [
                  // ======================================================
                  // LEAVE GROUP
                  // ======================================================
                  ListTile(
                    leading: const Icon(
                      Icons.exit_to_app,
                      color: Colors.orange,
                    ),

                    title: const Text("Leave Group"),

                    onTap: () async {
                      final leave = await showDialog<bool>(
                        context: context,

                        builder: (dialogContext) {
                          return AlertDialog(
                            title: const Text("Leave Group"),

                            content: const Text(
                              "Are you sure you want to leave this group?",
                            ),

                            actions: [
                              TextButton(
                                onPressed: () {
                                  Navigator.of(dialogContext).pop(false);
                                },

                                child: const Text("Cancel"),
                              ),

                              ElevatedButton(
                                onPressed: () {
                                  Navigator.of(dialogContext).pop(true);
                                },

                                child: const Text("Leave"),
                              ),
                            ],
                          );
                        },
                      );

                      // Make sure this screen is still active
                      // after the dialog closes.
                      if (!mounted) {
                        return;
                      }

                      if (leave == true) {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(content: Text("You left the group.")),
                        );

                        Navigator.of(this.context).pop();
                      }
                    },
                  ),

                  const Divider(height: 1),

                  // ======================================================
                  // REPORT GROUP
                  // ======================================================
                  ListTile(
                    leading: const Icon(Icons.report, color: Colors.red),

                    title: const Text("Report Group"),

                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Report submitted successfully."),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // ============================================================
            // VERSION
            // ============================================================
            const Text(
              "Batasari v1.0",
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
