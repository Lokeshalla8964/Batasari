import 'package:flutter/material.dart';

import '../../models/passenger_model.dart';
import '../../services/passenger_service.dart';
import '../payment/add_passenger_screen.dart';
import '../../theme/app_theme.dart';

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
        builder: (_) => AddPassengerScreen(
          mode: traveller.mode,
          passenger: traveller,
        ),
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
              style: TextButton.styleFrom(foregroundColor: Colors.red),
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
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "Saved Travellers",
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt),
        label: const Text("Add traveller"),
      ),

      body: loading
          ? const Center(child: CircularProgressIndicator())
          : travellers.isEmpty
          ? _empty()
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: travellers.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                if (index == travellers.length) {
                  return _footnote();
                }

                return _card(travellers[index]);
              },
            ),
    );
  }

  Widget _card(Passenger traveller) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),

      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),

        leading: CircleAvatar(
          backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
          child: Text(
            traveller.fullName.trim().isEmpty
                ? "?"
                : traveller.fullName.trim()[0].toUpperCase(),
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
        ),

        title: Text(
          traveller.fullName,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),

        subtitle: Text(
          [
            traveller.phone,
            traveller.email,
            traveller.modeSummary,
          ].where((v) => v != null && v.isNotEmpty).join(" • "),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12),
        ),

        trailing: PopupMenuButton<String>(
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

        onTap: () => _edit(traveller),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.bookmark_border,
              size: 54,
              color: Colors.grey.shade400,
            ),

            const SizedBox(height: 14),

            const Text(
              "No saved travellers yet",
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),

            const SizedBox(height: 8),

            Text(
              "Tick \"Save this passenger for future trips\" while adding a "
              "passenger and they will appear here, ready to reuse on the "
              "next booking.",
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _footnote() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 14,
            color: Colors.grey.shade500,
          ),

          const SizedBox(width: 7),

          Expanded(
            child: Text(
              "Saved on this phone only - they do not sync to another "
              "device or survive reinstalling the app.",
              style: TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: Colors.grey.shade600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
