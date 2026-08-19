import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  Future<void> _openEmail() async {
    final Uri emailUri = Uri(
      scheme: 'mailto',
      path: 'support@tripconnect.com',
      queryParameters: {'subject': 'TripConnect Support Request'},
    );

    if (await canLaunchUrl(emailUri)) {
      await launchUrl(emailUri);
    }
  }

  Future<void> _makePhoneCall() async {
    final Uri phoneUri = Uri(scheme: 'tel', path: '+919999999999');

    if (await canLaunchUrl(phoneUri)) {
      await launchUrl(phoneUri);
    }
  }

  void _showTicketDialog(BuildContext context) {
    final TextEditingController subjectController = TextEditingController();

    final TextEditingController descriptionController = TextEditingController();

    String selectedIssue = 'Booking Issue';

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
                      value: selectedIssue,
                      decoration: InputDecoration(
                        labelText: 'Issue Type',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'Booking Issue',
                          child: Text('Booking Issue'),
                        ),
                        DropdownMenuItem(
                          value: 'Payment Issue',
                          child: Text('Payment Issue'),
                        ),
                        DropdownMenuItem(
                          value: 'Hotel Issue',
                          child: Text('Hotel Issue'),
                        ),
                        DropdownMenuItem(
                          value: 'Restaurant Issue',
                          child: Text('Restaurant Issue'),
                        ),
                        DropdownMenuItem(
                          value: 'Transport Issue',
                          child: Text('Transport Issue'),
                        ),
                        DropdownMenuItem(
                          value: 'Account Issue',
                          child: Text('Account Issue'),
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
                  onPressed: () {
                    if (subjectController.text.trim().isEmpty ||
                        descriptionController.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please enter the subject and describe your issue.',
                          ),
                        ),
                      );
                      return;
                    }

                    Navigator.pop(dialogContext);

                    _showTicketCreatedDialog(context);
                  },
                  child: const Text('Submit Ticket'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showTicketCreatedDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          icon: const Icon(Icons.check_circle, size: 50, color: Colors.green),
          title: const Text('Ticket Submitted'),
          content: const Text(
            'Your support request has been submitted successfully.\n\n'
            'Our support team will review your issue and get back to you.',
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

  void _showFaqDialog(BuildContext context, String question, String answer) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(question),
          content: Text(answer),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context);
              },
              child: const Text('Close'),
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
                    'We are here to help with bookings, payments, '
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
              subtitle: const Text('Report a booking, payment or other issue'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showTicketDialog(context);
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
              subtitle: const Text('View your submitted support requests'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'My Tickets will be connected to the backend later.',
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Contact Us',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 10),

          // Email
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.email_outlined)),
              title: const Text(
                'Email Support',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('support@tripconnect.com'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: _openEmail,
            ),
          ),

          // Phone
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.phone_outlined)),
              title: const Text(
                'Call Support',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text('+91 99999 99999'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: _makePhoneCall,
            ),
          ),

          const SizedBox(height: 20),

          const Text(
            'Frequently Asked Questions',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 10),

          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('How can I cancel my booking?'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showFaqDialog(
                  context,
                  'How can I cancel my booking?',
                  'Open My Trips, select your booking and choose the cancellation option if it is available for that booking.',
                );
              },
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('What if my payment failed?'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showFaqDialog(
                  context,
                  'What if my payment failed?',
                  'If money was deducted but your booking was not confirmed, please raise a Payment Issue ticket. Our support team can check the transaction.',
                );
              },
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('I have a problem with my booking.'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showFaqDialog(
                  context,
                  'I have a problem with my booking.',
                  'You can raise a Booking Issue ticket and provide your booking details so our support team can investigate it.',
                );
              },
            ),
          ),

          Card(
            child: ListTile(
              leading: const Icon(Icons.help_outline),
              title: const Text('How do I contact TripConnect?'),
              trailing: const Icon(Icons.arrow_forward_ios, size: 18),
              onTap: () {
                _showFaqDialog(
                  context,
                  'How do I contact TripConnect?',
                  'You can contact us through email or call support from the Contact Us section.',
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
