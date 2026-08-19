const List<String> _monthNames = [
  "Jan",
  "Feb",
  "Mar",
  "Apr",
  "May",
  "Jun",
  "Jul",
  "Aug",
  "Sep",
  "Oct",
  "Nov",
  "Dec",
];

/// "19 Aug 2026"
String formatDate(DateTime date) {
  return "${date.day} ${_monthNames[date.month - 1]} ${date.year}";
}

/// "19/8/2026"
String formatShortDate(DateTime date) {
  return "${date.day}/${date.month}/${date.year}";
}

/// Rupees with Indian digit grouping: 105000 -> "₹1,05,000".
String formatRupees(int amount) {
  final digits = amount.abs().toString();

  String grouped;
  if (digits.length <= 3) {
    grouped = digits;
  } else {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);

    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);

    grouped = "${parts.join(",")},$last3";
  }

  return "${amount.isNegative ? "-₹" : "₹"}$grouped";
}

/// "2 Adults, 1 Child" — skips the counts that are zero.
String formatTravellers({
  required int adults,
  required int children,
  required int infants,
}) {
  final parts = <String>[
    "$adults ${adults == 1 ? "Adult" : "Adults"}",
    if (children > 0) "$children ${children == 1 ? "Child" : "Children"}",
    if (infants > 0) "$infants ${infants == 1 ? "Infant" : "Infants"}",
  ];

  return parts.join(", ");
}
