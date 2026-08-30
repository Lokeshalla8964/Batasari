import 'package:flutter/material.dart';
import '../../services/premium_gate.dart';
import '../notifications/notifications_screen.dart';
import 'personal_chat_screen.dart';
import '../groups/create_group_screen.dart';
import '../groups/group_data.dart';
import '../groups/group_chat_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  final TextEditingController _searchController = TextEditingController();

  // Empty until real conversations exist. This used to hold three
  // invented chats ("Rahul", "Priya", "Arjun") with fake unread
  // counts and online dots, shown to every user as if real people
  // were messaging them.
  final List<Map<String, dynamic>> chats = [];

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,

        title: const Text(
          "Chats",
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 26),
        ),

        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
            icon: const Icon(Icons.notifications_none),
          ),

          IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert)),
        ],
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const CreateGroupScreen()),
          );

          setState(() {
            // Refresh the state after returning from CreateGroupScreen
          });
        },

        icon: const Icon(Icons.group_add),

        label: const Text("Create Group"),
      ),

      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(15),

            child: TextField(
              controller: _searchController,

              decoration: InputDecoration(
                hintText: "Search Chats...",

                prefixIcon: const Icon(Icons.search),

                filled: true,

                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),

                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15),

            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey.shade200,

                borderRadius: BorderRadius.circular(30),
              ),

              child: TabBar(
                controller: _tabController,

                indicator: BoxDecoration(
                  color: Colors.blue,

                  borderRadius: BorderRadius.circular(30),
                ),

                labelColor: Colors.white,

                unselectedLabelColor: Colors.black,

                tabs: const [
                  Tab(text: "Personal"),

                  Tab(text: "Public"),

                  Tab(text: "Private"),
                ],
              ),
            ),
          ),

          const SizedBox(height: 15),

          Expanded(
            child: TabBarView(
              controller: _tabController,

              children: [
                _buildPersonalTab(),

                _buildPublicTab(),

                _buildPrivateTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Private messaging is a premium feature. Free accounts can see
  /// that conversations exist but must upgrade to open one.
  Future<void> _openChat(Map<String, dynamic> chat) async {
    final allowed = await PremiumGate.require(
      context,
      feature: "private messages",
      benefit:
          "Message other travellers directly, one to one. Free accounts "
          "can join group trip chats; private conversations are part of "
          "Premium.",
    );

    if (!allowed || !mounted) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PersonalChatScreen(name: chat["name"]),
      ),
    );
  }

  Widget _buildPersonalTab() {
    if (chats.isEmpty) {
      return _emptyChats();
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];

        return InkWell(
          onTap: () => _openChat(chat),

          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),

            padding: const EdgeInsets.all(12),

            decoration: BoxDecoration(
              color: Colors.white,

              borderRadius: BorderRadius.circular(18),

              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withValues(alpha: 0.10),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),

            child: Row(
              children: [
                Stack(
                  children: [
                    const CircleAvatar(
                      radius: 30,
                      child: Icon(Icons.person, size: 30),
                    ),

                    if (chat["online"])
                      Positioned(
                        right: 2,
                        bottom: 2,

                        child: Container(
                          width: 14,
                          height: 14,

                          decoration: BoxDecoration(
                            color: Colors.green,

                            border: Border.all(color: Colors.white, width: 2),

                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,

                    children: [
                      Row(
                        children: [
                          Text(
                            chat["name"],

                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          if (chat["verified"])
                            const Padding(
                              padding: EdgeInsets.only(left: 5),

                              child: Icon(
                                Icons.verified,
                                color: Colors.blue,
                                size: 18,
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: 3),

                      Text(
                        chat["trip"],

                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                        ),
                      ),

                      const SizedBox(height: 4),

                      Text(
                        chat["message"],

                        maxLines: 1,

                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,

                  children: [
                    Text(
                      chat["time"],

                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),

                    const SizedBox(height: 8),

                    if (chat["unread"] > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),

                        decoration: BoxDecoration(
                          color: Colors.red,

                          borderRadius: BorderRadius.circular(20),
                        ),

                        child: Text(
                          chat["unread"].toString(),

                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPublicTab() {
    final publicGroups = groups.where((g) => g.isPublic).toList();

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: publicGroups.length,
      itemBuilder: (context, index) {
        final group = publicGroups[index];

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: ListTile(
            leading: const CircleAvatar(radius: 28, child: Icon(Icons.public)),
            title: Text(
              group.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(group.members),
            trailing: ElevatedButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupChatScreen(groupName: group.name),
                  ),
                );
              },
              child: const Text("Join"),
            ),
          ),
        );
      },
    );
  }

  Widget _emptyChats() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 50,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "No conversations yet",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            Text(
              "When you connect with other travellers, your chats "
              "will appear here.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivateTab() {
    final privateGroups = groups.where((g) => !g.isPublic).toList();

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: privateGroups.length,
      itemBuilder: (context, index) {
        final group = privateGroups[index];

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 15, vertical: 6),
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          child: ListTile(
            leading: const CircleAvatar(radius: 28, child: Icon(Icons.lock)),
            title: Text(
              group.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(group.members),
            trailing: const Icon(Icons.arrow_forward_ios, size: 18),
            onTap: () {},
          ),
        );
      },
    );
  }
}
