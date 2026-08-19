import 'package:flutter/material.dart';

class BlockedUser {
  final String name;
  final String reason;
  final String blockedDate;

  BlockedUser({
    required this.name,
    required this.reason,
    required this.blockedDate,
  });
}

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final TextEditingController searchController = TextEditingController();

  List<BlockedUser> blockedUsers = [
    BlockedUser(
      name: "Rahul Kumar",
      reason: "Spam",
      blockedDate: "15 Jul 2026",
    ),
    BlockedUser(
      name: "Priya Sharma",
      reason: "Harassment",
      blockedDate: "02 Jun 2026",
    ),
  ];

  List<BlockedUser> filteredUsers = [];

  @override
  void initState() {
    super.initState();
    filteredUsers = List.from(blockedUsers);
  }

  void searchUsers(String value) {
    setState(() {
      filteredUsers = blockedUsers
          .where(
            (user) => user.name.toLowerCase().contains(value.toLowerCase()),
          )
          .toList();
    });
  }

  void unblockUser(BlockedUser user) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Unblock User"),
        content: Text("Are you sure you want to unblock ${user.name}?"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                blockedUsers.remove(user);
                filteredUsers.remove(user);
              });

              Navigator.pop(context);

              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text("${user.name} has been unblocked.")),
              );
            },
            child: const Text("Unblock"),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(title: const Text("Blocked Users"), centerTitle: true),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: searchController,
              onChanged: searchUsers,
              decoration: InputDecoration(
                hintText: "Search blocked users...",
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),

          Expanded(
            child: filteredUsers.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.block, size: 70, color: Colors.grey),
                        SizedBox(height: 15),
                        Text(
                          "No blocked users found.",
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: filteredUsers.length,
                    itemBuilder: (context, index) {
                      final user = filteredUsers[index];

                      return Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const CircleAvatar(
                                    radius: 28,
                                    child: Icon(Icons.person),
                                  ),

                                  const SizedBox(width: 15),

                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 18,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text("Reason: ${user.reason}"),
                                        Text("Blocked: ${user.blockedDate}"),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 18),

                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    unblockUser(user);
                                  },
                                  icon: const Icon(Icons.lock_open),
                                  label: const Text("Unblock"),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
