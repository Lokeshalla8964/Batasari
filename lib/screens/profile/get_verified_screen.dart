import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../models/profile_basics.dart';
import '../../services/auth_service.dart';
import '../../services/trust_service.dart';
import '../../services/verified_gate.dart';
import '../auth/user_details_screen.dart';
import 'face_check_screen.dart';
import '../../theme/look.dart';
import '../../widgets/look_page.dart';
import '../../widgets/look_widgets.dart';

/// Getting the Verified tick.
///
/// The face check takes two live photos - the front after a blink, the
/// side after a turn of the head the way it asks - which a photo found
/// online or held up to the camera can't do. They're checked
/// automatically within a minute (backend auto-verify.js, 14 Nov 2026),
/// or by the Batasari team when the check can't decide, and the tick
/// turns on by itself. The photos are deleted as soon as the check is
/// decided, approved or not (Lokesh, 14 Nov 2026: "don't store the
/// photos"). No ID
/// documents - storing copies of Aadhaar or other IDs isn't needed to
/// show a person is who their photos say.
class GetVerifiedScreen extends StatefulWidget {
  const GetVerifiedScreen({super.key, required this.alreadyVerified});

  final bool alreadyVerified;

  /// "You're verified" only when the profile has the tick. An old
  /// "approved" request is not enough: pausing a tick leaves it behind,
  /// and a tester whose tick was paused was told "You're verified" with
  /// no way to take the new face check (10 Nov 2026). [profileVerified]
  /// is the profile's tick, or the gate's when the profile couldn't be
  /// read; with neither, the old reading.
  static bool showsVerified({
    required bool? profileVerified,
    required bool alreadyVerified,
    required String? latestStatus,
  }) => profileVerified ?? (alreadyVerified || latestStatus == "approved");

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
  /// with the photos so staff can check it. No longer asked here.
  String? _gender;

  /// Premium members are checked automatically whatever their gender
  /// (his notebook, 4 Dec 2026), and first in line for a person.
  bool _premium = false;

  /// Why staff paused their Verified tick, when they have.
  String? _pausedBecause;

  /// The profile's own is_verified; null when it couldn't be read.
  bool? _verifiedNow;

  /// After three face checks that saw no real face in a day: when the
  /// next try is allowed.
  DateTime? _waitUntil;

