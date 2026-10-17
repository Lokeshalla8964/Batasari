import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/temple_links.dart';
import '../services/launch_service.dart';
import '../theme/look.dart';
import 'look_widgets.dart';

/// "Book on the official app": a temple's own app or booking website,
/// on its place page and famous-place sheet. Nothing at all for a place
/// that isn't a temple with one (see temple_links.dart for how each was
/// checked).
class TempleOfficialCard extends StatelessWidget {
  const TempleOfficialCard({
    super.key,
    required this.place,
    this.wikidata,
    this.color,
    this.margin,
  });

  final String place;

  /// The place's Wikidata id, when it has one: matched by that alone.
  final String? wikidata;

  /// The card's colour; the theme's card colour when not given.
  final Color? color;

  final EdgeInsets? margin;

  @override
  Widget build(BuildContext context) {
    final links = templeLinksFor(place, wikidata: wikidata);
    if (links.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: margin ?? const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final link in links) _OfficialLink(link: link, color: color),
        ],
      ),
    );
  }
}

class _OfficialLink extends StatelessWidget {
  const _OfficialLink({required this.link, this.color});

  final TempleLink link;
  final Color? color;

  /// A phone gets the app's store page (it says "Open" when the app is
  /// already installed), in the app and in a phone's browser alike. A
  /// computer, or a temple with no app, gets the official website.
  String? get _target {
    final android = link.androidPackage, ios = link.iosAppId;
    final play = android == null
        ? null
        : "https://play.google.com/store/apps/details?id=$android";
    if (defaultTargetPlatform == TargetPlatform.android && play != null) {
      return play;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS && ios != null) {
      return "https://apps.apple.com/app/id$ios";
    }
    return link.webUrl ?? play;
  }

  bool get _opensApp => _target != null && _target != link.webUrl;

  @override
  Widget build(BuildContext context) {
    final l = context.look;
    final target = _target;
    if (target == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: l.card(radius: 22, color: color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_outlined, size: 16, color: l.success),
              const SizedBox(width: 6),
              CapsLabel(
                _opensApp
                    ? "The temple's official app"
                    : "The temple's official website",
                color: l.success,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(link.title, style: LookText.heading(20, color: l.ink)),
          if (link.publisher case final publisher?) ...[
            const SizedBox(height: 2),
            Text(
              "by $publisher",
              style: TextStyle(fontSize: 13, color: l.soft),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            link.about,
            style: TextStyle(fontSize: 14, height: 1.45, color: l.ink),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => LaunchService.openLink(target),
              style: FilledButton.styleFrom(
                backgroundColor: l.navy,
                foregroundColor: l.onNavy,
                minimumSize: const Size(0, 48),
                shape: const StadiumBorder(),
              ),
              icon: Icon(
                _opensApp ? Icons.download_rounded : Icons.open_in_new,
                size: 18,
              ),
              label: Text(
                !_opensApp
                    ? "Open the official website"
                    // A long name ("Shri Kashi Vishwanath Temple") would
                    // crowd the button.
                    : link.title.length <= 16
                    ? "Get the ${link.title} app"
                    : "Get the official app",
              ),
            ),
          ),
          // The website too, for anyone who'd rather not install an app.
          if (_opensApp && link.webUrl != null)
            Center(
              child: TextButton(
                onPressed: () => LaunchService.openLink(link.webUrl),
                child: const Text("Or use the official website"),
              ),
            ),
        ],
      ),
    );
  }
}
