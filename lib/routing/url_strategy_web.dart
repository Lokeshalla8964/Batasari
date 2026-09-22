import 'package:flutter_web_plugins/url_strategy.dart';

/// Drops the "#" from web URLs, so the app's paths are ordinary ones:
/// app.batasariapp.com/explore rather than
/// app.batasariapp.com/#/explore.
///
/// Requires the host to serve index.html for any path it does not
/// recognise - see web/vercel.json. Without that rewrite, every URL
/// but the root 404s on a page refresh.
void useCleanWebUrls() {
  usePathUrlStrategy();
}
