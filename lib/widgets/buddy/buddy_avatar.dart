import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'buddy_painter.dart';

/// The buddy as a picture in a row or a bar: just the buddy, filling
/// the square. ([BuddyPainter] leaves room above it for the leaf and
/// for jumps; an avatar doesn't want that room.)
class BuddyAvatar extends StatelessWidget {
  const BuddyAvatar({
    super.key,
    this.pose = const BuddyPose(face: BuddyFace.grin),
    this.size = 44,
  });

  final BuddyPose pose;
  final double size;

  @override
  Widget build(BuildContext context) {
    // The drawing runs from about 0.06 to 0.94 across its box and 0.18
    // to 0.95 down it: a box this much bigger, centred on that, fills
    // the square.
    final box = size * 1.12;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: (size - box) / 2,
              top: size * 0.5 - box * 0.565,
              width: box,
              height: box,
              child: CustomPaint(painter: BuddyPainter(pose)),
            ),
          ],
        ),
      ),
    );
  }
}

/// The buddy at the top of the chat: talking while [talking], smiling
/// otherwise. Still when the phone has animations turned off.
class BuddyTalker extends StatefulWidget {
  const BuddyTalker({super.key, required this.talking, this.size = 44});

  final bool talking;
  final double size;

  @override
  State<BuddyTalker> createState() => _BuddyTalkerState();
}

class _BuddyTalkerState extends State<BuddyTalker>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  bool get _moving =>
      widget.talking && !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BuddyTalker old) {
    super.didUpdateWidget(old);
    if (old.talking != widget.talking) _sync();
  }

  void _sync() {
    if (_moving) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final t = _clock.value * 0.9;
        final pose = widget.talking
            ? BuddyPose(
                face: BuddyFace.talk,
                mouthOpen: 0.5 + 0.5 * math.sin(2 * math.pi * t * 3.4),
                squash: 0.025 * math.sin(2 * math.pi * t / 0.45),
                leafTurn: 0.12 * math.sin(2 * math.pi * t / 0.9),
                leftArm: 0.5,
              )
            : const BuddyPose(face: BuddyFace.grin);
        return BuddyAvatar(pose: pose, size: widget.size);
      },
    );
  }
}
