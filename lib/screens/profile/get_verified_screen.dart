import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/trust_service.dart';
import '../../theme/glass_theme.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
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
    if (selfie == null) return;

    setState(() {
      _sending = true;
      _error = null;
    });

    final problem = await TrustService.requestVerification(
      selfie: selfie,
      code: _code,
    );

    if (!mounted) return;

    setState(() => _sending = false);

    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    _selfie = null;
    await _load();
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
          style: TextStyle(color: context.glass.ink2, height: 1.5),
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
            backgroundColor: context.glass.brand,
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
        context.glass.success,
        "You're verified",
        "Other travellers see the Verified tick next to your name.",
      );
    } else if (latest?.status == "pending") {
      body = _state(
        Icons.hourglass_top,
        context.glass.gold,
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
                color: context.glass.dangerWash,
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
          Text(
            "It shows other travellers you're a real person - the one in "
            "your profile photo. No ID documents needed.",
            style: TextStyle(color: context.glass.ink2, height: 1.45),
          ),
          const SizedBox(height: 20),
          _step(1, "Make sure your profile photo clearly shows your face."),
          _step(2, "Write this code on a piece of paper:"),
          Container(
            margin: const EdgeInsets.only(left: 38, bottom: 14),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: context.glass.chip,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _code,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                color: context.glass.brand,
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
            Text(_error!, style: TextStyle(color: context.glass.danger)),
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
          Text(
            "Your selfie is only seen by the Batasari team, only for this "
            "check.",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: context.glass.ink2),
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
