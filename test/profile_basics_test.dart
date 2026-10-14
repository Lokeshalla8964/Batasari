import 'package:batasari/models/profile_basics.dart';
import 'package:batasari/services/auth_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group("Gender", () {
    test("labels read the way profile cards show them", () {
      expect(Gender.label("woman"), "Female");
      expect(Gender.label("man"), "Male");
      expect(Gender.label("unspecified"), "Prefer not to say");
      expect(Gender.label(null), isNull);
      expect(Gender.label("other"), isNull);
    });

    test("the chosen gender wins, then the one staff confirmed", () {
      expect(
        Gender.of({"gender": "unspecified", "verified_gender": "man"}),
        "unspecified",
      );
      expect(Gender.of({"gender": null, "verified_gender": "woman"}), "woman");
      expect(Gender.of({"gender": "", "verified_gender": null}), isNull);
      expect(Gender.of(null), isNull);
    });
  });

  group("Languages", () {
    test("parse tidies what Edit Profile may have saved", () {
      expect(Languages.parse("telugu,  Hindi ,, english"), [
        "Telugu",
        "Hindi",
        "English",
      ]);
      expect(Languages.parse("Telugu, TELUGU, Tulu"), ["Telugu", "Tulu"]);
      expect(Languages.parse(null), isEmpty);
      expect(Languages.parse(" , "), isEmpty);
    });

    test("join writes the same text Edit Profile shows", () {
      expect(Languages.join(["Telugu", "English"]), "Telugu, English");
      expect(Languages.join(["hindi", "Hindi"]), "Hindi");
    });
  });

  group("needsDetails", () {
    final complete = {
      "full_name": "Sahithi",
      "date_of_birth": "1999-04-02",
      "gender": "woman",
      "languages": "Telugu, English",
    };

    test("a complete profile is done", () {
      expect(AuthService.needsDetails(complete), isFalse);
    });

    test(
      "a profile made before gender and languages were asked is asked once",
      () {
        expect(AuthService.needsDetails({...complete, "gender": null}), isTrue);
        expect(
          AuthService.needsDetails({...complete, "languages": " "}),
          isTrue,
        );
      },
    );

    test("a gender confirmed with the Verified tick counts", () {
      expect(
        AuthService.needsDetails({
          ...complete,
          "gender": null,
          "verified_gender": "man",
        }),
        isFalse,
      );
    });

    test("name and date of birth are still required", () {
      expect(AuthService.needsDetails({...complete, "full_name": " "}), isTrue);
      expect(
        AuthService.needsDetails({...complete, "date_of_birth": null}),
        isTrue,
      );
      expect(AuthService.needsDetails(null), isTrue);
    });
  });
}
