import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/trust_service.dart';
import '../../services/verified_gate.dart';
import '../../theme/app_theme.dart';

/// Getting the Verified tick.
///
/// Take a selfie holding a code shown here; the Batasari team checks it
/// matches your profile photo and turns the tick on. The code proves the
/// photo was taken now, for this, rather than found online. No ID
/// documents - storing copies of Aadhaar or other IDs isn't needed to
/// show a person is who their photo says.
class GetVerifiedScreen extends StatefulWidget {
  const GetVerifiedScreen({super.key, required this.alreadyVerified});

  final bool alreadyVerified;

  @override
  State<GetVerifiedScreen> createState() => _GetVerifiedScreenState();
}

class _GetVerifiedScreenState extends State<GetVerifiedScreen> {
  final String _code = "BTS-${1000 + Random.secure().nextInt(9000)}";

  VerificationRequest? _latest;
  bool _loading = true;

  Uint8List? _selfie;
  bool _sending = false;
  String? _error;

  /// "woman", "man" or "unspecified" - asked before the selfie.
  String? _gender;

  static const List<(String, String)> _genders = [
    ("woman", "Female"),
    ("man", "Male"),
    ("unspecified", "Prefer not to say"),
  ];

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

  bool _genderChosen() {
    if (_gender != null) return true;
    setState(() => _error = "Choose your gender first.");
    return false;
  }

  Future<void> _load() async {
    final latest = await TrustService.latestRequest();
    if (!mounted) return;
    setState(() {
      _latest = latest;
      _loading = false;
    });
  }

  Future<void> _takeSelfie() async {
    if (!_genderChosen()) return;

    try {
      final file = await ImagePicker().pickImage(
        // A browser has no camera picker; it offers a file instead.
        source: kIsWeb ? ImageSource.gallery : ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 80,
        maxWidth: 1400,
      );

      if (file == null) return;

      final bytes = await file.readAsBytes();
      if (mounted) setState(() => _selfie = bytes);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            "Couldn't open the camera. Check Batasari's camera "
            "permission in your phone settings.",
      );
    }
  }

  Future<void> _send() async {
    final selfie = _selfie;
    if (selfie == null || !_genderChosen()) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    final problem = await TrustService.requestVerification(
      selfie: selfie,
      code: _code,
      gender: _gender,
    );

    if (!mounted) return;

    setState(() => _sending = false);

    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    _selfie = null;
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
          const Text(
            "Your gender",
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, label) in _genders)
                ChoiceChip(
                  label: Text(label),
                  selected: _gender == value,
                  onSelected: (_) => setState(() {
                    _gender = value;
                    if (_error == "Choose your gender first.") _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            "Only used for women-only and men-only trips. Our team checks "
            "it against your selfie. To change it later you'll need to "
            "verify again.",
            style: TextStyle(fontSize: 12, height: 1.45, color: AppTheme.muted),
          ),
          const SizedBox(height: 20),
          _step(1, "Make sure your profile photo clearly shows your face."),
          _step(2, "Write this code on a piece of paper:"),
          Container(
            margin: const EdgeInsets.only(left: 38, bottom: 14),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: AppTheme.primaryWash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _code,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                color: AppTheme.primary,
              ),
            ),
          ),
          _step(3, "Take a selfie holding the paper next to your face."),
          const SizedBox(height: 8),
          if (_selfie != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.memory(_selfie!, height: 260, fit: BoxFit.cover),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppTheme.danger)),
            const SizedBox(height: 12),
          ],
          if (_selfie == null)
            ElevatedButton.icon(
              onPressed: _takeSelfie,
              icon: const Icon(Icons.photo_camera_front_outlined),
              label: const Text("Take selfie"),
            )
          else ...[
            ElevatedButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.send_outlined),
              label: const Text("Send for review"),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _sending ? null : _takeSelfie,
              child: const Text("Retake"),
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            "Your selfie is only seen by the Batasari team, only for this "
            "check.",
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
