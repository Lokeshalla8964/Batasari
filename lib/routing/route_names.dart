/// Route names used only to tell the global support-chat bubble when to
/// hide itself. Not a general routing system - this app pushes screens
/// ad-hoc via `MaterialPageRoute` everywhere else.
///
/// Each starts with "/": on the website the name becomes the address,
/// and an address without one stopped the app in debug builds (found
/// checking every screen, 21 Oct 2026).
library;

const String kPaymentRouteName = "/payment";
const String kSupportChatRouteName = "/support-chat";

/// A squad or direct chat. The floating Dari bubble hides here too - it
/// would sit on top of the message box, which is the one thing on this
/// screen that must never be covered.
const String kSquadChatRouteName = "/squad-chat";
