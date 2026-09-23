import 'package:flutter/material.dart';

import '../../models/hotel_model.dart';
import '../../data/hotel_data.dart';
import '../../models/trip_plan_model.dart';
import '../../services/affiliate_service.dart';
import '../../widgets/network_photo.dart';
import 'hotel_details_screen.dart';
import '../../theme/app_theme.dart';

class HotelSelectionScreen extends StatefulWidget {
  final TripPlan trip;

  const HotelSelectionScreen({super.key, required this.trip});

  @override
  State<HotelSelectionScreen> createState() => _HotelSelectionScreenState();
}

class _HotelSelectionScreenState extends State<HotelSelectionScreen> {
  // ============================================================
  // STATE
  // ============================================================

  int selectedHotel = -1;

  late List<Hotel> allHotels;
  late List<Hotel> hotels;

  final TextEditingController searchController = TextEditingController();

  /// Whether a hotel partner is live, so the "Find stays" button in
  /// the empty state is worth drawing. False until the backend says
  /// otherwise - see AffiliateService.hasPartner.
  bool _partnerLive = false;

  Future<void> _checkPartner() async {
    final live = await AffiliateService.hasPartner('hotel');

    if (!mounted || live == _partnerLive) {
      return;
    }

    setState(() {
      _partnerLive = live;
    });
  }

  Future<void> _openStaysPartner() async {
    final opened = await AffiliateService.open(
      slug: 'booking',
      fromCity: widget.trip.fromCity,
      destination: widget.trip.destination,
      date: widget.trip.departureDate,
      dateEnd: widget.trip.returnDate,
      travellers: widget.trip.travelers,
    );

    if (!mounted || opened) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not open the partner site.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String selectedFilter = 'All';

  // ============================================================
  // INIT
  // ============================================================

  @override
  void initState() {
    super.initState();

    allHotels = hotelList;

    _searchHotels();

    searchController.addListener(_searchHotels);

    // Asked once, on open, so the empty state already knows whether it
    // has a partner button to draw by the time anyone reaches it.
    _checkPartner();
  }

  // ============================================================
  // DISPOSE
  // ============================================================

  @override
  void dispose() {
    searchController.removeListener(_searchHotels);
    searchController.dispose();
    super.dispose();
  }

  // ============================================================
  // NORMALIZE
  // ============================================================

  String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  // ============================================================
  // SEARCH + FILTER
  // ============================================================

  void _searchHotels() {
    final String query = searchController.text.trim().toLowerCase();

    final String tripDestination = _normalize(widget.trip.destination);

    final List<Hotel> filtered = allHotels.where((hotel) {
      // --------------------------------------------------------
      // DESTINATION
      // --------------------------------------------------------

      final String hotelDestination = _normalize(hotel.destination);

      final bool destinationMatch =
          hotelDestination == tripDestination ||
          hotelDestination.contains(tripDestination) ||
          tripDestination.contains(hotelDestination);

      if (!destinationMatch) {
        return false;
      }

      // --------------------------------------------------------
      // SEARCH
      // --------------------------------------------------------

      final bool searchMatch =
          query.isEmpty ||
          hotel.name.toLowerCase().contains(query) ||
          hotel.type.toLowerCase().contains(query) ||
          hotel.destination.toLowerCase().contains(query);

      if (!searchMatch) {
        return false;
      }

      // --------------------------------------------------------
      // FILTER
      // --------------------------------------------------------

      switch (selectedFilter) {
        case 'Hotel':
          return hotel.type.toLowerCase() == 'hotel';

        case 'Resort':
          return hotel.type.toLowerCase() == 'resort';

        case 'Homestay':
          return hotel.type.toLowerCase() == 'homestay';

        case 'Camping':
          return hotel.type.toLowerCase() == 'camping';

        case 'Budget':
          return hotel.price <= 2000;

        case 'Breakfast':
          return hotel.freeBreakfast;

        case 'All':
        default:
          return true;
      }
    }).toList();

    if (!mounted) {
      hotels = filtered;
      return;
    }

    setState(() {
      hotels = filtered;
    });
  }

  // ============================================================
  // CHANGE FILTER
  // ============================================================

  void _changeFilter(String filter) {
    setState(() {
      selectedFilter = filter;
      selectedHotel = -1;
    });

    _searchHotels();
  }

  // ============================================================
  // RESET
  // ============================================================

  void _resetSearch() {
    searchController.clear();

    setState(() {
      selectedFilter = 'All';
      selectedHotel = -1;
    });

    _searchHotels();
  }

  // ============================================================
  // TRIP NIGHTS
  // ============================================================

  int get tripNights {
    if (widget.trip.tripDays <= 1) {
      return 1;
    }

    return widget.trip.tripDays - 1;
  }

  // ============================================================
  // HOTEL TOTAL
  // ============================================================

  double calculateHotelTotal(double pricePerNight) {
    return pricePerNight * tripNights;
  }

  // ============================================================
  // SELECT HOTEL
  // ============================================================

  // ============================================================
  // HOTEL DETAILS
  // ============================================================

  Future<void> openHotelDetails(Hotel hotel, int index) async {
    final chosen = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => HotelDetailsScreen(
          hotel: hotel,
          nights: tripNights,
          isSelected: selectedHotel == index,
        ),
      ),
    );

