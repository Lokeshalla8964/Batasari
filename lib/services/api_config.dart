import 'package:flutter/foundation.dart'
    show kIsWeb, kDebugMode, defaultTargetPlatform, TargetPlatform;

class ApiConfig {
  // ============================================================
  // BACKEND URL
  // ============================================================

  /// Host of the machine running the Node backend.
  ///
  /// Override without editing this file:
  ///   flutter run --dart-define=API_HOST=192.168.1.5
  ///
  /// This matters because a PHYSICAL phone cannot reach the laptop
  /// on "localhost" or on "10.0.2.2" - the latter is an alias that
  /// only exists inside the Android emulator. A real device has to
  /// use the laptop's address on the shared network.
  static const String _hostOverride = String.fromEnvironment("API_HOST");

  static const int port = 3000;

  /// The real, always-on backend (Vercel). This is what a released
  /// APK talks to - no laptop, no USB tunnel, no same-Wi-Fi
  /// requirement. Update this if the deployment is ever recreated
  /// under a different URL.
  static const String _productionUrl = "https://backend-nine-eta-47.vercel.app";

  static String get baseUrl {
    // An explicit override always wins - this is how local backend
    // development still works: pass the laptop's address (or
    // "localhost" over adb reverse) at build/run time.
    //   flutter run --dart-define=API_HOST=192.168.1.5
    if (_hostOverride.isNotEmpty) {
      return "http://$_hostOverride:$port";
    }

    // A web build that is actually deployed must talk to the real
    // backend - "localhost" would resolve to the visitor's own
    // machine, where nothing is listening. Only a debug web build
    // (flutter run -d chrome) is developer-local.
    if (kIsWeb) {
      return kDebugMode ? "http://localhost:$port" : _productionUrl;
    }

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return _productionUrl;
    }

    return "http://localhost:$port";
  }

  /// Shown in error messages so the cause is obvious on a phone.
  static String get describeTarget => baseUrl;
}
