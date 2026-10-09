import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/launch_service.dart';
import '../../services/live_location_service.dart';
import '../../theme/app_theme.dart';

/// What family see when they open the private link a traveller sent
/// them (app.batasariapp.com/safe/<link>, supabase/v10): first name, the
/// trip, where and when - no sign-in, nothing else. Refreshes every 30
/// seconds, and says so plainly once sharing has stopped or the trip
/// is over.
class SafeLinkScreen extends StatefulWidget {
  const SafeLinkScreen({super.key, required this.token});

  final String token;

  /// Tests answer the link here instead of the database.
  @visibleForTesting
  static Future<dynamic> Function(String token)? debugFetch;

  @override
  State<SafeLinkScreen> createState() => _SafeLinkScreenState();
}

class _SafeLinkScreenState extends State<SafeLinkScreen> {
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _ended = false;
  bool _failed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final fetch = SafeLinkScreen.debugFetch;
      final result = fetch != null
          ? await fetch(widget.token)
          : await Supabase.instance.client.rpc(
              "safe_link",
              params: {"p_token": widget.token},
            );

      if (!mounted) return;

      setState(() {
        _loading = false;
        _failed = false;
        _ended = result is! Map;
        _data = result is Map ? Map<String, dynamic>.from(result) : null;
      });

      if (_ended) _timer?.cancel();
    } catch (_) {
      // Keep showing the last place; say so if there's none yet.
      if (mounted) setState(() => _loading = false);
      if (mounted && _data == null) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text("Batasari · Live location"),
        automaticallyImplyLeading: false,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(20),
            shrinkWrap: true,
            children: [_body()],
          ),
        ),
      ),
    );
  }

  Widget _card(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _body() {
    if (_loading && _data == null) {
      return const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_failed) {
      return _card([
        const Icon(Icons.cloud_off, size: 36, color: AppTheme.muted),
        const SizedBox(height: 12),
        const Text(
          "Couldn't load this link",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          "Check your internet connection. This page tries again by itself.",
          style: TextStyle(color: AppTheme.muted, height: 1.4),
        ),
      ]);
    }

    final data = _data;

    if (_ended || data == null) {
      return _card([
        const Icon(
          Icons.location_off_outlined,
          size: 36,
          color: AppTheme.muted,
        ),
        const SizedBox(height: 12),
        const Text(
          "This link has ended",
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          "Sharing was stopped, or the trip is over. If you're worried, "
          "call them - or 112 in an emergency.",
          style: TextStyle(color: AppTheme.muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => LaunchService.call("112"),
          icon: const Icon(Icons.call, size: 18),
          label: const Text("Call 112"),
        ),
      ]);
    }

    final name = data["name"]?.toString().trim().isNotEmpty == true
        ? data["name"].toString().trim()
        : "Your traveller";
    final trip = data["trip"]?.toString().trim() ?? "";
    final lat = (data["lat"] as num?)?.toDouble();
    final lng = (data["lng"] as num?)?.toDouble();
    final updated = DateTime.tryParse(data["updated_at"]?.toString() ?? "");
    final until = DateTime.tryParse(data["until"]?.toString() ?? "");

    return _card([
      Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: const BoxDecoration(
              color: AppTheme.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            "Sharing live",
            style: TextStyle(
              color: AppTheme.success,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text(
        "$name is sharing where they are",
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
      ),
      if (trip.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          "On a trip to $trip",
          style: const TextStyle(color: AppTheme.muted),
        ),
      ],
      const SizedBox(height: 14),
      if (updated != null)
        Text(
          "Last updated ${liveAgo(updated.toLocal())}",
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      // A phone that's sharing sends every minute or so; a long gap means
      // it can't right now.
      if (updated != null &&
          DateTime.now().difference(updated.toLocal()) >
              const Duration(minutes: 15))
        const Padding(
          padding: EdgeInsets.only(top: 4, bottom: 2),
          child: Text(
            "Nothing new since then - their phone may be off or out of "
            "signal, or Batasari was closed.",
            style: TextStyle(color: Color(0xFFB45309), height: 1.4),
          ),
        ),
      if (until != null)
        Text(
          "Until ${liveUntil(until.toLocal())}",
          style: const TextStyle(color: AppTheme.muted),
        ),
      const SizedBox(height: 18),
      if (lat != null && lng != null)
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => LaunchService.openLink(
              "https://www.google.com/maps/search/?api=1&query=$lat,$lng",
            ),
            icon: const Icon(Icons.map_outlined),
            label: const Text("Open in Google Maps"),
          ),
        ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => LaunchService.call("112"),
          icon: const Icon(Icons.call, size: 18),
          label: const Text("In an emergency, call 112"),
        ),
      ),
      const SizedBox(height: 14),
      const Text(
        "This page updates by itself. Only people with this link can see "
        "it, and it stops working when sharing stops.",
        style: TextStyle(fontSize: 12.5, color: AppTheme.muted, height: 1.4),
      ),
    ]);
  }
}
