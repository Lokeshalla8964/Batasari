import 'package:batasari/services/launch_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Security review, 24 Oct 2026 (L3): a link that comes from a map,
/// Wikidata or a server opens only as a web page.
void main() {
  test("web pages are links the app opens", () {
    for (final url in [
      "https://www.wonderla.com/",
      "http://www.hyderabadzoo.in",
      "https://wa.me/919876543210",
      "https://en.wikipedia.org/wiki/Charminar",
      " https://bpp.hmda.gov.in/book ",
    ]) {
      expect(LaunchService.isWebLink(url), isTrue, reason: url);
    }
  });

  test("nothing else is", () {
    for (final url in [
      null,
      "",
      "javascript:alert(1)",
      "JavaScript:alert(1)",
      "file:///data/data/com.batasari/shared_prefs/x.xml",
      "intent://scan/#Intent;scheme=zxing;end",
      "content://com.android.contacts/contacts",
      "data:text/html,<script>alert(1)</script>",
      "tel:+919876543210",
      "sms:+919876543210?body=hi",
      "market://details?id=com.example",
      "https://",
      "www.wonderla.com",
    ]) {
      expect(LaunchService.isWebLink(url), isFalse, reason: "$url");
    }
  });

  test("opening something that isn't a web page does nothing", () async {
    expect(await LaunchService.openLink("javascript:alert(1)"), isFalse);
    expect(await LaunchService.openBooking("intent://x#Intent;end"), isFalse);
  });
}
