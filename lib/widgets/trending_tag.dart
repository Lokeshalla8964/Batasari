import 'package:flutter/material.dart';

import '../services/place_service.dart';

/// "Trending" on a place - on its trips and its page - when at least 3
/// different travellers have trips there coming up (trending_places,
/// supabase/v9). Nothing otherwise.
///
/// It replaced the "Trending now" list on Home and Explore (Lokesh,
/// 9 Oct 2026), where one person's copies of a trip made a city look
/// popular.
class TrendingTag extends StatelessWidget {
  const TrendingTag({super.key, required this.place, this.padding});

  final String? place;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    PlaceService.warm();

    return ValueListenableBuilder<Set<String>>(
      valueListenable: PlaceService.trendingNames,
      builder: (context, _, _) {
        if (!PlaceService.isTrending(place)) return const SizedBox.shrink();

        final chip = Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF1E6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.local_fire_department,
                size: 12,
                color: Color(0xFFD9480F),
              ),
              SizedBox(width: 3),
              Flexible(
                child: Text(
                  "Trending",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFD9480F),
                  ),
                ),
              ),
            ],
          ),
        );

        // Squeezed - large text on a small card - it shrinks to fit
        // rather than spilling over.
        final tag = FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: chip,
        );

        return padding == null ? tag : Padding(padding: padding!, child: tag);
      },
    );
  }
}
