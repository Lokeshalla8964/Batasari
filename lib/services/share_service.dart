import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Sharing a post out of the app.
///
/// What is actually possible, so the UI never promises more:
///
///  - **Instagram Stories** - a direct intent hands Instagram the image
///    and it opens with that image already loaded in the Story editor.
///    The user taps "Your story" to publish.
///  - **Everything else** (Instagram feed, Facebook, WhatsApp) - the
///    system share sheet. The user picks the app, then confirms there.
///
/// What is NOT possible: publishing to someone's Instagram or Facebook
/// feed without them confirming inside that app. Meta closed that to
/// third parties. Nothing here should imply otherwise.
class ShareService {
  ShareService._();

  static const MethodChannel _channel = MethodChannel(
    "batasari/share",
  );

  // ============================================================
  // IMAGE FETCH
  // ============================================================

  /// Downloads a remote image to a temp file.
  ///
  /// Both share paths need a real file on disk - neither Instagram nor
  /// the share sheet accepts a bare https URL as an image.
  static Future<File?> _download(String url) async {
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        return null;
      }

      final dir = await getTemporaryDirectory();

      final file = File(
        "${dir.path}/batasari_share_"
        "${DateTime.now().millisecondsSinceEpoch}.jpg",
      );

      await file.writeAsBytes(response.bodyBytes);

      return file;
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // SHARE SHEET
  // ============================================================

  /// Opens the system share sheet. Instagram, Facebook, WhatsApp and
  /// everything else the phone has appear here.
  ///
  /// Returns false when the image could not be fetched, so the caller
  /// can say so rather than opening an empty sheet.
  static Future<bool> shareImage({
    required String imageUrl,
    required String caption,
  }) async {
    final file = await _download(imageUrl);

    if (file == null) {
      return false;
    }

    try {
      await Share.shareXFiles(
        [XFile(file.path)],
        text: "$caption\n\nvia Batasari",
      );

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Shares an image already rendered in memory - the trip recap card.
  ///
  /// On a phone the bytes go to a temp file first, because the share
  /// sheet (and Instagram in particular) wants a real file. A browser
  /// has no file system to write to, so there the bytes are handed over
  /// directly and the browser's own share or download takes them.
  static Future<bool> shareImageBytes({
    required Uint8List bytes,
    required String caption,
    String fileName = "batasari-trip.png",
  }) async {
    try {
      if (kIsWeb) {
        await Share.shareXFiles(
          [XFile.fromData(bytes, mimeType: "image/png", name: fileName)],
          text: caption,
        );

        return true;
      }

      final dir = await getTemporaryDirectory();
      final file = File(
        "${dir.path}/${DateTime.now().millisecondsSinceEpoch}_$fileName",
      );

      await file.writeAsBytes(bytes);

      await Share.shareXFiles([XFile(file.path)], text: caption);

      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // SHARE TEXT
  // ============================================================

  /// Opens the share sheet with plain text - used to invite people to
  /// a companion trip through WhatsApp, which is where these
  /// conversations actually happen.
  ///
  /// This is the one place Batasari reaches people who do not have it
  /// installed yet, so the text has to stand on its own: someone
  /// reading it in a group chat should understand the trip without
  /// tapping anything.
  static Future<bool> shareText(String message) async {
    if (message.trim().isEmpty) {
      return false;
    }

    try {
      await Share.share(message);

      return true;
    } catch (_) {
      return false;
    }
  }

  // ============================================================
  // INSTAGRAM STORIES
  // ============================================================

  /// Hands the image straight to Instagram's Story editor.
  ///
  /// Returns false when Instagram is not installed or the intent is
  /// refused, so the caller can fall back to [shareImage].
  static Future<bool> shareToInstagramStory({
    required String imageUrl,
  }) async {
    final file = await _download(imageUrl);

    if (file == null) {
      return false;
    }

    try {
      final ok = await _channel.invokeMethod<bool>(
        "instagramStory",
        {"path": file.path},
      );

      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Sends an image rendered in the app - the trip recap card - straight
  /// into an Instagram story, through the same native bridge the meme
  /// feed uses. The bytes go to a temp file first because Instagram
  /// only accepts a content:// URI from a FileProvider.
  static Future<bool> shareBytesToInstagramStory(Uint8List bytes) async {
    if (kIsWeb) return false;

    try {
      final dir = await getTemporaryDirectory();
      final file = File(
        "${dir.path}/batasari_story_${DateTime.now().millisecondsSinceEpoch}.png",
      );

      await file.writeAsBytes(bytes);

      final ok = await _channel.invokeMethod<bool>(
        "instagramStory",
        {"path": file.path},
      );

      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Whether Instagram is installed, so the button can be hidden when
  /// tapping it could only fail.
  static Future<bool> hasInstagram() async {
    try {
      final ok = await _channel.invokeMethod<bool>("hasInstagram");

      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
