import 'package:flutter/material.dart';

import '../theme/glass_theme.dart';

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
class NetworkPhoto extends StatelessWidget {
  final String? url;
  final double? height;
  final double? width;
  final BoxFit fit;
  final double radius;

  /// Shown while loading and when the image fails.
  final IconData fallbackIcon;

  const NetworkPhoto({
    super.key,
    required this.url,
    this.height,
    this.width,
    this.fit = BoxFit.cover,
    this.radius = 15,
    this.fallbackIcon = Icons.image_outlined,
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
    return Container(
      height: height,
      width: width,
      color: context.glass.chip,
      child:
          child ??
          Center(
            child: Icon(fallbackIcon, size: 40, color: context.glass.ink3),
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

  /// Called with the photo that was tapped, to open it full screen.
  /// The photo showing is then a Hero (tag: the photo) for the viewer
  /// to grow from.
  final ValueChanged<int>? onOpen;

  const PhotoGallery({
    super.key,
    required this.photos,
    this.height = 240,
    this.fallbackIcon = Icons.image_outlined,
    this.onOpen,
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
    if (widget.photos.isEmpty) {
      return NetworkPhoto(
        url: null,
        height: widget.height,
        width: double.infinity,
        radius: 0,
        fallbackIcon: widget.fallbackIcon,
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
              Widget photo = NetworkPhoto(
                url: widget.photos[index],
                height: widget.height,
                width: double.infinity,
                radius: 0,
                fallbackIcon: widget.fallbackIcon,
              );

              final open = widget.onOpen;
              if (open == null) return photo;

              // Only the photo showing is a Hero, so the pages either
              // side never share its tag.
              if (index == _current) {
                photo = Hero(tag: widget.photos[index], child: photo);
              }

              return Semantics(
                button: true,
                label:
                    "Photo ${index + 1} of ${widget.photos.length}. "
                    "Tap to view full screen",
                onTap: () => open(index),
                excludeSemantics: true,
                child: GestureDetector(onTap: () => open(index), child: photo),
              );
            },
          ),
        ),

        // Only worth showing the dots when there is more than one.
        if (widget.photos.length > 1)
          Positioned(
            bottom: 12,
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
            top: 12,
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
