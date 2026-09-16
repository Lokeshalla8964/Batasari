import 'package:supabase_flutter/supabase_flutter.dart';

/// One tour operator selling finished trips on Batasari.
///
/// Not a package. There is no package inventory yet - operators apply
/// through the partner portal and say which destinations they cover,
/// and that is all anyone can truthfully show until an operator can
/// actually list a priced trip. The Explore section says so rather
/// than dressing an operator list up as a catalogue.
class PackageOperator {
  final String id;
  final String name;

  final String? city;

  /// Free text the operator typed into their application: "Araku,
  /// Srisailam, Goa". Null when they did not say.
  final String? destinations;

  const PackageOperator({
    required this.id,
    required this.name,
    this.city,
    this.destinations,
  });

  factory PackageOperator.fromJson(Map<String, dynamic> json) {
    return PackageOperator(
      id: json["id"] as String,
      name: (json["name"] as String?) ?? "Operator",
      city: json["city"] as String?,
      destinations: json["destinations"] as String?,
    );
  }
}

/// Reads the approved package operators.
///
/// Goes through public_package_operators(), not the partners table -
/// travellers cannot read partners at all, and should not: it holds
/// GSTIN, PAN, contact details and rejection notes. The function
/// returns four safe fields and only for approved rows, so a pending
/// or rejected business can never surface here.
class PackageOperatorService {
  PackageOperatorService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static Future<List<PackageOperator>> browse() async {
    try {
      final rows = await _client.rpc("public_package_operators");

      return List<Map<String, dynamic>>.from(rows as List)
          .map(PackageOperator.fromJson)
          .toList();
    } catch (_) {
      // An empty list and a failed call look the same to the caller on
      // purpose: the section renders the same "none yet" state either
      // way, and a traveller browsing destinations has no use for a
      // database error.
      return const [];
    }
  }
}
