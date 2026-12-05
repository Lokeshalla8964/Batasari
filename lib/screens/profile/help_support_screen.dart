import '../../routing/route_names.dart';
import '../support/support_chat_screen.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/support_service.dart';
import '../support/my_tickets_screen.dart';
import '../../widgets/app_tour.dart';
import '../../widgets/buddy/buddy_avatar.dart';
import '../../widgets/buddy/buddy_painter.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  void _showTicketDialog(BuildContext context) {
    final TextEditingController subjectController = TextEditingController();

    final TextEditingController descriptionController = TextEditingController();

    String selectedIssue = 'Trips & squads';

    bool sending = false;

    // These controllers are created fresh on every open, so without
    // disposing them when the dialog closes they leak each time.
    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Raise a Support Ticket'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedIssue,
                      decoration: InputDecoration(labelText: 'Issue Type'),
                      // 'Safety' tickets are urgent - answered within 30
                      // minutes (see set_ticket_sla in the database).
                      isExpanded: true,
                      items: const [
                        DropdownMenuItem(
                          value: 'Safety',
                          child: Text('Safety - report a person or a scam'),
                        ),
                        DropdownMenuItem(
                          value: 'Trips & squads',
                          child: Text('Trips, squads or chats'),
                        ),
                        DropdownMenuItem(
                          value: 'Payment Issue',
                          child: Text('Payment or Premium'),
                        ),
                        DropdownMenuItem(
                          value: 'Account Issue',
                          child: Text('My account or sign-in'),
                        ),
                        DropdownMenuItem(
                          value: 'App problem',
                          child: Text('Something isn\'t working'),
                        ),
                        DropdownMenuItem(value: 'Other', child: Text('Other')),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            selectedIssue = value;
                          });
                        }
                      },
                    ),

                    const SizedBox(height: 15),

                    TextField(
                      controller: subjectController,
                      decoration: InputDecoration(
                        labelText: 'Subject',
                        hintText: 'Enter your issue',
                      ),
                    ),

                    const SizedBox(height: 15),

                    TextField(
                      controller: descriptionController,
                      maxLines: 5,
                      decoration: InputDecoration(
                        labelText: 'Describe your issue',
                        hintText: 'Explain your problem clearly',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Cancel'),
                ),

                ElevatedButton(
                  onPressed: sending
                      ? null
                      : () async {
                          if (subjectController.text.trim().isEmpty ||
                              descriptionController.text.trim().isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Please enter the subject and describe '
                                  'your issue.',
                                ),
                              ),
                            );
                            return;
                          }

                          if (!AuthService.isSignedIn) {
                            Navigator.pop(dialogContext);
                            _showSignInNeeded(context);
                            return;
                          }

                          setDialogState(() => sending = true);

                          final id = await SupportService.raise(
                            subject: subjectController.text,
                            body: descriptionController.text,
                            category: selectedIssue,
                          );

                          if (!dialogContext.mounted) {
                            return;
                          }

                          Navigator.pop(dialogContext);

                          if (id == null) {
                            _showCouldNotSend(context);
                          } else {
                            _showTicketCreatedDialog(context);
                          }
                        },
                  child: sending
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Submit Ticket'),
                ),
              ],
            );
          },
        );
      },
    ).whenComplete(() {
      subjectController.dispose();
      descriptionController.dispose();
    });
  }

  void _showSignInNeeded(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.lock_outline, size: 44, color: context.look.navy),
        title: const Text('Sign in first'),
        content: const Text(
          'A ticket has to belong to an account so we can reply to you.',
          textAlign: TextAlign.center,
        ),
        actions: [
          Center(
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ),
        ],
      ),
    );
  }

  /// Says plainly that nothing was saved.
  ///
  /// The screen used to claim a ticket had been created when nothing
  /// had been sent anywhere, which left people waiting for a reply that
  /// was never coming. A failure has to read as a failure.
  void _showCouldNotSend(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.wifi_off, size: 44, color: context.look.danger),
        title: const Text('Could not send'),
        content: const Text(
          'Your ticket was not saved, so nobody has seen it.\n\n'
          'Check your connection and try again.',
          textAlign: TextAlign.center,
        ),
        actions: [
          Center(
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ),
        ],
      ),
    );
  }

  void _showTicketCreatedDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          icon: Icon(
            Icons.check_circle_outline,
            size: 50,
            color: context.look.success,
          ),
          title: const Text('Ticket raised'),
          content: const Text(
            'Our team can see it now and will reply in My Support Tickets.',
            textAlign: TextAlign.center,
          ),
          actions: [
            Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ),
          ],
        );
      },
    );
  }

  void _openLaddu(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const SupportChatScreen(),
        settings: const RouteSettings(name: kSupportChatRouteName),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.look;

    return Scaffold(
      appBar: const LookBar(),

      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          const LookPageTitle(
            'Help & Support',
            hint:
                'Trips, squads, payments, your account - we are here to '
                'help.',
            padding: EdgeInsets.zero,
          ),

          const SizedBox(height: 22),

          // Ask Laddu: the quickest answer, so the biggest.
          LookCard(
            onTap: () => _openLaddu(context),
            padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
            child: Row(
              children: [
                const BuddyAvatar(
                  size: 56,
                  pose: BuddyPose(face: BuddyFace.grin, rightArm: 1.3),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ask $kBuddyName',
                        style: LookText.heading(22, color: l.ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Instant answers, any time - and anything it cannot '
                        'answer goes to our team',
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.4,
                          color: l.soft,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.chevron_right_rounded, size: 22, color: l.faint),
              ],
            ),
          ),

          const LookSection(
            title: 'More help',
            size: 22,
            padding: EdgeInsets.only(top: 26, bottom: 14),
          ),

          LookRowGroup(
            children: [
              LookRow(
                icon: Icons.confirmation_number_outlined,
                title: 'Raise a Support Ticket',
                subtitle:
                    'A safety concern, a payment, your account or anything '
                    'else',
                onTap: () => _showTicketDialog(context),
              ),

              // App tour (1.0.7): replays the first-time tour from Home.
              LookRow(
                icon: Icons.tour_outlined,
                title: 'App tour',
                subtitle: 'A 30-second look at each tab',
                onTap: () {
                  if (!AuthService.isSignedIn) {
                    _showSignInNeeded(context);
                    return;
                  }

                  // Back to Home, where the tour runs over the tabs.
                  Navigator.popUntil(context, (route) => route.isFirst);
                  AppTour.replays.value++;
                },
              ),

              LookRow(
                icon: Icons.receipt_long,
                title: 'My Support Tickets',
                subtitle: 'See your tickets and our replies',
                onTap: () {
                  if (!AuthService.isSignedIn) {
                    _showSignInNeeded(context);
                    return;
                  }

                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MyTicketsScreen()),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
