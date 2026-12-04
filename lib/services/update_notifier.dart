import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:workmanager/workmanager.dart';

import 'notification_router.dart';
import 'supabase_config.dart';

const String _taskName = "batasari-updates";

/// Runs in the background, roughly every 15 minutes, on a fresh isolate
/// with nothing initialised - so it starts Supabase itself (the saved
/// session is restored from storage) and asks what's new.
@pragma('vm:entry-point')
void updatesCallbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
      );
    } catch (_) {
      // Already initialised - the task ran in the app's own process.
    }

    if (task == UpdateNotifier.verifyReminderTask) {
      await UpdateNotifier.remindToVerify();
    } else {
      await UpdateNotifier.checkNow();
    }
    return true;
  });
}

/// Phone notifications for what matters, without Firebase: someone asked
/// to join your trip, your request was accepted or declined, new squad
/// messages.
///
/// The app asks the server "what's new since I last looked?"
/// (my_updates()) when it opens, every minute while it is open, and
/// about every 15 minutes in the background - the shortest interval
/// Android allows for this. Instant delivery while the app is closed
/// would need Firebase Cloud Messaging; this needs no account or setup.
///
/// Each update is shown once. The first check after installing only
/// sets the starting point, so nobody is flooded with old news.
///
/// Tapping one opens exactly what it's about (NotificationRouter). And
/// at most once a week, unless Fun reminders is off in Settings, a light
/// note about trips leaving near you (my_nudge(), supabase v11) - only
/// between 10 am and 8 pm.
class UpdateNotifier {
  const UpdateNotifier._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _ready = false;
  static bool _workReady = false;
  static Timer? _timer;

  /// Told when a verification update comes in, so the app can drop its
  /// Verified-tick reminders straight away (VerifiedGate sets this).
  static VoidCallback? onVerificationNews;

  static const String _sinceKey = "batasari.updates.since";
  static const String _seenKey = "batasari.updates.seen";

  static const AndroidNotificationDetails _android = AndroidNotificationDetails(
    "trip_updates",
    "Trip updates",
    channelDescription: "Join requests, accepted trips and new squad messages",
    importance: Importance.high,
    priority: Priority.high,
  );

