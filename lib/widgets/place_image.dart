import 'package:flutter/material.dart';

import '../data/destination_data.dart';
import '../data/india_places.dart';
import '../models/destination_model.dart';
import '../theme/place_colours.dart';
import 'network_photo.dart';
import 'photo_credit.dart';

/// A place's picture, for the Colour Editorial look: its Batasari guide's
/// photo when there is a guide, else a free Wikimedia photo of it (with
/// the (i) credit its licence asks for), else just its deep colour.
class PlaceImage extends StatelessWidget {
  const PlaceImage({
    super.key,
    required this.place,
    this.height,
    this.width,
    this.radius = 0,
    this.credit = true,
  });

  final String? place;
  final double? height;
  final double? width;
  final double radius;

  /// The (i) on a Wikimedia photo. Off only where a credit already shows.
  final bool credit;

  /// The Batasari guide for [place]: "Araku" finds Araku Valley.
  static Destination? guideFor(String? place) {
    final name = (place ?? "").trim().toLowerCase();
    if (name.length < 3) return null;

    for (final d in destinations) {
      if (d.name.toLowerCase() == name) return d;
    }

    final first = name.split(RegExp(r"[\s,]+")).first;
    if (first.length < 4) return null;

    for (final d in destinations) {
      if (d.name.toLowerCase().split(" ").first == first) return d;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final guide = guideFor(place);
    final colour = placeColour(guide?.name ?? place);

    Widget picture;
    String? creditPage;

    if (guide != null && guide.image.trim().isNotEmpty) {
      picture = NetworkPhoto(
        url: guide.image,
        height: height,
        width: width,
        radius: 0,
        placeholderColor: colour,
        fallbackIcon: Icons.landscape_outlined,
      );
    } else {
      final known = (place ?? "").trim().length < 2
          ? null
          : exactIndiaPlace(place!);
      final url = known?.photoUrl(640);

      if (url != null) {
        picture = NetworkPhoto(
          url: url,
          height: height,
          width: width,
          radius: 0,
          placeholderColor: colour,
          fallbackIcon: Icons.landscape_outlined,
        );
        creditPage = known?.photoPage;
      } else {
        picture = SizedBox(
          height: height,
          width: width,
          child: ColoredBox(
            color: colour,
            child: Center(
              child: Icon(
                Icons.landscape_outlined,
                size: 34,
                color: Colors.white.withValues(alpha: 0.35),
              ),
            ),
          ),
        );
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: width,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: colour),
            picture,
            if (credit && creditPage != null)
              Positioned(
                top: 8,
                right: 8,
                child: PhotoCreditBadge(page: creditPage),
              ),
          ],
        ),
      ),
    );
  }
}
