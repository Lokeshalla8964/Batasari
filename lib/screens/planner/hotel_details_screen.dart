import 'package:flutter/material.dart';

import '../../models/hotel_model.dart';
import '../../services/launch_service.dart';
import '../../widgets/network_photo.dart';
import '../../theme/app_theme.dart';

/// Full details for one stay option.
///
/// Pops `true` when the user picks this hotel. Deliberately does NOT
/// build the selection result map itself - HotelSelectionScreen owns
/// that contract, so this screen cannot break what the trip planner
/// expects back.
class HotelDetailsScreen extends StatelessWidget {
  final Hotel hotel;
  final int nights;

  /// True when this is already the chosen stay.
  final bool isSelected;

  const HotelDetailsScreen({
    super.key,
    required this.hotel,
    required this.nights,
    this.isSelected = false,
  });

  int get totalPrice => hotel.price * (nights <= 0 ? 1 : nights);

  Future<void> _openMap(BuildContext context) async {
    final ok = await LaunchService.openMap(
      placeName: hotel.address.isNotEmpty ? hotel.address : hotel.name,
      destination: hotel.destination,
    );

    if (!ok && context.mounted) {
      _toast(context, "Could not open Google Maps.");
    }
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final amenities = hotel.allAmenities;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      body: CustomScrollView(
        slivers: [
          // ======================================================
          // PHOTO GALLERY
          // ======================================================
          SliverAppBar(
            expandedHeight: 260,
            pinned: true,
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              background: PhotoGallery(
                photos: hotel.images,
                height: 260,
                fallbackIcon: Icons.hotel,
              ),
            ),
          ),

          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ================================================
                  // NAME + RATING
                  // ================================================
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          hotel.name,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF172033),
                          ),
                        ),
                      ),

                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.star,
                              size: 16,
                              color: Colors.orange,
                            ),

                            const SizedBox(width: 4),

                            Text(
                              hotel.rating.toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 6),

                  Text(
                    "${hotel.type} · ${hotel.distance}",
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),

                  const SizedBox(height: 18),

                  // ================================================
                  // ADDRESS + MAP
                  // ================================================
                  if (hotel.address.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 20,
                            color: AppTheme.primary,
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Text(
                              hotel.address,
                              style: const TextStyle(fontSize: 13, height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 10),

                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: () => _openMap(context),
                        icon: const Icon(Icons.map_outlined, size: 19),
                        label: const Text(
                          "View on Google Maps",
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),
                  ],

                  // ================================================
                  // DESCRIPTION
                  // ================================================
                  if (hotel.description.isNotEmpty) ...[
                    const Text(
                      "About this stay",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      hotel.description,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.55,
                        color: Colors.grey.shade700,
                      ),
                    ),

                    const SizedBox(height: 22),
                  ],

                  // ================================================
                  // AMENITIES
                  // ================================================
                  if (amenities.isNotEmpty) ...[
                    const Text(
                      "What this place offers",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 12),

                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: amenities.map((item) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_circle_outline,
                                size: 15,
                                color: Colors.green.shade600,
                              ),

                              const SizedBox(width: 6),

                              Text(
                                item,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),

                    const SizedBox(height: 22),
                  ],

                  // ================================================
                  // PRICE
                  // ================================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                "Price per night",
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                            Text(
                              "₹${hotel.price}",
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),

                        const Divider(height: 22),

                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                "Total for ${nights <= 0 ? 1 : nights} "
                                "night${nights == 1 ? "" : "s"}",
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),

                            Text(
                              "₹$totalPrice",
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // ================================================
                  // SELECT
                  // ================================================
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.pop(context, true),
                      icon: Icon(isSelected ? Icons.check_circle : Icons.check),
                      label: Text(
                        isSelected
                            ? "Selected for this trip"
                            : "Select this stay",
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isSelected
                            ? Colors.green.shade600
                            : AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),

                  // ================================================
                  // BOOKING
                  // ================================================
                  // Deliberately no external booking link: stays are
                  // booked inside Batasari only. The hotel is added to
                  // the trip and paid for through the app's own
                  // checkout, never by handing the traveller off to a
                  // provider's site.
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
