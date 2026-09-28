import 'package:flutter/material.dart';

import '../../services/block_service.dart';
import '../../theme/app_theme.dart';

/// The people you've blocked, with Unblock. Real rows from user_blocks -
/// it replaced a Blocked Users screen that listed two invented people.
class BlockedPeopleScreen extends StatefulWidget {
  const BlockedPeopleScreen({super.key});

  @override
  State<BlockedPeopleScreen> createState() => _BlockedPeopleScreenState();
}

class _BlockedPeopleScreenState extends State<BlockedPeopleScreen> {
  List<BlockedPerson>? _people;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final people = await BlockService.blockedPeople();
    if (mounted) setState(() => _people = people);
  }

  Future<void> _unblock(BlockedPerson p) async {
    final ok = await BlockService.unblock(p.id);

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? "${p.name} is unblocked." : "Couldn't unblock. Try again.",
        ),
      ),
    );

    if (ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(title: const Text("Blocked people"), centerTitle: true),
      body: people == null
          ? const Center(child: CircularProgressIndicator())
          : people.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  "You haven't blocked anyone.\n\nTo block someone, use the "
                  "menu on their trip, their join request, or in a squad's "
                  "member list.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: people.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final p = people[i];

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.primaryWash,
                      backgroundImage: (p.avatarUrl?.isNotEmpty ?? false)
                          ? NetworkImage(p.avatarUrl!)
                          : null,
                      child: (p.avatarUrl?.isNotEmpty ?? false)
                          ? null
                          : const Icon(Icons.person, color: AppTheme.primary),
                    ),
                    title: Text(p.name),
                    trailing: TextButton(
                      onPressed: () => _unblock(p),
                      child: const Text("Unblock"),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
