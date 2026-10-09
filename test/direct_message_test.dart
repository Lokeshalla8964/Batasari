import 'package:batasari/services/connect_service.dart';
import 'package:batasari/services/verified_gate.dart';
import 'package:batasari/widgets/direct_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const ravi = "7009febd-0000-4000-8000-000000000000";

/// What the database says to a new chat with someone you aren't
/// connected with (open_direct_squad, supabase/v9).
const notConnected = PostgrestException(
  message: "Connect first: once they accept, you can message each other.",
  code: "42501",
  hint: "connect_first",
);

void main() {
  late List<String> calls;
  late List<String> opened;

  /// How you're connected to Ravi, as my_connections says.
  late String? link;

  ConnectState? result;

  setUp(() {
    calls = [];
    opened = [];
    link = null;
    result = null;
    debugSignedIn = true;
    VerifiedGate.debugUserId = () => "me";
    VerifiedGate.debugSet(const VerifiedStatus(VerifiedStep.verified));
    ConnectService.debugRpc = (fn, params) async {
      calls.add(
        "$fn ${params.entries.map((e) => "${e.key}=${e.value}").join(" ")}"
            .trim(),
      );
      switch (fn) {
        case "my_connections":
          return [
            if (link != null)
              {"id": ravi, "full_name": "Ravi Teja", "connection": link},
          ];
        case "connect_request":
          return "sent";
        case "connect_respond":
          return params["p_accept"] == true ? "connected" : "none";
        default:
          return null;
      }
    };
  });

  tearDown(() {
    debugSignedIn = null;
    debugOpenChat = null;
    ConnectService.debugRpc = null;
    VerifiedGate.debugSet(null);
    VerifiedGate.debugUserId = null;
  });

  Widget app() => MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            result = await openDirectMessage(
              context,
              userId: ravi,
              name: "Ravi Teja",
            );
          },
          child: const Text("Message"),
        ),
      ),
    ),
  );

  testWidgets("not connected: a connect request, never a Premium wall", (
    t,
  ) async {
    debugOpenChat = (id) async {
      opened.add(id);
      throw notConnected;
    };

    await t.pumpWidget(app());
    await t.tap(find.text("Message"));
    await t.pumpAndSettle();

    expect(find.text("Connect with Ravi first"), findsOneWidget);
    expect(find.textContaining("Premium"), findsNothing);

    await t.tap(find.text("Send connect request"));
    await t.pumpAndSettle();

    expect(calls, contains("connect_request p_other=$ravi"));
    expect(find.text("Request sent. Ravi can accept or decline."), findsOneWidget);
    expect(result, ConnectState.sent);
    // Only the first try: no chat until Ravi accepts.
    expect(opened, [ravi]);
  });

  testWidgets("they asked you: Accept and message, then the chat opens", (
    t,
  ) async {
    link = "received";
    debugOpenChat = (id) async {
      opened.add(id);
      if (opened.length == 1) throw notConnected;
      return null;
    };

    await t.pumpWidget(app());
    await t.tap(find.text("Message"));
    await t.pumpAndSettle();

    expect(find.text("Ravi wants to connect"), findsOneWidget);

    await t.tap(find.text("Accept and message"));
    await t.pumpAndSettle();

    expect(calls, contains("connect_respond p_other=$ravi p_accept=true"));
    expect(result, ConnectState.connected);
    // Accepted, so the chat is asked for again straight away.
    expect(opened, [ravi, ravi]);
  });

  testWidgets("asked already: waiting for them, nothing to send twice", (
    t,
  ) async {
    link = "sent";
    debugOpenChat = (id) async => throw notConnected;

    await t.pumpWidget(app());
    await t.tap(find.text("Message"));
    await t.pumpAndSettle();

    expect(find.text("Waiting for Ravi"), findsOneWidget);
    expect(find.text("Send connect request"), findsNothing);

    await t.tap(find.text("OK"));
    await t.pumpAndSettle();

    expect(calls.where((c) => c.startsWith("connect_request")), isEmpty);
    expect(result, isNull);
  });

  testWidgets("a chat that can't be found is said plainly, no sheet", (
    t,
  ) async {
    debugOpenChat = (id) async {
      opened.add(id);
      return null;
    };

    await t.pumpWidget(app());
    await t.tap(find.text("Message"));
    await t.pumpAndSettle();

    expect(find.text("Connect with Ravi first"), findsNothing);
    expect(find.text("Could not open a conversation."), findsOneWidget);
    expect(calls.where((c) => c.startsWith("my_connections")), isEmpty);
  });
}
