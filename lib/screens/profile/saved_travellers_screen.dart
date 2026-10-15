import 'package:flutter/material.dart';

import '../../models/passenger_model.dart';
import '../../services/passenger_service.dart';
import '../payment/add_passenger_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// The address book behind AddPassengerScreen's "Saved travellers"
/// strip, so entries can be corrected or removed without starting a
/// booking just to reach them.
///
/// Editing here reuses AddPassengerScreen itself rather than growing a
/// second copy of the same form - that screen already writes to
/// SavedPassengerStore when the save checkbox is ticked, so this list
/// only has to reload afterwards.
class SavedTravellersScreen extends StatefulWidget {
  const SavedTravellersScreen({super.key});

  @override
  State<SavedTravellersScreen> createState() => _SavedTravellersScreenState();
}

class _SavedTravellersScreenState extends State<SavedTravellersScreen> {
  List<Passenger> travellers = const [];

  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await SavedPassengerStore.load();

    if (!mounted) return;

    setState(() {
      travellers = SavedPassengerStore.all;
      loading = false;
    });
  }

  Future<void> _edit(Passenger traveller) async {
    await Navigator.push<Passenger>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AddPassengerScreen(mode: traveller.mode, passenger: traveller),
      ),
    );

    if (!mounted) return;

    await _load();
  }

  Future<void> _add() async {
    await Navigator.push<Passenger>(
      context,
      MaterialPageRoute(
        // Bus is the only bookable mode today, so it is the only form
        // worth filling in from here. TransportMode.selectable is the
        // one list to change when others come back.
        builder: (_) =>
            AddPassengerScreen(mode: TransportMode.selectable.first),
      ),
    );

    if (!mounted) return;

    await _load();
  }

  Future<void> _delete(Passenger traveller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text("Remove traveller?"),
          content: Text(
            "${traveller.fullName} will no longer be offered when adding a "
            "passenger. Trips already booked are not affected.",
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text("Cancel"),
            ),

            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(foregroundColor: context.look.danger),
              child: const Text("Remove"),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await SavedPassengerStore.remove(traveller);

    if (!mounted) return;

    await _load();

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text("Removed ${traveller.fullName}."),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const LookBar(),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt),
        label: const Text("Add traveller"),
      ),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 96),
        children: [
          const LookPageTitle(
            "Saved Travellers",
            hint: "Ready to reuse on your next booking.",
            padding: EdgeInsets.only(bottom: 20),
          ),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (travellers.isEmpty)
            _empty()
          else ...[
            LookRowGroup(children: [for (final t in travellers) _card(t)]),
            _footnote(),
          ],
        ],
      ),
    );
  }

  /// One traveller: their initial on their own colour, the name, how to
  /// reach them; the menu to edit or remove.
  Widget _card(Passenger traveller) {
    final l = context.look;
    final name = traveller.fullName.trim();

    return InkWell(
      onTap: () => _edit(traveller),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
        child: Row(
          children: [
            LookAvatar(name: name.isEmpty ? "?" : name, radius: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    traveller.fullName,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: l.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      traveller.phone,
                      traveller.email,
                      traveller.modeSummary,
                    ].where((v) => v != null && v.isNotEmpty).join(" • "),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: l.soft),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == "edit") {
                  _edit(traveller);
                } else {
                  _delete(traveller);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: "edit", child: Text("Edit")),
                PopupMenuItem(value: "delete", child: Text("Remove")),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    return const LookEmpty(
      icon: Icons.bookmark_border,
      title: "No saved travellers yet",
      hint:
          "Tick \"Save this passenger for future trips\" while adding a "
          "passenger and they will appear here, ready to reuse on the "
          "next booking.",
    );
  }

  Widget _footnote() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 14, color: context.look.soft),

          const SizedBox(width: 7),

          Expanded(
            child: Text(
              "Saved on this phone only - they do not sync to another "
              "device or survive reinstalling the app.",
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
                color: context.look.soft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
