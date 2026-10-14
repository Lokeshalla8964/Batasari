import '../../routing/route_names.dart';
import '../support/support_chat_screen.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/support_service.dart';
import '../support/my_tickets_screen.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_tour.dart';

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
              title: const Text(
                'Raise a Support Ticket',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: selectedIssue,
                      decoration: InputDecoration(
                        labelText: 'Issue Type',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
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
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),

                    const SizedBox(height: 15),

                    TextField(
                      controller: descriptionController,
                      maxLines: 5,
                      decoration: InputDecoration(
                        labelText: 'Describe your issue',
                        hintText: 'Explain your problem clearly',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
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
        icon: const Icon(Icons.lock_outline, size: 44, color: AppTheme.primary),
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
        icon: const Icon(Icons.wifi_off, size: 44, color: Color(0xFFDC2626)),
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
          icon: const Icon(
            Icons.check_circle_outline,
            size: 50,
            color: Color(0xFF059669),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Help & Support',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header
          Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Icon(Icons.support_agent, size: 55),

                  const SizedBox(height: 12),

                  const Text(
                    'How can we help you?',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),

                  const SizedBox(height: 8),

                  Text(
                    'We are here to help with trips, squads, payments, '
                    'accounts and other travel-related issues.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Get Help',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 10),

          // Ask Dari
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.transparent,
                child: ClipOval(
                  child: Image.asset(
                    'assets/brand/dari_avatar.png',
                    width: 40,
                    height: 40,
                  ),
                ),
              ),
              title: const Text(
                'Ask Dari',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Instant answers, any time - and anything it cannot '
                'answer goes to our team',
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const SupportChatScreen(),
                    settings: const RouteSettings(name: kSupportChatRouteName),
                  ),
                );
              },
            ),
          ),

          // Raise Ticket
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.confirmation_number_outlined),
              ),
              title: const Text(
                'Raise a Support Ticket',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'A safety concern, a payment, your account or anything else',
              ),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showTicketDialog(context);
              },
            ),
          ),

          // App tour (1.0.7): replays the first-time tour from Home.
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.tour_outlined)),
              title: const Text(
                'App tour',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('A 30-second look at each tab'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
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
          ),

          // My Tickets
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.receipt_long)),
              title: const Text(
                'My Support Tickets',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('See your tickets and our replies'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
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
          ),
        ],
      ),
    );
  }
}
