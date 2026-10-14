import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/profile_basics.dart';
import '../../services/auth_service.dart';
import '../../services/trust_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/app_theme.dart';
import '../auth/user_details_screen.dart';
import 'face_check_screen.dart';

/// Getting the Verified tick.
///
/// The face check takes a live selfie - face in the circle, then a blink,
/// which a photo found online or held up to the camera can't do - and
/// the Batasari team checks it matches the profile photo and turns the
/// tick on. No ID documents - storing copies of Aadhaar or other IDs
/// isn't needed to show a person is who their photo says.
class GetVerifiedScreen extends StatefulWidget {
  const GetVerifiedScreen({super.key, required this.alreadyVerified});

  final bool alreadyVerified;

  @override
  State<GetVerifiedScreen> createState() => _GetVerifiedScreenState();
}

class _GetVerifiedScreenState extends State<GetVerifiedScreen> {
  VerificationRequest? _latest;
  bool _loading = true;

  /// The photo being sent, shown while it goes.
  Uint8List? _selfie;
  bool _sending = false;
  String? _error;

  /// "woman", "man" or "unspecified" - the one chosen at sign-up, sent
  /// with the selfie so staff can check it. No longer asked here.
  String? _gender;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    // Whatever happened here, the app's reminders follow it.
    VerifiedGate.refresh();
    super.dispose();
  }

  Future<void> _load() async {
    final latest = await TrustService.latestRequest();
    final row = await AuthService.profile();
    if (!mounted) return;
    setState(() {
      _latest = latest;
      _gender = Gender.of(row);
      _loading = false;
    });
  }

  /// Only for an account that somehow has no gender yet: sign-up and
  /// Home both ask for it first.
  Future<void> _addDetails() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const UserDetailsScreen(fromHome: true),
      ),
    );
    if (mounted) await _load();
  }

  /// The face check, then straight to the team: Upload there is the send.
  Future<void> _startFaceCheck() async {
    if (_gender == null) {
      await _addDetails();
      return;
    }

    setState(() => _error = null);

    final result = await FaceCheckScreen.open(context);
    if (result == null || !mounted) return;

    setState(() {
      _selfie = result.photo;
      _sending = true;
    });

    final problem = await TrustService.requestVerification(
      selfie: result.photo,
      blinked: result.blinked,
      gender: _gender,
    );

    if (!mounted) return;

    setState(() {
      _sending = false;
      _selfie = null;
      _error = problem;
    });

    if (problem != null) return;

    await _load();
    VerifiedGate.refresh();
  }

  Widget _state(IconData icon, Color color, String title, String body) {
    return Column(
      children: [
        const SizedBox(height: 40),
        Icon(icon, size: 64, color: color),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.muted, height: 1.5),
        ),
      ],
    );
  }

  Widget _step(int n, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: AppTheme.primary,
            child: Text(
              "$n",
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(height: 1.45))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final latest = _latest;

    Widget body;

    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (widget.alreadyVerified || latest?.status == "approved") {
      body = _state(
        Icons.verified,
        AppTheme.success,
        "You're verified",
        "Other travellers see the Verified tick next to your name.",
      );
    } else if (latest?.status == "pending") {
      body = _state(
        Icons.hourglass_top,
        AppTheme.gold,
        "We're checking your photo",
        "Our team compares it with your profile photo - usually within "
            "1-2 days. The tick appears on its own once it's approved.",
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (latest?.status == "rejected")
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                "Your last photo couldn't be approved"
                "${latest?.note?.trim().isNotEmpty == true ? ": ${latest!.note}" : "."} "
                "Please try again.",
              ),
            ),
          const Text(
            "Get the Verified tick",
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const Text(
            "It shows other travellers you're a real person - the one in "
            "your profile photo. No ID documents needed.",
            style: TextStyle(color: AppTheme.muted, height: 1.45),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.primaryWash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_outline, color: AppTheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _gender == null
                        ? "Add your gender first - it's part of your profile."
                        : "Your gender: ${Gender.label(_gender)}. It comes "
                              "from your profile, and our team checks it "
                              "against your selfie.",
                    style: const TextStyle(height: 1.45),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _step(1, "Make sure your profile photo clearly shows your face."),
          _step(
            2,
            "Look at the camera and fit your face in the circle. It turns "
            "green when it's right.",
          ),
          _step(3, "Blink once - the photo takes itself. Then tap Upload."),
          const SizedBox(height: 8),
          if (_selfie != null) ...[
            Center(
              child: ClipOval(
                child: Image.memory(
                  _selfie!,
                  width: 160,
                  height: 160,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppTheme.danger)),
            const SizedBox(height: 12),
          ],
          ElevatedButton.icon(
            onPressed: _sending ? null : _startFaceCheck,
            icon: _sending
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.face_outlined),
            label: Text(
              _sending
                  ? "Sending your photo…"
                  : _gender == null
                  ? "Add your details"
                  : _error == null
                  ? "Start face check"
                  : "Try again",
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            "Your photo is only seen by the Batasari team, only for this "
            "check. The face check itself runs on your device.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text("Get verified")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: body,
      ),
    );
  }
}