  /// Its own channel, so it can also be turned off in Android's settings.
  static const AndroidNotificationDetails _funAndroid =
      AndroidNotificationDetails(
        "fun_reminders",
        "Fun reminders",
        channelDescription:
            "A light note, at most once a week, when it fits - weekend plans, salary day",
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

  /// Rider help (RiderHelpService, PushService): its own channel, so a
  /// rider near you being stuck always rings, and it can be turned off
  /// on its own in Android's settings. Firebase's pushes use it too.
  static const String riderHelpChannel = "rider_help";

  static const AndroidNotificationChannel _riderHelpChannel =
      AndroidNotificationChannel(
        riderHelpChannel,
        "Rider help",
        description:
            "A rider near you is stuck, someone is coming to help you, "
            "and your messages with them",
        importance: Importance.max,
      );

  static const AndroidNotificationDetails _riderHelpAndroid =
      AndroidNotificationDetails(
        riderHelpChannel,
        "Rider help",
        channelDescription:
            "A rider near you is stuck, someone is coming to help you, "
            "and your messages with them",
        importance: Importance.max,
        priority: Priority.high,
      );

  /// An update to one already on the phone - "help is on the way" - no
  /// sound.
  static const AndroidNotificationDetails _riderHelpQuietAndroid =
      AndroidNotificationDetails(
        riderHelpChannel,
        "Rider help",
        channelDescription:
            "A rider near you is stuck, someone is coming to help you, "
            "and your messages with them",
        importance: Importance.max,
        priority: Priority.low,
        silent: true,
      );

  /// Makes the rider help channel, before any push arrives for it.
  static Future<void> makeRiderHelpChannel() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await _init();
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_riderHelpChannel);
    } catch (e) {
      debugPrint("UpdateNotifier.makeRiderHelpChannel: $e");
    }
  }

  /// A rider help notification. [id] is the request's: a newer one for
  /// the same request replaces the older.
  static Future<void> showRiderHelp({
    required int id,
    required String title,
    String? body,
    required String payload,
    bool quiet = false,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await _init();
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: quiet ? _riderHelpQuietAndroid : _riderHelpAndroid,
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint("UpdateNotifier.showRiderHelp: $e");
    }
  }

  /// Settings > Notifications > Fun reminders. On unless turned off.
  static const String funRemindersKey = "batasari.fun_reminders";

  static const String _nudgeAskedKey = "batasari.nudge.asked";

  static Future<void> _init() async {
    if (_ready) return;

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings("@mipmap/ic_launcher"),
      ),
      // A tap while the app is open or in the background.
      onDidReceiveNotificationResponse: _tapped,
    );

    _ready = true;
  }

  static void _tapped(NotificationResponse response) {
    NotificationRouter.open(response.payload);
  }

  static bool _launchHandled = false;

  /// When a tap on a notification started the app: opens what it was
  /// about, once. HomeScreen calls this when it's ready.
  static Future<void> openLaunchTap() async {
    if (_launchHandled) return;
    _launchHandled = true;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await _init();
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        await NotificationRouter.open(launch!.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint("UpdateNotifier.openLaunchTap: $e");
    }
  }

  /// Call once the person is signed in (HomeScreen does). Asks for
  /// notification permission on Android 13+, schedules the background
  /// check and starts the in-app one.
  static Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await _init();

      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();

      await _ensureWork();
      await Workmanager().registerPeriodicTask(
        _taskName,
        _taskName,
        frequency: const Duration(minutes: 15),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );

      _timer?.cancel();
      _timer = Timer.periodic(const Duration(minutes: 1), (_) => checkNow());

      await checkNow();
    } catch (e) {
      debugPrint("UpdateNotifier.start: $e");
    }
  }

  /// On sign-out: stop checking, and forget where we were.
  static Future<void> stop() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _timer?.cancel();
    _timer = null;

    try {
      await Workmanager().cancelByUniqueName(_taskName);
      await Workmanager().cancelByUniqueName(verifyReminderTask);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_sinceKey);
      await prefs.remove(_seenKey);
    } catch (e) {
      debugPrint("UpdateNotifier.stop: $e");
    }
  }

  static Future<void> _ensureWork() async {
    if (_workReady) return;
    await Workmanager().initialize(updatesCallbackDispatcher);
    _workReady = true;
  }

  // ---------------------------------------------- Verified-tick reminder

  static const String verifyReminderTask = "batasari-verify-reminder";

  static String _verifyReminderKey(String userId) =>
      "batasari.verify_reminder.$userId";

  /// One reminder, 24 hours after sign-up, for someone still without
  /// the Verified tick. Set up once per account on this phone and never
  /// again; cancelled as soon as the tick arrives. An account older than
  /// a day gets it 24 hours from now instead, so it still gets its one.
  static Future<void> scheduleVerifyReminder({
    required String userId,
    DateTime? signedUpAt,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _verifyReminderKey(userId);

      if (prefs.containsKey(key)) return;

      await _ensureWork();
      await Workmanager().registerOneOffTask(
        verifyReminderTask,
        verifyReminderTask,
        initialDelay: verifyReminderDelay(signedUpAt, DateTime.now()),
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.keep,
      );

      await prefs.setString(key, "scheduled");
    } catch (e) {
      debugPrint("UpdateNotifier.scheduleVerifyReminder: $e");
    }
  }

  /// How long until the reminder: 24 hours after sign-up, or 24 hours
  /// from [now] for an account that is already older than a day.
  @visibleForTesting
  static Duration verifyReminderDelay(DateTime? signedUpAt, DateTime now) {
    final due = (signedUpAt ?? now).add(const Duration(hours: 24));

    return due.isAfter(now) ? due.difference(now) : const Duration(hours: 24);
  }

  static Future<void> cancelVerifyReminder() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    try {
      await Workmanager().cancelByUniqueName(verifyReminderTask);
    } catch (e) {
      debugPrint("UpdateNotifier.cancelVerifyReminder: $e");
    }
  }

  /// When the reminder is due (in the background): shown only if the
  /// person still has no tick.
  static Future<void> remindToVerify() async {
    try {
      final client = Supabase.instance.client;
      final me = client.auth.currentUser?.id;

      if (me == null) return;

      final row = await client
          .from("profiles")
          .select("is_verified")
          .eq("id", me)
          .maybeSingle();

      if (row == null || row["is_verified"] == true) return;

      await _init();

      await _plugin.show(
        id: "verify-reminder".hashCode & 0x7fffffff,
        title: "Get the Verified tick to connect",
        body:
            "Only verified travellers can join trips, post trips and chat. "
            "It takes a minute.",
        notificationDetails: const NotificationDetails(android: _android),
        payload: jsonEncode({"kind": "verify_reminder"}),
      );
    } catch (e) {
      debugPrint("UpdateNotifier.remindToVerify: $e");
    }
  }

  static bool _checking = false;

  /// Asks what's new and shows a notification for each new update.
  static Future<void> checkNow() async {
    if (_checking) return;
    _checking = true;

    try {
      final client = Supabase.instance.client;

      if (client.auth.currentUser == null) return;

      await _init();

      final prefs = await SharedPreferences.getInstance();
      final since = prefs.getString(_sinceKey);

      final data = await client.rpc(
        "my_updates",
        params: {
          // First run: ask for nothing, just learn the server's clock.
          "p_since": since ?? DateTime.now().toUtc().toIso8601String(),
        },
      );

      if (data is! Map) return;

      final serverNow = data["now"]?.toString();
      final events = (data["events"] as List? ?? const []).whereType<Map>();
      final seen = prefs.getStringList(_seenKey) ?? <String>[];

      if (events.any((e) => e["kind"] == "verification")) {
        onVerificationNews?.call();
      }

      if (since != null) {
        for (final e in events) {
          final id = e["id"]?.toString() ?? "";
          if (id.isEmpty || seen.contains(id)) continue;

          await _plugin.show(
            id: id.hashCode & 0x7fffffff,
            title: e["title"]?.toString() ?? "Batasari",
            body: e["body"]?.toString(),
            notificationDetails: const NotificationDetails(android: _android),
            payload: NotificationRouter.payloadFor(e),
          );

          seen.add(id);
        }
      }

      if (serverNow != null) await prefs.setString(_sinceKey, serverNow);

      // Keep the memory of what was shown small.
      final trimmed = seen.length > 200
          ? seen.sublist(seen.length - 200)
          : seen;
      await prefs.setStringList(_seenKey, trimmed);

      if (since != null) await _maybeNudge(client, prefs);
    } catch (e) {
      debugPrint("UpdateNotifier.checkNow: $e");
    } finally {
      _checking = false;
    }
  }

  /// The weekly fun note. The server decides whether one is due (once a
  /// week, 10 am - 8 pm, a line this person hasn't had); the app only
  /// asks every few hours, and not at all with Fun reminders off.
  static Future<void> _maybeNudge(
    SupabaseClient client,
    SharedPreferences prefs,
  ) async {
    if (prefs.getBool(funRemindersKey) == false) return;

    final asked = DateTime.tryParse(prefs.getString(_nudgeAskedKey) ?? "");
    if (asked != null &&
        DateTime.now().difference(asked) < const Duration(hours: 4)) {
      return;
    }
    await prefs.setString(_nudgeAskedKey, DateTime.now().toIso8601String());

    final nudge = await client.rpc("my_nudge");
    if (nudge is! Map) return;

    await _plugin.show(
      id: (nudge["id"]?.toString() ?? "nudge").hashCode & 0x7fffffff,
      title: nudge["title"]?.toString() ?? "Batasari",
      body: nudge["body"]?.toString(),
      notificationDetails: const NotificationDetails(android: _funAndroid),
      payload: NotificationRouter.payloadFor(nudge),
    );
  }
}