    if (!mounted || chosen != true) return;

    // The details screen only reports intent. Selection stays here so
    // the pop-result contract this screen owns cannot drift.
    selectHotel(index);
  }

  void selectHotel(int index) {
    final Hotel hotel = hotels[index];

    final double totalCost = calculateHotelTotal(hotel.price.toDouble());

    setState(() {
      selectedHotel = index;

      widget.trip.hotel = hotel.name;
      widget.trip.hotelCost = totalCost;
    });

    // Tell them immediately if this choice pushes the trip past the
    // budget they set, while they are still looking at the
    // alternatives - not at the payment screen when it is awkward to
    // go back and change.
    final over = widget.trip.isOverBudget;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          over
              ? '${hotel.name} selected - this puts you '
                    '₹${widget.trip.overBudgetBy.round()} over your budget.'
              : '${hotel.name} selected successfully.',
        ),
        backgroundColor: over ? const Color(0xFFDC2626) : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ============================================================
  // CONTINUE
  // ============================================================

  void continueWithHotel() {
    if (selectedHotel == -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a hotel first.'),
          behavior: SnackBarBehavior.floating,
        ),
      );

      return;
    }

    final Hotel hotel = hotels[selectedHotel];

    final Map<String, dynamic> result = {
      'hotel': hotel,
      'name': hotel.name,
      'pricePerNight': hotel.price.toDouble(),
      'totalPrice': widget.trip.hotelCost,
      'nights': tripNights,
    };

    Navigator.pop(context, result);
  }

  // ============================================================
  // BUILD
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FC),

      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          'Choose Stay',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: Color(0xFF172033),
          ),
        ),
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: _buildBody()),

            // ==================================================
            // CONTINUE
            // ==================================================
            Container(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    blurRadius: 12,
                    offset: const Offset(0, -3),
                    color: Colors.black.withValues(alpha: 0.06),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 55,
                child: ElevatedButton.icon(
                  onPressed: selectedHotel == -1 ? null : continueWithHotel,
                  icon: const Icon(Icons.arrow_forward),
                  label: const Text(
                    'Continue',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // BODY
  // ============================================================

  Widget _buildBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ==================================================
          // HEADER
          // ==================================================
          const Text(
            'Choose Your Stay',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            'Find a comfortable stay in '
            '${widget.trip.destination}.',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),

          const SizedBox(height: 16),

          // ==================================================
          // SEARCH
          // ==================================================
          _buildSearchBar(),

          const SizedBox(height: 14),

          // ==================================================
          // FILTERS
          // ==================================================
          _buildFilters(),

          const SizedBox(height: 16),

          // ==================================================
          // STAY SUMMARY
          // ==================================================
          _buildStaySummary(),

          const SizedBox(height: 20),

          // ==================================================
          // RESULTS
          // ==================================================
          if (hotels.isEmpty)
            _buildEmptyState()
          else
            ...hotels.asMap().entries.map((entry) {
              final int index = entry.key;
              final Hotel hotel = entry.value;

              return _buildHotelCard(hotel: hotel, index: index);
            }),

          const SizedBox(height: 10),

          _buildDemoNotice(),
        ],
      ),
    );
  }

  // ============================================================
  // SEARCH BAR
  // ============================================================

  Widget _buildSearchBar() {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: TextField(
        controller: searchController,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search hotel, resort or stay',
          hintStyle: TextStyle(color: Colors.grey.shade600, fontSize: 14),
          prefixIcon: const Icon(Icons.search, color: Colors.grey),
          suffixIcon: searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    searchController.clear();
                  },
                ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 15,
            horizontal: 10,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // FILTERS
  // ============================================================

  Widget _buildFilters() {
    final List<String> filters = [
      'All',
      'Hotel',
      'Resort',
      'Homestay',
      'Camping',
      'Budget',
      'Breakfast',
    ];

    return SizedBox(
      height: 43,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final String filter = filters[index];

          final bool selected = selectedFilter == filter;

          return ChoiceChip(
            label: Text(filter),
            selected: selected,
            onSelected: (_) {
              _changeFilter(filter);
            },
            selectedColor: AppTheme.primary,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: selected ? AppTheme.primary : Colors.grey.shade300,
            ),
            labelStyle: TextStyle(
              color: selected ? Colors.white : const Color(0xFF172033),
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            showCheckmark: selected,
            checkmarkColor: Colors.white,
          );
        },
      ),
    );
  }

  // ============================================================
  // STAY SUMMARY
  // ============================================================

  Widget _buildStaySummary() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.hotel_outlined, color: AppTheme.primary),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Stay duration',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  '$tripNights '
                  '${tripNights == 1 ? 'night' : 'nights'}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),

          Text(
            '${widget.trip.tripDays} '
            '${widget.trip.tripDays == 1 ? 'day' : 'days'}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 55, horizontal: 25),
      child: Column(
        children: [
          Container(
            width: 70,
            height: 70,
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.hotel_outlined,
              size: 38,
              color: Colors.blueGrey,
            ),
          ),

          const SizedBox(height: 18),

          const Text(
            'No hotels found',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Color(0xFF172033),
            ),
          ),

          const SizedBox(height: 7),

          Text(
            searchController.text.isNotEmpty
                ? 'We couldn\'t find a hotel '
                      'matching your search.'
                : 'We couldn\'t find a hotel '
                      'matching your destination '
                      'or filter.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),

          const SizedBox(height: 16),

          OutlinedButton.icon(
            onPressed: _resetSearch,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Reset Search'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.primary,
              side: const BorderSide(color: AppTheme.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),

          // The partner button lives here and nowhere else.
          //
          // This is the one moment it is honestly useful: Batasari has
          // no hotel for this destination, so the traveller either
          // leaves with somewhere to look or leaves with nothing. On a
          // screen full of Batasari's own hotels it would be a button
          // sending business away for a referral fee.
          //
          // Shown only when a hotel partner is actually live - before
          // any programme approves us, hasPartner() is false and this
          // is not drawn at all.
          if (_partnerLive) ...[
            const SizedBox(height: 22),

            Text(
              'Or look outside Batasari',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.grey.shade600,
              ),
            ),

            const SizedBox(height: 8),

            FilledButton.icon(
              onPressed: _openStaysPartner,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Find stays'),
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Said before they tap, not after they have booked. The
            // commission costs them nothing, but who they are paying
            // and who is answerable for the booking changes the moment
            // they leave - so that is their decision to make knowingly.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Opens a partner site. Booking and payment happen '
                'there, not in Batasari, and we may earn a commission '
                'at no extra cost to you.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.4,
                  color: Colors.grey.shade600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // HOTEL CARD
  // ============================================================

  Widget _buildHotelCard({required Hotel hotel, required int index}) {
    final bool selected = selectedHotel == index;

    final double totalCost = calculateHotelTotal(hotel.price.toDouble());

    return GestureDetector(
      // Tapping the card opens the details + photo gallery. The
      // explicit "Select" button below still selects in one tap.
      onTap: () {
        openHotelDetails(hotel, index);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary.withValues(alpha: 0.04) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppTheme.primary : Colors.grey.shade200,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ==================================================
            // IMAGE
            // ==================================================
            _buildHotelImage(hotel),

            const SizedBox(height: 15),

            // ==================================================
            // NAME
            // ==================================================
            Text(
              hotel.name,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172033),
              ),
            ),

            const SizedBox(height: 8),

            // ==================================================
            // TYPE
            // ==================================================
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: AppTheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                hotel.type,
                style: const TextStyle(
                  color: AppTheme.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            const SizedBox(height: 12),

            // ==================================================
            // RATING
            // ==================================================
            Row(
              children: [
                const Icon(Icons.star, color: Colors.orange, size: 18),
                const SizedBox(width: 5),
                Text(
                  hotel.rating.toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),

            const SizedBox(height: 9),

            // ==================================================
            // DISTANCE
            // ==================================================
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.location_on, color: Colors.red, size: 18),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    hotel.distance,
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            // ==================================================
            // FACILITIES
            // ==================================================
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (hotel.freeBreakfast) _buildFacilityChip('🍳 Breakfast'),
                if (hotel.freeWifi) _buildFacilityChip('📶 Free Wi-Fi'),
                if (hotel.parking) _buildFacilityChip('🚗 Parking'),
              ],
            ),

            const SizedBox(height: 18),

            // ==================================================
            // PRICE
            // ==================================================
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '₹${hotel.price}/night',
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '₹${totalCost.round()} total '
                        'for $tripNights '
                        '${tripNights == 1 ? 'night' : 'nights'}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 10),

                ElevatedButton(
                  onPressed: () {
                    selectHotel(index);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: selected ? Colors.green : AppTheme.primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: Text(
                    selected ? 'Selected' : 'Select',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // HOTEL IMAGE
  // ============================================================

  Widget _buildHotelImage(Hotel hotel) {
    return Stack(
      children: [
        NetworkPhoto(
          url: hotel.coverImage,
          height: 180,
          width: double.infinity,
          fallbackIcon: Icons.hotel,
        ),

        // Hint that there is more to see behind the card.
        if (hotel.images.length > 1)
          Positioned(
            bottom: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.photo_library_outlined,
                    size: 13,
                    color: Colors.white,
                  ),

                  const SizedBox(width: 5),

                  Text(
                    "${hotel.images.length} photos",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ============================================================
  // FACILITY CHIP
  // ============================================================

  Widget _buildFacilityChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          color: Colors.grey.shade700,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  // ============================================================
  // DEMO NOTICE
  // ============================================================

  Widget _buildDemoNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Colors.orange, size: 20),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              'These are demonstration hotel '
              'options for the current UI. '
              'Live hotel availability and pricing '
              'will be connected through an approved '
              'hotel API later.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: Colors.grey.shade700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
