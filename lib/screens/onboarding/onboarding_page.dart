import 'package:flutter/material.dart';

import '../../theme/look.dart';
import '../../theme/place_colours.dart';
import '../../widgets/look_widgets.dart';

/// One page of the introduction, magazine style: a place's photo melting
/// into its own colour, with where you are in small capitals, then the
/// page's title in the serif and its line under it.
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({
    super.key,
    required this.photo,
    required this.place,
    required this.step,
    required this.title,
    required this.body,
  });

  /// A photo bundled with the app (assets/images/destinations/).
  final String photo;

  /// The place in the photo: its colour, and its name on the photo.
  final String place;

  /// 1, 2 or 3.
  final int step;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final colour = placeColour(place);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(photo, fit: BoxFit.cover),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0.5, 1],
                          colors: [
                            Colors.transparent,
                            colour.withValues(alpha: 0.95),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 22,
                      right: 22,
                      bottom: 20,
                      child: Row(
                        children: [
                          CapsLabel("$step of 3", color: Colors.white),
                          const Spacer(),
                          Text(
                            place,
                            style: LookText.hint(
                              size: 14,
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 26, 28, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: LookText.heading(34, color: l.ink, height: 1.08),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  body,
                  style: TextStyle(fontSize: 16, height: 1.5, color: l.soft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
