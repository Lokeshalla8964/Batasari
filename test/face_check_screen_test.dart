import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:batasari/screens/profile/face_check_screen.dart';
import 'package:batasari/services/face_check/face_camera.dart';
import 'package:batasari/services/face_check/face_check_logic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 1 x 1 PNG, so the photos show.
final _pixel = Uint8List.fromList(const [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
]);

class _FakeCamera implements FaceCamera {
  final controller = StreamController<FaceFrame>.broadcast();
  int captures = 0;
  int resumes = 0;

  @override
  Stream<FaceFrame> get frames => controller.stream;

  @override
  Widget preview() => const ColoredBox(color: Color(0xFF333333));

  @override
  Future<Uint8List> capture() async {
    captures++;
    return _pixel;
  }

  @override
  Future<void> resume() async => resumes++;

  @override
  Future<void> close() async => controller.close();
}

/// Always turn left.
class _Left implements math.Random {
  @override
  bool nextBool() => true;
  @override
  double nextDouble() => 0;
  @override
  int nextInt(int max) => 0;
}

void main() {
  const picture = Size(720, 1280);
  final face = Rect.fromCenter(
    center: const Offset(360, 640),
    width: 400,
    height: 500,
  );

  FaceFrame look({double eyes = 0.95, double? turn, double? depth}) =>
      FaceFrame(
        image: picture,
        face: face,
        faces: 1,
        eyesOpen: eyes,
        turn: turn,
        depth: depth,
      );

  late DateTime now;
  late _FakeCamera camera;
  FaceCheckResult? result;
  late List<String> reports;

  Future<void> open(WidgetTester t, {DateTime? waitAfter}) async {
    now = DateTime(2026, 10, 14, 12);
    camera = _FakeCamera();
    result = null;
    reports = [];

    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.push<FaceCheckResult>(
                context,
                MaterialPageRoute(
                  builder: (_) => FaceCheckScreen(
                    openCamera: () async => camera,
                    clock: () => now,
                    random: _Left(),
                    reportNotReal: (reason) async {
                      reports.add(reason);
                      return waitAfter;
                    },
                  ),
                ),
              );
            },
            child: const Text("open"),
          ),
        ),
      ),
    );
    await t.tap(find.text("open"));
    await t.pumpAndSettle();
  }

  Future<void> send(WidgetTester t, int ms, FaceFrame frame) async {
    now = DateTime(2026, 10, 14, 12).add(Duration(milliseconds: ms));
    camera.controller.add(frame);
    await t.pump();
    await t.pump();
  }

  Future<void> blink(WidgetTester t) async {
    await send(t, 0, look());
    await send(t, 700, look());
    await send(t, 800, look(eyes: 0.1));
    await send(t, 900, look(eyes: 0.92));
  }

  testWidgets("a blink takes the front photo, a turn the side photo", (
    t,
  ) async {
    await open(t);
    expect(find.text("Put your face in the circle"), findsNothing);

    await blink(t);
    expect(camera.captures, 1);
    expect(camera.resumes, 1);
    expect(find.text("Now turn your head to your left"), findsOneWidget);
    // The arrow beside the words (the app bar has its own back arrow).
    final titleRow = find
        .ancestor(
          of: find.text("Now turn your head to your left"),
          matching: find.byType(Row),
        )
        .first;
    expect(
      find.descendant(of: titleRow, matching: find.byIcon(Icons.arrow_back)),
      findsOneWidget,
    );

    // The wrong way first, then the way asked.
    await send(t, 1000, look(turn: -24, depth: -0.12));
    expect(find.text("The other way"), findsOneWidget);
    await send(t, 1100, look(turn: 22, depth: 0.11));
    expect(find.text("Hold it there…"), findsOneWidget);
    await send(t, 1500, look(turn: 23, depth: 0.12));

    expect(camera.captures, 2);
    expect(find.text("Your photos"), findsOneWidget);
    expect(find.text("Front"), findsOneWidget);
    expect(find.text("Side"), findsOneWidget);

    await t.tap(find.text("Upload"));
    await t.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.side, isNotNull);
    expect(result!.checks, {
      "blink": true,
      "asked": "left",
      "turn": "left",
      "depth": true,
    });
    expect(reports, isEmpty);
  });

  testWidgets("a flat face when turning: not a real face, counted", (t) async {
    await open(t);
    await blink(t);

    for (var i = 0; i < TurnCheck.flatFrames; i++) {
      await send(t, 1000 + i * 120, look(turn: 22, depth: 0.0));
    }
    await t.pump();

    expect(find.text("We can't see a real face"), findsOneWidget);
    expect(find.text("Try again"), findsOneWidget);
    expect(reports, ["looked flat when turning"]);

    // Try again starts from the front photo.
    await t.tap(find.text("Try again"));
    await t.pump();
    expect(find.text("Now turn your head to your left"), findsNothing);
  });

  testWidgets("the third time in a day: wait until tomorrow", (t) async {
    await open(t, waitAfter: DateTime.now().add(const Duration(hours: 24)));
    await blink(t);

    for (var i = 0; i < TurnCheck.flatFrames; i++) {
      await send(t, 1000 + i * 120, look(turn: 22, depth: 0.0));
    }
    await t.pump();

    expect(find.text("Please try again later"), findsOneWidget);
    expect(find.text("Close"), findsOneWidget);
    expect(find.text("Try again"), findsNothing);
  });
}
