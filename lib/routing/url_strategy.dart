/// Picks the right implementation for the platform being compiled.
///
/// package:flutter_web_plugins only exists in a web build; importing
/// it unconditionally breaks the Android and iOS builds, so the stub
/// stands in for them and does nothing.
library;

export 'url_strategy_stub.dart'
    if (dart.library.js_interop) 'url_strategy_web.dart';
