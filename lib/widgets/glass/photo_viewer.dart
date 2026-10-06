import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/launch_service.dart';
import '../../theme/glass_theme.dart';
import '../large_photo_url.dart';
import 'glass_motion.dart';
import 'glass_perf.dart';

/// A place's photo - or a guide's photos - full screen: pinch or
/// double-tap to zoom, swipe sideways between photos, swipe down or
/// press back to close.
///
/// Shows the 640 px photo at once (it is already cached from the screen
/// it was opened from) and fades the sharper 1280 px copy in on top
/// when it arrives; nothing bigger is fetched until this opens.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({
    super.key,
    required this.photos,
    required this.title,
    this.initialIndex = 0,
    this.creditUrl,
    this.from,
  });

  /// The photos as the screen shows them: URLs or bundled assets.
  final List<String> photos;

  /// The place's name, for the top bar and screen readers.
  final String title;

  final int initialIndex;

  /// The photo's page on Wikimedia, behind the "Photo: Wikimedia
  /// Commons" chip. Null when the screen it came from shows no credit.
  final String? creditUrl;

  /// Where the photo sat on the screen it was opened from, when that
  /// screen is a sheet: the photo grows from there. A full page uses a
  /// Hero instead (tag: the photo), which Flutter can only fly between
  /// pages.
  final Rect? from;

  static Future<void> open(
    BuildContext context, {
    required List<String> photos,
    required String title,
    int initialIndex = 0,
    String? creditUrl,
    Rect? from,
  }) {
    final reduced = GlassMotion.reduced(context);

    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: reduced
            ? GlassMotion.reducedFade
            : const Duration(milliseconds: 350),
        reverseTransitionDuration: reduced
            ? GlassMotion.reducedFade
            : const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => PhotoViewer(
          photos: photos,
          title: title,
          initialIndex: initialIndex,
          creditUrl: creditUrl,
          from: reduced ? null : from,
        ),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer>
    with TickerProviderStateMixin {
  static const Color _ground = Color(0xFF03060E);
  static const double _zoomTo = 2.4;

  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;

  final Map<int, TransformationController> _zoom = {};
  bool _zoomed = false;

  late final AnimationController _zoomRun = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  );
  Animation<Matrix4>? _zoomTween;
  Offset? _doubleTapAt;

  /// Swipe down to close: how far the photo has been pulled.
  double _pull = 0;
  Offset? _pullStart;
  bool _pulling = false;
  late final AnimationController _pullBack = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
  );
  Animation<double>? _pullTween;

  /// Width / height of the first photo, for growing it from the sheet.
  double? _aspect;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  @override
  void initState() {
    super.initState();

    _zoomRun.addListener(() {
      final t = _zoomTween;
      if (t != null) _controller(_index).value = t.value;
    });
    _pullBack.addListener(() {
      final t = _pullTween;
      if (t != null) setState(() => _pull = t.value);
    });

    if (widget.from != null) _readAspect();
  }

  void _readAspect() {
    final photo = widget.photos[widget.initialIndex];
    final provider = _isAsset(photo)
        ? AssetImage(photo) as ImageProvider
        : NetworkImage(photo);

    _stream = provider.resolve(ImageConfiguration.empty);
    _listener = ImageStreamListener((info, _) {
      if (!mounted) return;
      setState(() => _aspect = info.image.width / info.image.height);
    }, onError: (_, _) {});
    _stream!.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_listener != null) _stream?.removeListener(_listener!);
    for (final c in _zoom.values) {
      c.dispose();
    }
    _pages.dispose();
    _zoomRun.dispose();
    _pullBack.dispose();
    super.dispose();
  }

  static bool _isAsset(String value) =>
      !value.startsWith("http://") && !value.startsWith("https://");

  TransformationController _controller(int i) => _zoom.putIfAbsent(i, () {
    final c = TransformationController();
    c.addListener(() {
      if (i != _index) return;
      final zoomed = c.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });
    return c;
  });

  void _zoomAround(Offset point) {
    final c = _controller(_index);
    final Matrix4 target;

    if (_zoomed) {
      target = Matrix4.identity();
    } else {
      final scene = c.toScene(point);
      target = Matrix4.identity()
        ..translateByDouble(
          -scene.dx * (_zoomTo - 1),
          -scene.dy * (_zoomTo - 1),
          0,
          1,
        )
        ..scaleByDouble(_zoomTo, _zoomTo, 1, 1);
    }

    if (GlassMotion.reduced(context)) {
      c.value = target;
      return;
    }

    _zoomTween = Matrix4Tween(
      begin: c.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoomRun, curve: Curves.easeOutCubic));
    _zoomRun.forward(from: 0);
  }

  void _zoomButton() {
    final size = MediaQuery.sizeOf(context);
    _zoomAround(Offset(size.width / 2, size.height / 2));
  }

  void _pullStarts(ScaleStartDetails d) {
    _pulling = !_zoomed && d.pointerCount == 1;
    if (!_pulling) return;
    _pullBack.stop();
    _pullStart = d.focalPoint - Offset(0, _pull);
  }

  void _pullMoves(ScaleUpdateDetails d) {
    if (!_pulling) return;
    if (d.pointerCount > 1) {
      // A pinch after all: let the photo zoom instead.
      _pulling = false;
      setState(() => _pull = 0);
      return;
    }
    setState(() => _pull = d.focalPoint.dy - _pullStart!.dy);
  }

  void _pullEnds(ScaleEndDetails d) {
    if (!_pulling) return;
    _pulling = false;

    final flick = d.velocity.pixelsPerSecond.dy.abs() > 800;

    if (_pull.abs() > 110 || (flick && _pull.abs() > 24)) {
      Navigator.of(context).maybePop();
      return;
    }

    if (GlassMotion.reduced(context)) {
      setState(() => _pull = 0);
      return;
    }

    _pullTween = Tween<double>(
      begin: _pull,
      end: 0,
    ).animate(CurvedAnimation(parent: _pullBack, curve: GlassMotion.spring));
    _pullBack.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final pull = (_pull.abs() / 300).clamp(0.0, 1.0);
    final chrome = (1 - pull * 2).clamp(0.0, 1.0);
    final route = ModalRoute.of(context);
    final animation = route?.animation;

    Widget photos = PageView.builder(
      controller: _pages,
      physics: _zoomed
          ? const NeverScrollableScrollPhysics()
          : const PageScrollPhysics(),
      itemCount: widget.photos.length,
      onPageChanged: (i) => setState(() {
        _index = i;
        _zoomed = _controller(i).value.getMaxScaleOnAxis() > 1.01;
      }),
      itemBuilder: (context, i) => _page(i),
    );

    photos = Transform.translate(
      offset: Offset(0, _pull),
      child: Transform.scale(scale: 1 - 0.15 * pull, child: photos),
    );

    // From a sheet: the photo grows from where it was, then the real,
    // zoomable one takes over.
    final from = widget.from;
    final aspect = _aspect;
    if (from != null && aspect != null && animation != null) {
      final real = photos;
      photos = AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final t = Curves.easeOutCubic.transform(animation.value);
          final flying =
              t < 1 && _index == widget.initialIndex && !_zoomed && _pull == 0;
          if (!flying) return real;

          return Stack(
            children: [
              Opacity(opacity: 0, child: real),
              _Grow(
                t: t,
                from: from,
                to: Offset.zero & MediaQuery.sizeOf(context),
                aspect: aspect,
                child: _plain(widget.photos[widget.initialIndex]),
              ),
            ],
          );
        },
      );
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      // The theme's text and ink, without painting anything.
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            Positioned.fill(
              child: ColoredBox(
                color: _ground.withValues(alpha: 1 - 0.7 * pull),
              ),
            ),
            Positioned.fill(
              child: Semantics(
                image: true,
                label: "Photo of ${widget.title}",
                child: photos,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: IgnorePointer(
                ignoring: chrome == 0,
                child: Opacity(opacity: chrome, child: _topBar()),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: chrome == 0,
                child: Opacity(opacity: chrome, child: _bottomBar()),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _page(int i) {
    final photo = widget.photos[i];
    Widget image = _SharpPhoto(url: photo);

    // The guide's gallery is a full page, so a Hero can fly from it.
    if (i == widget.initialIndex && widget.from == null) {
      image = Hero(tag: photo, child: image);
    }

    return GestureDetector(
      onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
      onDoubleTap: () {
        final at = _doubleTapAt;
        if (at != null) _zoomAround(at);
      },
      child: InteractiveViewer(
        transformationController: _controller(i),
        minScale: 1,
        maxScale: 4,
        onInteractionStart: _pullStarts,
        onInteractionUpdate: _pullMoves,
        onInteractionEnd: _pullEnds,
        child: SizedBox.expand(child: image),
      ),
    );
  }

  Widget _plain(String photo) => _isAsset(photo)
      ? Image.asset(photo, fit: BoxFit.fill)
      : Image.network(
          photo,
          fit: BoxFit.fill,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        );

  Widget _topBar() {
    final many = widget.photos.length > 1;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x99000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 6, 18),
          child: Row(
            children: [
              IconButton(
                tooltip: "Close",
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GlassTheme.heading(18, color: Colors.white),
                ),
              ),
              if (many)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    "${_index + 1} / ${widget.photos.length}",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              IconButton(
                tooltip: _zoomed ? "Zoom out" : "Zoom in",
                onPressed: _zoomButton,
                icon: Icon(
                  _zoomed ? Icons.zoom_out : Icons.zoom_in,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    final credit = widget.creditUrl;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0x99000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (credit != null) ...[
                GestureDetector(
                  onTap: () => LaunchService.openLink(credit),
                  child: const DarkGlass(
                    padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.open_in_new, size: 14, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          "Photo: Wikimedia Commons",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Text(
                "Double-tap to zoom · Swipe down to close",
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 640 px photo at once, the 1280 px one faded in over it when it
/// arrives. A small spinner shows only if that takes over a second; if
/// the big one fails the 640 one simply stays - never an error box.
class _SharpPhoto extends StatefulWidget {
  const _SharpPhoto({required this.url});

  final String url;

  @override
  State<_SharpPhoto> createState() => _SharpPhotoState();
}

class _SharpPhotoState extends State<_SharpPhoto> {
  bool _bigShown = false;
  bool _bigFailed = false;
  bool _slow = false;
  Timer? _timer;

  bool get _isAsset =>
      !widget.url.startsWith("http://") && !widget.url.startsWith("https://");

  String get _big => largePhotoUrl(widget.url);

  bool get _hasBig => !_isAsset && _big != widget.url;

  @override
  void initState() {
    super.initState();
    if (_hasBig) {
      _timer = Timer(const Duration(seconds: 1), () {
        if (mounted && !_bigShown && !_bigFailed) setState(() => _slow = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _later(VoidCallback change) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(change);
    });
  }

  @override
  Widget build(BuildContext context) {
    final small = _isAsset
        ? Image.asset(
            widget.url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => _missing(),
          )
        : Image.network(
            widget.url,
            fit: BoxFit.contain,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) => _missing(),
          );

    if (!_hasBig) return small;

    return Stack(
      fit: StackFit.expand,
      children: [
        small,
        if (!_bigFailed)
          Image.network(
            _big,
            fit: BoxFit.contain,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            frameBuilder: (context, child, frame, synchronous) {
              if (frame == null) return const SizedBox.shrink();
              if (!_bigShown) _later(() => _bigShown = true);
              if (synchronous) return child;

              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 300),
                builder: (_, v, c) => Opacity(opacity: v, child: c),
                child: child,
              );
            },
            errorBuilder: (_, _, _) {
              if (!_bigFailed) _later(() => _bigFailed = true);
              return const SizedBox.shrink();
            },
          ),
        if (_slow && !_bigShown && !_bigFailed)
          const Align(
            alignment: Alignment(0, 0.82),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white70,
              ),
            ),
          ),
      ],
    );
  }

  Widget _missing() => const Center(
    child: Icon(Icons.image_outlined, size: 44, color: Colors.white38),
  );
}

/// The photo growing from the sheet: the window opens from where the
/// photo was (filled, as the sheet shows it) to the whole screen (the
/// photo whole, as the viewer shows it).
class _Grow extends StatelessWidget {
  const _Grow({
    required this.t,
    required this.from,
    required this.to,
    required this.aspect,
    required this.child,
  });

  final double t;
  final Rect from;
  final Rect to;
  final double aspect;
  final Widget child;

  Rect _cover(Rect box) => aspect > box.width / box.height
      ? Rect.fromCenter(
          center: box.center,
          width: box.height * aspect,
          height: box.height,
        )
      : Rect.fromCenter(
          center: box.center,
          width: box.width,
          height: box.width / aspect,
        );

  Rect _contain(Rect box) => aspect > box.width / box.height
      ? Rect.fromCenter(
          center: box.center,
          width: box.width,
          height: box.width / aspect,
        )
      : Rect.fromCenter(
          center: box.center,
          width: box.height * aspect,
          height: box.height,
        );

  @override
  Widget build(BuildContext context) {
    final window = Rect.lerp(from, to, t)!;
    final photo = Rect.lerp(_cover(from), _contain(to), t)!;

    return Positioned.fromRect(
      rect: window,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30 * (1 - t)),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: photo.left - window.left,
              top: photo.top - window.top,
              width: photo.width,
              height: photo.height,
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// Dark glass for words and buttons that sit on a photo.
class DarkGlass extends StatelessWidget {
  const DarkGlass({
    super.key,
    required this.child,
    this.padding,
    this.circle = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final bool circle;

  @override
  Widget build(BuildContext context) {
    // Darker where there is no blur behind it (the website), so the
    // words still read on a bright photo.
    final tint = GlassPerf.lite
        ? const Color(0x8C000000)
        : const Color(0x61000000);
    final shape = circle
        ? ShapeDecoration(
            color: tint,
            shape: CircleBorder(side: BorderSide(color: Color(0x33FFFFFF))),
          )
        : ShapeDecoration(
            color: tint,
            shape: StadiumBorder(
              side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
            ),
          );

    return ClipPath(
      clipper: ShapeBorderClipper(
        shape: circle ? const CircleBorder() : const StadiumBorder(),
      ),
      child: BackdropFilter(
        enabled: !GlassPerf.lite,
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: shape,
          child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
        ),
      ),
    );
  }
}
