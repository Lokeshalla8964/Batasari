import 'package:flutter/material.dart';

import '../../services/block_service.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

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
    final l = context.look;
    final people = _people;

    return Scaffold(
      appBar: const LookBar(),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          const LookPageTitle("Blocked people", padding: EdgeInsets.zero),

          const SizedBox(height: 20),

          if (people == null)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (people.isEmpty)
            const LookEmpty(
              icon: Icons.block,
              title: "You haven't blocked anyone.",
              hint:
                  "To block someone, use the menu on their trip, their join "
                  "request, or in a squad's member list.",
            )
          else
            LookRowGroup(
              children: [
                for (final p in people)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                    child: Row(
                      children: [
                        LookAvatar(
                          name: p.name,
                          photo: p.avatarUrl,
                          radius: 20,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            p.name,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                              color: l.ink,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _unblock(p),
                          child: const Text("Unblock"),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
