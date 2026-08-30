import 'package:flutter/material.dart';

class QuietHoursScreen extends StatefulWidget {
  const QuietHoursScreen({super.key});

  @override
  State<QuietHoursScreen> createState() => _QuietHoursScreenState();
}

class _QuietHoursScreenState extends State<QuietHoursScreen> {
  bool quietHoursEnabled = false;
  bool muteConnectionRequests = true;
  bool muteChatNotifications = true;
  bool muteTripUpdates = false;

  TimeOfDay startTime = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay endTime = const TimeOfDay(hour: 7, minute: 0);

  Future<void> selectStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: startTime,
    );

    if (picked != null) {
      setState(() {
        startTime = picked;
      });
    }
  }

  Future<void> selectEndTime() async {
    final picked = await showTimePicker(context: context, initialTime: endTime);

    if (picked != null) {
      setState(() {
        endTime = picked;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(title: const Text("Quiet Hours"), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: SwitchListTile(
              value: quietHoursEnabled,
              onChanged: (value) {
                setState(() {
                  quietHoursEnabled = value;
                });
              },
              title: const Text(
                "Enable Quiet Hours",
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                "Silence Batasari notifications during selected hours.",
              ),
            ),
          ),

          const SizedBox(height: 20),

          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.nightlight_round),
                  title: const Text("Start Time"),
                  subtitle: Text(startTime.format(context)),
                  trailing: ElevatedButton(
                    onPressed: quietHoursEnabled ? selectStartTime : null,
                    child: const Text("Change"),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.wb_sunny_outlined),
                  title: const Text("End Time"),
                  subtitle: Text(endTime.format(context)),
                  trailing: ElevatedButton(
                    onPressed: quietHoursEnabled ? selectEndTime : null,
                    child: const Text("Change"),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  value: muteConnectionRequests,
                  onChanged: quietHoursEnabled
                      ? (value) {
                          setState(() {
                            muteConnectionRequests = value;
                          });
                        }
                      : null,
                  title: const Text("Mute Connection Requests"),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: muteChatNotifications,
                  onChanged: quietHoursEnabled
                      ? (value) {
                          setState(() {
                            muteChatNotifications = value;
                          });
                        }
                      : null,
                  title: const Text("Mute Chat Notifications"),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: muteTripUpdates,
                  onChanged: quietHoursEnabled
                      ? (value) {
                          setState(() {
                            muteTripUpdates = value;
                          });
                        }
                      : null,
                  title: const Text("Mute Trip Updates"),
                ),
              ],
            ),
          ),

          const SizedBox(height: 30),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                // These settings live in setState only - they are
                // gone when the screen closes. Saying "saved
                // successfully" was simply untrue.
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      "Quiet Hours are not saved yet. This will work "
                      "once accounts are enabled.",
                    ),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 4),
                  ),
                );
              },
              icon: const Icon(Icons.save),
              label: const Text("Save Settings"),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
