import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/profile_basics.dart';
import 'push_service.dart';
import 'rider_help_service.dart';
import 'update_notifier.dart';

/// Real authentication, replacing the fake login.
///
/// What it replaced: `login_screen` accepted any 10-digit number and
/// pushed straight to an OTP screen whose code was the hardcoded string
/// "123456". Nobody had an identity, and every install was the same
/// anonymous person.
///
/// Flow now: enter an email, Supabase mails a 6-digit code, the code is
/// verified server-side. Sign-up and sign-in are the same path - if the
/// email has never been seen, an account is created for it.
class AuthService {
  AuthService._();

  static SupabaseClient get _client => Supabase.instance.client;

  // ============================================================
  // SESSION
  // ============================================================

  static Session? get session => _client.auth.currentSession;

  static User? get user => _client.auth.currentUser;

  static bool get isSignedIn => session != null;

  /// The signed-in user's email, or null when signed out.
  static String? get email => user?.email;

  /// The name stored on the user's profile row.
  ///
  /// Kept separate from the auth-metadata copy because the two can
  /// drift: a profile row edited directly, or metadata that was never
  /// written, would otherwise leave the app greeting someone by their
  /// email address while their real name sat in the database. Filled
  /// by [refreshProfile] and published so every screen showing the
  /// name updates the moment it changes.
  static final ValueNotifier<String?> profileName = ValueNotifier<String?>(
    null,
  );

  /// Best available display name, in order of trustworthiness:
  /// the profile row, then auth metadata, then the part of the email
  /// before the @ so the UI never has to render an empty greeting.
  static String get displayName {
    final stored = profileName.value;

    if (stored != null && stored.trim().isNotEmpty) {
      return stored.trim();
    }

    final meta =
        user?.userMetadata?["full_name"] ?? user?.userMetadata?["display_name"];

    if (meta is String && meta.trim().isNotEmpty) {
      return meta.trim();
    }

    final mail = email;

    if (mail != null && mail.contains("@")) {
      return mail.split("@").first;
    }

    return "Traveller";
  }

  /// True when the account has no real name set yet - the app is
  /// falling back to their email address. Screens can use this to
  /// prompt for a name rather than greeting someone as
  /// "lokeshalla8964".
  static bool get hasRealName {
    final stored = profileName.value;

    if (stored != null && stored.trim().isNotEmpty) {
      return true;
    }

    final meta =
        user?.userMetadata?["full_name"] ?? user?.userMetadata?["display_name"];

    return meta is String && meta.trim().isNotEmpty;
  }

  /// Short, stable, quotable form of the signed-in user's id.
  ///
  /// The profile screen and the group member list both built this by
  /// hand, and both called substring(0, 8), which throws a RangeError
  /// on anything shorter than eight characters. Supabase uids are long
  /// enough, but the id is whatever the auth provider hands back, and
  /// a crash on the profile screen is a poor way to discover that.
  static String get shortUserId {
    final id = user?.id;

    if (id == null || id.isEmpty) {
      return "-";
    }

    final compact = id.replaceAll("-", "");

    if (compact.length <= 8) {
      return compact.toUpperCase();
    }

    return compact.substring(0, 8).toUpperCase();
  }