  /// While a request is being checked, it looks again every few seconds,
  /// so an automatic decision shows here within a minute. It stops after
  /// a few minutes: a person deciding takes longer.
  Timer? _poll;
  int _polls = 0;
  bool _looking = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    // Whatever happened here, the app's reminders follow it.
    VerifiedGate.refresh();
    super.dispose();
  }

  void _watch() {
    _poll?.cancel();
    _polls = 0;
    if (_latest?.status != "pending") return;

    _poll = Timer.periodic(const Duration(seconds: 8), (timer) async {
      _polls++;
      if (!mounted || _polls > 20) {
        timer.cancel();
        return;
      }
      if (_looking) return;

      _looking = true;
      await _load(watch: false);
      _looking = false;

      if (mounted && _latest?.status != "pending") {
        timer.cancel();
        VerifiedGate.refresh();
      }
    });
  }

  /// Unsure counts as no: the words then promise nothing extra.
  static Future<bool> _isPremium() async {
    try {
      return await AuthService.isPremium();
    } catch (_) {
      return false;
    }
  }

  Future<void> _load({bool watch = true}) async {
    final latest = await TrustService.latestRequest();
    final row = await AuthService.profile();
    final wait = await TrustService.faceCheckWait();
    final premium = await _isPremium();
    // The profile couldn't be read (a bad network moment): what the gate
    // already knows - "paused" from the Post a trip that led here - so an
    // old "approved" never stands in for the tick on its own.
    final known = row == null ? await VerifiedGate.current() : null;
    if (!mounted) return;
    setState(() {
      _latest = latest;
      _verifiedNow = row != null
          ? row["is_verified"] == true
          : known?.isVerified;
      _gender = Gender.of(row);
      _premium = premium;
      _pausedBecause =
          row?["verified_paused_at"] != null && row?["is_verified"] != true
          ? (row?["verified_pause_reason"]?.toString().trim() ?? "")
          : null;
      _waitUntil = wait != null && wait.isAfter(DateTime.now()) ? wait : null;
      _loading = false;
    });
    if (watch) _watch();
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
    if (!mounted) return;

    // Left the check - perhaps after it said to wait a day.
    if (result == null) {
      await _load();
      return;
    }

    setState(() {
      _selfie = result.front;
      _sending = true;
    });

    final problem = await TrustService.requestVerification(
      front: result.front,
      side: result.side,
      blinked: result.blinked,
      checks: result.checks,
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
        Container(
          width: 96,
          height: 96,
          decoration: BoxDecoration(
            color: color.withValues(alpha: context.look.isDark ? 0.16 : 0.10),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 48, color: color),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          textAlign: TextAlign.center,
          style: LookText.heading(28, color: context.look.ink),
        ),
        const SizedBox(height: 10),
        Text(
          body,
          textAlign: TextAlign.center,
          style: LookText.hint(color: context.look.soft),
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
            radius: 15,
            backgroundColor: context.look.navy,
            child: Text(
              "$n",
              style: LookText.heading(15, color: context.look.onNavy),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.5,
                  color: context.look.ink,
                ),
              ),
            ),
          ),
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
    } else if (GetVerifiedScreen.showsVerified(
      profileVerified: _verifiedNow,
      alreadyVerified: widget.alreadyVerified,
      latestStatus: latest?.status,
    )) {
      body = _state(
        Icons.verified,
        context.look.success,
        "You're verified",
        "Other travellers see the Verified tick next to your name.",
      );
    } else if (latest?.status == "pending") {
      body = _state(
        Icons.hourglass_top,
        context.look.gold,
        "We're checking your photos",
        // Women's requests are checked automatically (Lokesh, 14 Nov
        // 2026), and Premium members' whatever their gender (4 Dec);
        // the rest are checked by a person.
        _gender == "woman" || _premium
            ? "They're checked automatically - usually within a minute. If "
                  "the check can't decide, a person on our team looks"
                  "${_premium ? ", Premium members first" : ", usually within a day"}. "
                  "The tick appears on its own once it's approved."
            : "A person on our team checks them - usually within a day. "
                  "The tick appears on its own once it's approved. With "
                  "Premium, the check is automatic - usually within a "
                  "minute.",
      );
    } else {
      final until = _waitUntil?.toLocal();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_pausedBecause != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.look.gold.withValues(
                  alpha: context.look.isDark ? 0.16 : 0.12,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                "Your Verified tick is paused. "
                "${VerifiedGate.pausedWords(_pausedBecause)}",
                style: const TextStyle(height: 1.45),
              ),
            ),
          if (until != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.look.danger.withValues(
                  alpha: context.look.isDark ? 0.14 : 0.08,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                "The face check didn't see a real face three times today. "
                "You can try again after ${until.day}/${until.month} at "
                "${until.hour.toString().padLeft(2, "0")}:"
                "${until.minute.toString().padLeft(2, "0")}.",
                style: const TextStyle(height: 1.45),
              ),
            ),
          if (latest?.status == "rejected")
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.look.danger.withValues(
                  alpha: context.look.isDark ? 0.14 : 0.08,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                "Your last photo couldn't be approved"
                "${latest?.note?.trim().isNotEmpty == true ? ": ${latest!.note}" : "."} "
                "Please try again.",
              ),
            ),
          Semantics(
            header: true,
            child: Text(
              "Get the Verified tick",
              style: LookText.heading(34, color: context.look.ink),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            "It shows other travellers you're a real person - the one in "
            "your profile photo. No ID documents needed.",
            style: TextStyle(
              fontSize: 14.5,
              color: context.look.soft,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.look.wash,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Icon(Icons.person_outline, color: context.look.navy),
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
          const LookSection(
            title: "How it works",
            size: 22,
            padding: EdgeInsets.only(top: 26, bottom: 16),
          ),
          _step(
            1,
            "Fit your face in the circle - it turns green when it's "
            "right - and blink once. The front photo takes itself.",
          ),
          _step(
            2,
            "Turn your head a little the way the arrow shows. The side "
            "photo takes itself. Then tap Upload.",
          ),
          _step(
            3,
            "Your profile photo can be anything you like. If it shows a "
            "face, it must be yours.",
          ),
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
            Text(_error!, style: TextStyle(color: context.look.danger)),
            const SizedBox(height: 12),
          ],
          ElevatedButton.icon(
            onPressed: _sending || until != null ? null : _startFaceCheck,
            icon: _sending
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: context.look.soft,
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
          Text(
            "Your photos stay private. They may be checked automatically by "
            "an AI service, which gets only these two photos and the gender "
            "you chose; otherwise a person on our verification team looks. "
            "Every look is recorded, and women's photos are "
            "checked by women on the team whenever one is available. We "
            "don't keep them: they're deleted as soon as the check is done. "
            "The face check itself runs on your device.",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: context.look.soft,
              height: 1.45,
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: const LookBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: body,
      ),
    );
  }
}
