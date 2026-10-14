import 'package:batasari/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

void main() {
  test("a wrong password says most accounts sign in with a code", () {
    final message = AuthService.readableError(
      const AuthException("Invalid login credentials"),
    );

    expect(message, contains("don't match"));
    expect(message, contains("Most accounts don't have a password"));
    expect(message, contains("code"));
  });

  test("a wrong code still reads as before", () {
    expect(
      AuthService.readableError(
        const AuthException("Token has expired or is invalid"),
      ),
      isNot(contains("password")),
    );
  });
}
