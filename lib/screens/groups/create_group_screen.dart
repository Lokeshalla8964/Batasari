import 'package:flutter/material.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'squad_chat_screen.dart';
import '../../routing/route_names.dart';
import '../../services/auth_service.dart';
import '../../services/squad_service.dart';
import '../premium/premium_upsell_dialog.dart';
import '../../theme/app_theme.dart';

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
  final TextEditingController fromCityController = TextEditingController(
    text: "Hyderabad",
  );

  /// Optional. With dates, the squad shows up in "This weekend" and its
  /// recap knows how long the trip was.
  DateTimeRange? tripDates;

  bool saving = false;

  bool isPublic = true;

  String joinMethod = "Anyone Can Join";

  String maxMembers = "15";

  bool useCustomMembers = false;
  bool acceptedRules = false;

  /// Free groups top out at 15. A larger cap is what Batasari Premium
  /// sells for group organisers, so anything past it goes through the
  /// same upsell dialog the rest of the app uses rather than a silent
  /// block.
  static const int freeMemberCap = 15;

  bool isPremium = false;

  @override
  void initState() {
    super.initState();
    _loadPremium();
  }

  Future<void> _loadPremium() async {
    final premium = await AuthService.isPremium();

    if (!mounted) return;

    setState(() => isPremium = premium);
  }

  @override
  void dispose() {
    groupNameController.dispose();
    destinationController.dispose();
    descriptionController.dispose();
    customMembersController.dispose();
    fromCityController.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Create Squad',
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
              // No photo picker here: it used to say "Add Group Photo"
              // above an icon that did nothing when tapped, and squads
              // have nowhere to store one.
              const Text(
                'A squad is the people going on one trip together - '
                'with its own chat and a shared cost split.',
                style: TextStyle(color: AppTheme.muted, height: 1.4),
              ),

              const SizedBox(height: 20),

              // ============================================================
              // GROUP NAME
              // ============================================================
              TextFormField(
                controller: groupNameController,
                maxLength: 60,
                decoration: const InputDecoration(
                  labelText: 'Squad name',
                  hintText: 'Araku monsoon ride',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Give your squad a name';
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
              // FROM + DATES
              // ============================================================
              TextFormField(
                controller: fromCityController,
                decoration: const InputDecoration(
                  labelText: 'Starting from',
                  border: OutlineInputBorder(),
                ),
              ),

              const SizedBox(height: 18),

              InkWell(
                onTap: _pickDates,
                borderRadius: BorderRadius.circular(4),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Trip dates (optional)',
                    border: const OutlineInputBorder(),
                    suffixIcon: tripDates == null
                        ? const Icon(Icons.calendar_month)
                        : IconButton(
                            tooltip: 'Clear dates',
                            onPressed: () => setState(() => tripDates = null),
                            icon: const Icon(Icons.close),
                          ),
                  ),
                  child: Text(
                    tripDates == null ? 'Pick dates' : _formatRange(tripDates!),
                    style: TextStyle(
                      color: tripDates == null ? AppTheme.muted : AppTheme.ink,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 18),

              // ============================================================
              // DESCRIPTION
              // ============================================================
              TextFormField(
                controller: descriptionController,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: "What's the plan? (optional)",
                  border: OutlineInputBorder(),
                ),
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
                      title: const Text('🌍 Public squad'),
                      subtitle: const Text(
                        'Anyone can find and join/request to join',
                      ),
                    ),

                    RadioListTile<bool>(
                      value: false,
                      title: const Text('🔒 Private squad'),
                      subtitle: const Text(
                        'Only people with the invite code can join',
                      ),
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
                decoration: InputDecoration(
                  labelText: 'Maximum Members',
                  border: const OutlineInputBorder(),
                  helperText: isPremium
                      ? null
                      : 'Free groups top out at $freeMemberCap. '
                            'Premium unlocks more.',
                ),
                items: const [
                  DropdownMenuItem<String>(value: '10', child: Text('10')),
                  DropdownMenuItem<String>(value: '15', child: Text('15')),
                  DropdownMenuItem<String>(
                    value: '20',
                    child: _MemberOptionLabel('20'),
                  ),
                  DropdownMenuItem<String>(
                    value: '50',
                    child: _MemberOptionLabel('50'),
                  ),
                  DropdownMenuItem<String>(
                    value: '100',
                    child: _MemberOptionLabel('100'),
                  ),
                ],
                onChanged: (value) async {
                  if (value == null) {
                    return;
                  }

                  final wantsMore =
                      (int.tryParse(value) ?? 0) > freeMemberCap;

                  if (wantsMore && !isPremium) {
                    await PremiumUpsellDialog.show(context);

                    // The dropdown's own state does not change - it
                    // still shows the old value, since the group was
                    // never actually upgraded. Re-check in case they
                    // bought it from the dialog just now.
                    if (!mounted) return;

                    final premiumNow = await AuthService.isPremium();

                    if (!mounted) return;

                    if (!premiumNow) return;

                    setState(() => isPremium = true);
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
                  'I agree to Batasari Community Guidelines',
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
                  onPressed: saving ? null : _createGroup,
                  child: saving
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text(
                          'Create Squad',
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

  String _formatRange(DateTimeRange range) {
    String d(DateTime x) => '${x.day}/${x.month}/${x.year}';

    return range.start == range.end
        ? d(range.start)
        : '${d(range.start)} - ${d(range.end)}';
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: tripDates,
    );

    if (picked != null && mounted) {
      setState(() => tripDates = picked);
    }
  }

  Future<void> _createGroup() async {
    final isValid = _formKey.currentState?.validate() ?? false;

    if (!isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill the required fields.')),
      );

      return;
    }

    if (!acceptedRules) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the Batasari Community Guidelines.'),
        ),
      );

      return;
    }

    setState(() => saving = true);

    try {
      final squad = await SquadService.create(
        name: groupNameController.text,
        destination: destinationController.text,
        description: descriptionController.text,
        fromCity: fromCityController.text,
        startDate: tripDates?.start,
        endDate: tripDates?.end,
        isPublic: isPublic,
        openToAnyone: joinMethod == 'Anyone Can Join',
        maxMembers: int.tryParse(maxMembers) ?? freeMemberCap,
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          settings: const RouteSettings(name: kSquadChatRouteName),
          builder: (_) => SquadChatScreen(squad: squad),
        ),
      );
    } on PostgrestException catch (e) {
      if (!mounted) return;

      setState(() => saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not create the squad: ${e.message}')),
      );
    } catch (_) {
      if (!mounted) return;

      setState(() => saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not create the squad. Check your connection.'),
        ),
      );
    }
  }
}

/// A dropdown option above the free cap, marked so it reads as a
/// premium tier while still being visible - showing what premium
/// unlocks converts better than hiding it entirely.
class _MemberOptionLabel extends StatelessWidget {
  final String value;

  const _MemberOptionLabel(this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value),
        const SizedBox(width: 6),
        Icon(Icons.workspace_premium, size: 15, color: Colors.amber.shade700),
      ],
    );
  }
}