  /// Up to two initials for the avatar.
  static String get initials {
    final parts = displayName.trim().split(RegExp(r"[\s._-]+"))
      ..removeWhere((p) => p.isEmpty);

    if (parts.isEmpty) {
      return "?";
    }

    if (parts.length == 1) {
      return parts.first[0].toUpperCase();
    }

    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  // ============================================================
  // SIGN IN
  // ============================================================

  /// Mails a 6-digit code. Creates the account if the email is new.
  ///
  /// Throws [AuthException] with a message worth showing the user.
  static Future<void> sendCode(String email) async {
    await _client.auth.signInWithOtp(
      email: email.trim(),
      shouldCreateUser: true,
    );
  }

  /// Verifies the code. On success the session is stored on the device
  /// and survives restarts.
  static Future<void> verifyCode({
    required String email,
    required String code,
  }) async {
    await _client.auth.verifyOTP(
      email: email.trim(),
      token: code.trim(),
      type: OtpType.email,
    );
  }

  /// Email and password - for accounts given a password, such as the
  /// one Razorpay's reviewers use to check the payment flow. Everyone
  /// else signs in with a code.
  static Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  /// Texts a 6-digit code to an E.164 phone number (e.g. "+919876543210").
  /// Creates the account if the number is new.
  ///
  /// Requires an SMS provider (Twilio, MessageBird, Vonage...) to be
  /// configured in the Supabase project's Auth settings. Without one,
  /// Supabase rejects this with "Unsupported phone provider" - readable
  /// via [readableError] - rather than silently doing nothing.
  static Future<void> sendPhoneCode(String phone) async {
    await _client.auth.signInWithOtp(
      phone: phone.trim(),
      shouldCreateUser: true,
    );
  }

  /// Verifies a phone code. Same session behaviour as [verifyCode].
  static Future<void> verifyPhoneCode({
    required String phone,
    required String code,
  }) async {
    await _client.auth.verifyOTP(
      phone: phone.trim(),
      token: code.trim(),
      type: OtpType.sms,
    );
  }

  static Future<void> signOut() async {
    // Stop this account's notifications before its session goes.
    await UpdateNotifier.stop();
    await PushService.stop();
    await RiderHelpService.stop();

    await _client.auth.signOut();

    // Otherwise the next account to sign in on this device briefly
    // shows the previous user's photo and name.
    avatarUrl.value = null;
    profileName.value = null;
  }

  // ============================================================
  // PROFILE
  // ============================================================

  /// The user's profile row. A database trigger creates it when the
  /// account is created, so this should not be null for a signed-in
  /// user - but it is treated as nullable rather than assumed.
  static Future<Map<String, dynamic>?> profile() async {
    try {
      final id = user?.id;

      if (id == null) {
        return null;
      }

      return await _client.from("profiles").select().eq("id", id).maybeSingle();
    } catch (_) {
      return null;
    }
  }

  /// Batasari is for adults: strangers meet to travel, and India's data
  /// law (DPDP Act 2023) needs a parent's consent before an app handles
  /// a child's data - consent this app has no way to collect. So the
  /// Terms say 18+, and sign-up asks for a date of birth that says so.
  static const int minimumAge = 18;

  /// The latest date of birth that is [minimumAge] today.
  static DateTime get latestAllowedBirthDate {
    final now = DateTime.now();
    return DateTime(now.year - minimumAge, now.month, now.day);
  }

  /// Whether a signed-in account still has to finish sign-up: a name, a
  /// date of birth, a gender and at least one language. Checked after
  /// sign-in and on every Home visit, so an account made before one of
  /// them was asked is asked once. A gender staff confirmed with the
  /// Verified tick counts as chosen.
  static bool needsDetails(Map<String, dynamic>? row) {
    final name = row?["full_name"];
    final born = row?["date_of_birth"];
    final languages = row?["languages"];

    return name is! String ||
        name.trim().isEmpty ||
        born == null ||
        "$born".trim().isEmpty ||
        Gender.of(row) == null ||
        Languages.parse(languages is String ? languages : null).isEmpty;
  }

  static Future<bool> updateProfile({
    String? displayName,
    String? homeCity,
    String? phone,
    String? profileImageUrl,
    DateTime? dateOfBirth,
    String? gender,
    String? languages,
  }) async {
    final id = user?.id;

    if (id == null) {
      return false;
    }

    final changes = <String, dynamic>{
      "updated_at": DateTime.now().toIso8601String(),
      "full_name": ?displayName,
      "home_city": ?homeCity,
      "phone": ?phone,
      "profile_image_url": ?profileImageUrl,
      "date_of_birth": ?dateOfBirth?.toIso8601String().substring(0, 10),
      "gender": ?gender,
      "languages": ?languages,
    };

    try {
      await _client.from("profiles").update(changes).eq("id", id);

      if (displayName != null) {
        await _client.auth.updateUser(
          UserAttributes(data: {"full_name": displayName}),
        );

        // Publish immediately so the home greeting and every other
        // place showing the name updates without a re-fetch.
        profileName.value = displayName.trim().isEmpty
            ? null
            : displayName.trim();
      }

      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves the rest of the profile - the "About me" details and the
  /// travel preferences. Keys are profiles columns; a blank string
  /// clears the field. Only the columns members may edit are accepted
  /// by the database (see migration profile_about_me).
  static Future<bool> saveProfileDetails(Map<String, Object?> fields) async {
    final id = user?.id;

    if (id == null) return false;

    final changes = <String, Object?>{
      "updated_at": DateTime.now().toIso8601String(),
      for (final e in fields.entries)
        e.key: (e.value is String && (e.value as String).trim().isEmpty)
            ? null
            : (e.value is String ? (e.value as String).trim() : e.value),
    };

    try {
      await _client.from("profiles").update(changes).eq("id", id);
      return true;
    } catch (e) {
      debugPrint("saveProfileDetails: $e");
      return false;
    }
  }

  // ============================================================
  // PROFILE PHOTO
  // ============================================================

  /// The signed-in user's profile photo URL.
  ///
  /// Shared by every avatar in the app (home header, home app bar,
  /// profile, edit profile) so that changing the photo in one place
  /// updates all of them at once - without each screen having to fetch
  /// the profile row itself, and without passing the URL down through
  /// constructors. Null means "no photo set", which renders as
  /// initials.
  static final ValueNotifier<String?> avatarUrl = ValueNotifier<String?>(null);

  /// Reads the stored photo URL and name into [avatarUrl] and
  /// [profileName] in a single profile fetch.
  ///
  /// Call after sign-in and on app start; safe to call repeatedly.
  static Future<void> refreshProfile() async {
    if (user == null) {
      avatarUrl.value = null;
      profileName.value = null;
      return;
    }

    final row = await profile();

    final url = row?["profile_image_url"];
    final name = row?["full_name"];

    avatarUrl.value = (url is String && url.trim().isNotEmpty) ? url : null;

    profileName.value = (name is String && name.trim().isNotEmpty)
        ? name.trim()
        : null;
  }

  /// Kept as the old name so existing callers keep working - it always
  /// loaded the whole profile row anyway, not just the photo.
  static Future<void> refreshAvatar() => refreshProfile();

  /// Uploads a new profile photo and points the profile row at it.
  ///
  /// Files go under the caller's own uid folder, which the storage
  /// policy requires - same convention `PostService` uses for
  /// travel-posts. Returns the public URL, or null if nobody is signed
  /// in or either step failed.
  ///
  /// A timestamped filename is used rather than a fixed one so a
  /// replaced photo gets a new URL: overwriting a single path would
  /// leave every cached copy (and every `Image.network` already on
  /// screen) showing the old picture.
  static Future<String?> uploadAvatar({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final id = user?.id;

    if (id == null) {
      return null;
    }

    try {
      final ext = fileName.contains(".") ? fileName.split(".").last : "jpg";
      final path = "$id/${DateTime.now().millisecondsSinceEpoch}.$ext";

      await _client.storage
          .from("avatars")
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _imageContentType(ext)),
          );

      final url = _client.storage.from("avatars").getPublicUrl(path);

      final saved = await updateProfile(profileImageUrl: url);

      if (!saved) {
        return null;
      }

      // Publish immediately so every avatar on screen swaps to the new
      // photo without needing a re-fetch.
      avatarUrl.value = url;

      return url;
    } catch (_) {
      return null;
    }
  }

  static String _imageContentType(String ext) {
    switch (ext.toLowerCase()) {
      case "png":
        return "image/png";
      case "webp":
        return "image/webp";
      case "heic":
        return "image/heic";
      default:
        return "image/jpeg";
    }
  }

  // ============================================================
  // SUBSCRIPTION
  // ============================================================

  /// "free" or "premium", answered by the server.
  ///
  /// Deliberately not read from profiles: users can edit their own
  /// profile row, so a tier stored there could be set to premium by
  /// anyone. user_tier() also treats an expired subscription as free,
  /// rather than granting benefits forever after one payment.
  static Future<String> tier() async {
    final id = user?.id;

    if (id == null) {
      return "free";
    }

    try {
      final value = await _client.rpc("user_tier", params: {"uid": id});

      return value?.toString() ?? "free";
    } catch (_) {
      // Failing closed: a network problem must not hand out premium.
      return "free";
    }
  }

  static Future<bool> isPremium() async => await tier() == "premium";

  // ============================================================
  // ERRORS
  // ============================================================

  /// Turns a thrown error into something worth showing a user.
  ///
  /// Supabase messages are written for developers; a few of the common
  /// ones are rewritten here and the rest pass through rather than
  /// being swallowed into a generic "something went wrong".
  static String readableError(Object error) {
    // Supabase wraps a dropped connection in AuthRetryableFetchException -
    // an AuthException whose message is the raw ClientException text - so
    // the connection check has to run before the AuthException branch.
    // Behind it, "ClientException with SocketException: Failed host
    // lookup: ..." reached the login screen verbatim.
    if (_looksOffline(error.toString())) {
      return "No connection. Check your internet and try again.";
    }

    if (error is AuthException) {
      final message = error.message.toLowerCase();

      // A suspended account is banned from signing in (see
      // backend/moderation.js); the server's own words are just "User is
      // banned".
      if (message.contains("banned")) {
        return "This account is suspended. If you think that's a mistake, "
            "write to support@batasariapp.com.";
      }

      if (message.contains("invalid") && message.contains("token")) {
        return "That code is not right. Check it and try again.";
      }

      // Password sign-in: most accounts were made with a code and have no
      // password at all, so say so (Lokesh's list, item 6).
      if (message.contains("invalid login credentials")) {
        return "That email and password don't match. Most accounts don't "
            "have a password - get a sign-in code by email instead.";
      }

      if (message.contains("expired")) {
        return "That code has expired. Send a new one.";
      }

      if (message.contains("rate limit") ||
          message.contains("too many") ||
          message.contains("security purposes")) {
        return "Too many attempts. Wait a minute and try again.";
      }

      if (message.contains("invalid") && message.contains("email")) {
        return "That email address does not look right.";
      }

      if (message.contains("phone") &&
          (message.contains("unsupported") ||
              message.contains("provider") ||
              message.contains("not enabled"))) {
        return "Phone sign-in is not set up yet. Please use email.";
      }

      // The SMS service refused (a number it can't text yet, a carrier
      // block...). Its own wording is technical - Twilio error codes and
      // links - and says nothing a traveller can act on.
      if (message.contains("error sending") ||
          message.contains("sms_send_failed") ||
          message.contains("unverified")) {
        return "We couldn't text a code to this number right now. "
            "Please sign in with email instead.";
      }

      return error.message;
    }

    return "Something went wrong. Please try again.";
  }

  static bool _looksOffline(String text) {
    return text.contains("SocketException") ||
        text.contains("Failed host lookup") ||
        text.contains("ClientException") ||
        text.contains("Connection refused") ||
        text.contains("Connection timed out") ||
        text.contains("Network is unreachable");
  }
}
