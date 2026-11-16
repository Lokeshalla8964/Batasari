import 'package:flutter/material.dart';

import '../theme/look.dart';

/// An image that always has a loading state and a fallback.
///
/// Handles both remote URLs and bundled assets. That second case is
/// not cosmetic: destination_data.dart stores paths like
/// "assets/images/destinations/araku.jpg", and passing those to
/// Image.network fails every time, so every destination photo in the
/// app was broken.
///
/// Every remote image in the app goes through here. Image.network on
/// its own has no placeholder and, without an errorBuilder, throws a
/// grey exception box the moment the user is offline or a host blocks
/// the request (CORS on Flutter web is the usual culprit).
///
/// This is also the seam for a photo API later: swap what happens
/// inside this widget and every screen picks it up.
/// [url] decoded at about the size it is shown - twice over, so a photo
/// wider than it is tall still fills a circle - instead of the full 1600
/// pixels it was uploaded at. Full-size decodes for small avatars made
/// lists stutter on cheaper phones and can run them out of memory
/// (smoothness check, 14 Nov 2026).
ImageProvider sizedNetworkImage(BuildContext context, String url, double size) {
  final px = (size * 2 * MediaQuery.devicePixelRatioOf(context)).ceil();
  return ResizeImage(
    NetworkImage(url),
    width: px,
    height: px,
    policy: ResizeImagePolicy.fit,
  );
}

/// The decode width for a photo [width] logical pixels wide, or null
/// when its width isn't fixed.
int? decodeWidth(BuildContext context, double? width) =>
    width == null || !width.isFinite
    ? null
    : (width * MediaQuery.devicePixelRatioOf(context)).ceil();

class NetworkPhoto extends StatelessWidget {
  final String? url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final double radius;

  /// Shown while loading and when the image fails.
  final IconData fallbackIcon;

  /// The colour behind that; the look's raised grey when not set. A
  /// place's photo waits on the place's own colour.
  final Color? placeholderColor;

  const NetworkPhoto({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.radius = 15,
    this.fallbackIcon = Icons.image_outlined,
    this.placeholderColor,
  });

  /// A bundled asset rather than something to fetch. Anything that is
  /// not an http(s) URL is treated as a local path.
  static bool _isAsset(String value) {
    final v = value.trim();

    return !v.startsWith("http://") && !v.startsWith("https://");
  }

  @override
  Widget build(BuildContext context) {
    final image = url;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        width: width,
        child: image == null || image.trim().isEmpty
            ? _placeholder(context)
            : _isAsset(image)
            ? Image.asset(
                image,
                height: height,
                width: width,
                fit: fit,
                errorBuilder: (context, error, stackTrace) =>
                    _placeholder(context),
              )
            : Image.network(
                image,
                height: height,
                width: width,
                fit: fit,
                cacheWidth: decodeWidth(context, width),
                // Wikimedia's photo links redirect without CORS headers,
                // which the web build's image decoder needs; a plain
                // browser <img> shows them anyway.
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;

                  return _placeholder(
                    context,
                    child: Center(
                      child: SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          value: progress.expectedTotalBytes != null
                              ? progress.cumulativeBytesLoaded /
                                    progress.expectedTotalBytes!
                              : null,
                        ),
                      ),
                    ),
                  );
                },
                errorBuilder: (context, error, stackTrace) =>
                    _placeholder(context),
              ),
      ),
    );
  }

  Widget _placeholder(BuildContext context, {Widget? child}) {
    final l = context.look;
    final on = placeholderColor;

    return Container(
      height: height,
      width: width,
      color: on ?? l.raised,
      child:
          child ??
          Center(
            child: Icon(
              fallbackIcon,
              size: 40,
              color: on == null
                  ? l.faint
                  : Colors.white.withValues(alpha: 0.35),
            ),
          ),
    );
  }
}

/// A swipeable gallery of [NetworkPhoto]s with a dot indicator.
///
/// Falls back to a single placeholder when there are no photos, so
/// callers never have to special-case an empty list.
class PhotoGallery extends StatefulWidget {
  final List<String> photos;
  final double height;
  final IconData fallbackIcon;

  /// A place's own colour: the photos melt into it at the bottom, under
  /// a soft shade at the top for buttons over them. The dots stay on
  /// top of both.
  final Color? fadeTo;

  /// Room for the phone's status bar above the photo counter, when the
  /// gallery runs up under it.
  final double topInset;

  const PhotoGallery({
    super.key,
    required this.photos,
    this.height = 240,
    this.fallbackIcon = Icons.image_outlined,
    this.fadeTo,
    this.topInset = 0,
  });

  @override
  State<PhotoGallery> createState() => _PhotoGalleryState();
}

class _PhotoGalleryState extends State<PhotoGallery> {
  final PageController _controller = PageController();

  int _current = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fade = widget.fadeTo;

    final shade = fade == null
        ? null
        : Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // Solid colour for the last few pixels, so the photo
                    // meets the header under it without a line. Fading
                    // until the very last pixel left a seam on the web
                    // (Lokesh, 10 Nov 2026: "a line appeared").
                    stops: const [0, 0.3, 0.64, 0.95, 1],
                    colors: [
                      Colors.black.withValues(alpha: 0.32),
                      Colors.transparent,
                      fade.withValues(alpha: 0),
                      fade,
                      fade,
                    ],
                  ),
                ),
              ),
            ),
          );

    if (widget.photos.isEmpty) {
      return Stack(
        children: [
          NetworkPhoto(
            url: null,
            height: widget.height,
            width: double.infinity,
            radius: 0,
            fallbackIcon: widget.fallbackIcon,
          ),
          ?shade,
        ],
      );
    }

    return Stack(
      children: [
        SizedBox(
          height: widget.height,
          width: double.infinity,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.photos.length,
            onPageChanged: (index) {
              setState(() {
                _current = index;
              });
            },
            itemBuilder: (context, index) {
              return NetworkPhoto(
                url: widget.photos[index],
                height: widget.height,
                width: double.infinity,
                radius: 0,
                fallbackIcon: widget.fallbackIcon,
              );
            },
          ),
        ),

        ?shade,

        // Only worth showing the dots when there is more than one.
        if (widget.photos.length > 1)
          Positioned(
            bottom: fade == null ? 12 : 18,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(widget.photos.length, (index) {
                final active = index == _current;

                return AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  height: 7,
                  width: active ? 20 : 7,
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.white70,
                    borderRadius: BorderRadius.circular(10),
                  ),
                );
              }),
            ),
          ),

        if (widget.photos.length > 1)
          Positioned(
            top: 12 + widget.topInset,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                "${_current + 1}/${widget.photos.length}",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
