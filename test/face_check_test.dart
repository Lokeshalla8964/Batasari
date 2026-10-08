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
}
