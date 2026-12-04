import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'notification_router.dart';
import 'rider_help_service.dart';
import 'update_notifier.dart';

/// Push notifications through Firebase - for rider help (4 Dec 2026).
///
/// Set up by android/app/src/main/res/values/firebase.xml, made from the
/// Firebase project's google-services.json (public ids, not secrets).
/// Without it Firebase doesn't start, [active] stays false, and the app
/// works as before: rider alerts come in with a ride's positions instead,
/// within about a minute.
///
/// The phone's push token is kept for the signed-in person
/// (save_push_token) and forgotten on sign-out. A push that arrives with
/// the app open is shown here - Android leaves those to the app - and a
/// tap on one opens what it's about.
///
/// The token comes from getToken(): firebase_messaging 17 marks it
/// deprecated for its new installation-id registration, but it is still
/// the token FCM's send API (backend/push.js, message.token) takes.
/// Moving to register()/onRegistered waits until sending by installation
/// id is checked end to end.
class PushService {
  PushService._();

  /// This phone gets pushes: Firebase started and its token is saved.
  static bool active = false;

  static String? _token;
  static bool _listening = false;

  /// Updates to one already on the phone, with no sound.
  static const Set<String> _quietKinds = {"taken", "closed"};

  /// Signed in (HomeScreen calls this).
  static Future<void> start() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    // Firebase's pushes use it, so it must be there before one arrives.
    await UpdateNotifier.makeRiderHelpChannel();

    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (e) {
      debugPrint("PushService: Firebase isn't set up - $e");
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;

      if (!_listening) {
        _listening = true;
        // ignore: deprecated_member_use
        messaging.onTokenRefresh.listen(_save);
        FirebaseMessaging.onMessage.listen(_whileOpen);
        FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));
      }

      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await _save(token);
    } catch (e) {
      debugPrint("PushService.start: $e");
    }
  }

  static Future<void> _save(String token) async {
    _token = token;

    try {
      await Supabase.instance.client.rpc(
        "save_push_token",
        params: {"p_token": token, "p_platform": "android"},
      );
      active = true;
    } catch (e) {
      // Not saved: alerts keep coming with the ride's positions.
      active = false;
      debugPrint("PushService.save: $e");
    }
  }

  /// A push with the app open: shown the same as any other, and open
  /// screens look again.
  static Future<void> _whileOpen(RemoteMessage message) async {
    final data = message.data;
    if (data["type"] != "rider_help") return;

    RiderHelpService.changed.value++;
    unawaited(RiderHelpService.refresh());

    final request = data["request"]?.toString() ?? "";

    await UpdateNotifier.showRiderHelp(
      id: request.hashCode & 0x7fffffff,
      title: message.notification?.title ?? "Rider help",
      body: message.notification?.body,
      quiet: _quietKinds.contains(data["kind"]),
      payload: RiderHelpService.payloadFor(
        request: request,
        role: data["role"]?.toString(),
      ),
    );
  }

  static Future<void> _open(Map<String, dynamic> data) async {
    if (data["type"] != "rider_help") return;

    await NotificationRouter.openData({
      "kind": "rider_help",
      "request_id": data["request"]?.toString() ?? "",
      "role": data["role"]?.toString() ?? "helper",
    });
  }

  static bool _launchHandled = false;

  /// When a tap on a push started the app: opens what it was about,
  /// once. HomeScreen calls this when it's ready.
  static Future<void> openLaunchTap() async {
    if (_launchHandled) return;
    _launchHandled = true;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (Firebase.apps.isEmpty) return;

    try {
      final launch = await FirebaseMessaging.instance.getInitialMessage();
      if (launch != null) await _open(launch.data);
    } catch (e) {
      debugPrint("PushService.openLaunchTap: $e");
    }
  }

  /// Signing out: this phone stops getting this account's pushes.
  static Future<void> stop() async {
    final token = _token;
    active = false;
    _token = null;

    if (token == null) return;

    try {
      await Supabase.instance.client.rpc(
        "forget_push_token",
        params: {"p_token": token},
      );
    } catch (e) {
      debugPrint("PushService.stop: $e");
    }

    try {
      // A new token for whoever signs in next.
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {
      // Gone anyway once the database forgets it.
    }
  }
}
