import 'package:flutter/material.dart';

/// Shared with `main.dart`'s `MaterialApp` so the global support-chat
/// bubble can push a screen without needing a `BuildContext` of its own -
/// it lives in the `MaterialApp.builder`, above the Navigator, not inside
/// any particular screen's widget tree.
final GlobalKey<NavigatorState> appNavigatorKey =
    GlobalKey<NavigatorState>();
