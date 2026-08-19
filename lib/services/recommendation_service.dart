class RecommendationResult {
  final String transport;
  final String transportReason;
  final String stay;
  final String stayReason;
  final String food;
  final String foodReason;
  final List<String> activities;

  RecommendationResult({
    required this.transport,
    required this.transportReason,
    required this.stay,
    required this.stayReason,
    required this.food,
    required this.foodReason,
    required this.activities,
  });
}

class RecommendationService {
  RecommendationResult getRecommendations({
    required double budget,
    required String transportPreference,
    required String stayPreference,
    required String foodPreference,
    required List<String> interests,
  }) {
    String transport;
    String transportReason;

    String stay;
    String stayReason;

    String food;
    String foodReason;

    if (budget < 10000) {
      transport = "Bus";
      transportReason = "Cheapest option that fits your budget.";

      stay = "Hostel";
      stayReason = "Affordable accommodation.";

      food = "Local Restaurants";
      foodReason = "Low-cost and authentic food.";
    } else if (budget < 20000) {
      transport = "Train";
      transportReason = "Best balance between comfort and cost.";

      stay = "Homestay";
      stayReason = "Comfortable and budget-friendly.";

      food = "Casual Restaurants";
      foodReason = "Good food at a reasonable price.";
    } else {
      transport = "Flight";
      transportReason = "Fastest travel option.";

      stay = "Hotel";
      stayReason = "Maximum comfort.";

      food = "Fine Dining";
      foodReason = "Premium dining experience.";
    }

    return RecommendationResult(
      transport: transport,
      transportReason: transportReason,
      stay: stay,
      stayReason: stayReason,
      food: food,
      foodReason: foodReason,
      activities: interests,
    );
  }
}
