import 'dart:ui';

import 'package:batasari/services/face_check/face_check_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // A portrait camera picture, 720 x 1280: the circle is its middle 720.
  const picture = Size(720, 1280);
  const centre = Offset(360, 640);

  Rect faceAt(Offset c, double width) =>
      Rect.fromCenter(center: c, width: width, height: width * 1.25);

  FaceFrame frame({Rect? face, int faces = 1, double? eyes = 0.95}) =>
      FaceFrame(
        image: picture,
        face: face ?? faceAt(centre, 400),
        faces: face == null && faces == 1 ? 1 : faces,
        eyesOpen: eyes,
      );

  late DateTime now;
  late FaceCheck check;

  setUp(() {
    now = DateTime(2026, 10, 8, 12);
    check = FaceCheck(clock: () => now);
  });

  FaceCheckStep at(int ms, FaceFrame f) {
    now = DateTime(2026, 10, 8, 12).add(Duration(milliseconds: ms));
    return check.add(f);
  }

  test("no face, or two, is red", () {
    expect(
      check.add(FaceFrame(image: picture, faces: 0)),
      FaceCheckStep.noFace,
    );
    expect(check.add(frame(faces: 2)), FaceCheckStep.manyFaces);
    expect(check.placed, isFalse);
  });

  test("too far, too close and off to one side say so", () {
    expect(
      check.add(frame(face: faceAt(centre, 180))),
      FaceCheckStep.moveCloser,
    );
    expect(check.add(frame(face: faceAt(centre, 680))), FaceCheckStep.moveBack);
    expect(
      check.add(frame(face: faceAt(centre.translate(200, 0), 400))),
      FaceCheckStep.centre,
    );
    expect(check.placed, isFalse);
  });

  test("in the circle turns green, then asks for a blink", () {
    expect(at(0, frame()), FaceCheckStep.holdStill);
    expect(check.placed, isTrue);
    expect(at(300, frame()), FaceCheckStep.holdStill);
    expect(at(700, frame()), FaceCheckStep.blink);
    expect(check.placed, isTrue);
  });

  test("open, shut, open again: done", () {
    at(0, frame());
    expect(at(700, frame(eyes: 0.95)), FaceCheckStep.blink);
    expect(at(800, frame(eyes: 0.1)), FaceCheckStep.blink);
    expect(at(900, frame(eyes: 0.9)), FaceCheckStep.done);
    // Done stays done.
    expect(at(1000, frame(face: faceAt(centre, 100))), FaceCheckStep.done);
  });

  test("a softer detector's blink still counts", () {
    // The web detector reads open eyes as about 0.8 and shut as 0.4.
    at(0, frame(eyes: 0.8));
    expect(at(700, frame(eyes: 0.8)), FaceCheckStep.blink);
    expect(at(800, frame(eyes: 0.4)), FaceCheckStep.blink);
    expect(at(900, frame(eyes: 0.78)), FaceCheckStep.done);
  });

  test("eyes that never open first can't fake a blink", () {
    at(0, frame(eyes: 0.1));
    expect(at(700, frame(eyes: 0.1)), FaceCheckStep.blink);
    expect(at(800, frame(eyes: 0.2)), FaceCheckStep.blink);
    expect(at(900, frame(eyes: 0.1)), FaceCheckStep.blink);
  });

  test("a half-closed squint is not a blink", () {
    at(0, frame());
    at(700, frame(eyes: 0.95));
    expect(at(800, frame(eyes: 0.7)), FaceCheckStep.blink);
    expect(at(900, frame(eyes: 0.95)), FaceCheckStep.blink);
  });

  test("a nod during the blink is let go; leaving the circle starts over", () {
    at(0, frame());
    at(700, frame(eyes: 0.95));
    at(800, frame(eyes: 0.1));
    // A moment off-centre while blinking...
    expect(
      at(900, frame(face: faceAt(centre.translate(200, 0), 400))),
      FaceCheckStep.blink,
    );
    // ...then back and open: done.
    expect(at(1000, frame(eyes: 0.95)), FaceCheckStep.done);

    // Out for longer: back to red, and the blink starts again.
    final again = FaceCheck(clock: () => now);
    now = DateTime(2026, 10, 8, 13);
    again.add(frame());
    now = now.add(const Duration(milliseconds: 700));
    again.add(frame(eyes: 0.95));
    now = now.add(const Duration(milliseconds: 100));
    again.add(frame(eyes: 0.1));
    now = now.add(const Duration(milliseconds: 100));
    again.add(frame(face: faceAt(centre, 100)));
    now = now.add(const Duration(milliseconds: 600));
    expect(
      again.add(frame(face: faceAt(centre, 100))),
      FaceCheckStep.moveCloser,
    );
    now = now.add(const Duration(milliseconds: 100));
    expect(again.add(frame(eyes: 0.95)), FaceCheckStep.holdStill);
  });

  test("no blink for a while: the photo can be taken anyway", () {
    at(0, frame());
    at(700, frame());
    expect(check.blinkSlow, isFalse);
    at(700 + 12000, frame());
    expect(check.blinkSlow, isTrue);
  });

  test("a landscape webcam uses its middle square too", () {
    const webcam = Size(1280, 720);
    final c = FaceCheck(clock: () => now);
    final f = FaceFrame(
      image: webcam,
      face: Rect.fromCenter(
        center: const Offset(640, 360),
        width: 380,
        height: 470,
      ),
      faces: 1,
      eyesOpen: 0.9,
    );
    expect(c.add(f), FaceCheckStep.holdStill);
  });

  test("restart goes back to the beginning", () {
    at(0, frame());
    at(700, frame(eyes: 0.95));
    at(800, frame(eyes: 0.1));
    expect(at(900, frame(eyes: 0.95)), FaceCheckStep.done);
    check.restart();
    expect(check.step, FaceCheckStep.starting);
    expect(at(1000, frame()), FaceCheckStep.holdStill);
  });

  group("the side photo: a turn, and a real head", () {
    late TurnCheck turnCheck;

    FaceFrame turned(double turn, {double? depth, int faces = 1}) => FaceFrame(
      image: picture,
      face: faces == 0 ? null : faceAt(centre, 380),
      faces: faces,
      eyesOpen: 0.9,
      turn: turn,
      // A real head: the nose moves out about 0.1 at 20 degrees.
      depth: depth ?? turn / 200,
    );

    TurnStep turnAt(int ms, FaceFrame f) {
      now = DateTime(2026, 10, 8, 12).add(Duration(milliseconds: ms));
      return turnCheck.add(f);
    }

    setUp(() {
      turnCheck = TurnCheck(TurnDirection.left, clock: () => now);
    });

    test("turning the way asked, and staying, takes the photo", () {
      expect(turnAt(0, turned(2)), TurnStep.turn);
      expect(turnAt(100, turned(12)), TurnStep.turn);
      expect(turnAt(200, turned(22)), TurnStep.hold);
      expect(turnCheck.placed, isTrue);
      expect(turnAt(550, turned(24)), TurnStep.done);
      expect(turnCheck.turned, isTrue);
      expect(turnCheck.depthOk, isTrue);
    });

    test("the other way says so, and doesn't count", () {
      expect(turnAt(0, turned(-25)), TurnStep.wrongWay);
      expect(turnAt(400, turned(-25)), TurnStep.wrongWay);
      expect(turnCheck.turned, isFalse);
    });

    test("asked to turn right, right is the way", () {
      turnCheck = TurnCheck(TurnDirection.right, clock: () => now);
      expect(turnAt(0, turned(-22)), TurnStep.hold);
      expect(turnAt(400, turned(-22)), TurnStep.done);
    });

    test("a turned photo or screen stays flat: the check stops", () {
      for (var i = 0; i < TurnCheck.flatFrames - 1; i++) {
        expect(turnAt(i * 120, turned(22, depth: 0.0)), TurnStep.hold);
      }
      expect(turnAt(1000, turned(22, depth: 0.01)), TurnStep.flat);
      expect(turnCheck.depthOk, isFalse);
      // Flat stays flat.
      expect(turnAt(1200, turned(22)), TurnStep.flat);
    });

    test("one noisy flat frame isn't enough to call a real face fake", () {
      expect(turnAt(0, turned(22, depth: 0.0)), TurnStep.hold);
      expect(turnAt(120, turned(22, depth: 0.11)), TurnStep.hold);
      expect(turnAt(420, turned(23)), TurnStep.done);
      expect(turnCheck.depthOk, isTrue);
    });

    test("a detector that can't tell the depth still takes the photo", () {
      FaceFrame noDepth(double t) => FaceFrame(
        image: picture,
        face: faceAt(centre, 380),
        faces: 1,
        turn: t,
      );
      turnAt(0, noDepth(22));
      expect(turnAt(400, noDepth(22)), TurnStep.done);
      expect(turnCheck.depthOk, isNull);
    });

    test("losing the face, or a second face, waits", () {
      expect(turnAt(0, turned(22, faces: 0)), TurnStep.noFace);
      expect(turnAt(100, turned(22, faces: 2)), TurnStep.manyFaces);
      expect(turnAt(200, turned(22)), TurnStep.hold);
    });

    test("no turn for a while: the photo can be taken anyway", () {
      turnAt(0, turned(1));
      expect(turnCheck.slow, isFalse);
      turnAt(12500, turned(1));
      expect(turnCheck.slow, isTrue);
    });
  });
}
