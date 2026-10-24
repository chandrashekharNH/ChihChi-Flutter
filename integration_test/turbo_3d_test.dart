import 'dart:io';
import 'dart:ui' as ui;

import 'package:chihchi/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Opens Turbo Race level 1 on a fresh install and drives for a while (holding the screen, with a
/// little steering), so the 3D race can be watched,
/// saving screenshots (see `shot`). Prints `RACE <seconds>` as it goes.
/// Run: `flutter drive --driver=test_driver/integration_test.dart --target=integration_test/turbo_3d_test.dart`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // Draws the app's own layers into PNGs in the app's temp folder (pull them with
  // `adb shell run-as <app> cat cache/race_N.png`).
  Future<void> shot(WidgetTester tester, String name) async {
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final ratio = tester.view.devicePixelRatio;
    final size = tester.view.physicalSize / ratio;
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size, pixelRatio: ratio * 0.5);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File('${Directory.systemTemp.path}/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
    debugPrint('SHOT $name ${Directory.systemTemp.path}');
  }

  void dump(String step) {
    final texts = [for (final e in find.byType(Text).evaluate()) (e.widget as Text).data ?? ''];
    debugPrint('SCREEN $step: ${texts.where((t) => t.isNotEmpty).take(16).join(' | ')}');
  }

  testWidgets('Turbo Race 3D', (tester) async {
    final semantics = tester.ensureSemantics();
    await app.main();
    await wait(tester, 5);
    if (find.text("Hello! What's your name?").evaluate().isNotEmpty) {
      await tester.enterText(find.byType(TextField), 'Aarav');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await wait(tester, 5);
    }
    // First-launch questions (language, character offer): take the quiet choice until Home shows.
    for (var i = 0; i < 6 && find.text('Turbo Race').evaluate().isEmpty; i++) {
      final texts = [for (final e in find.byType(Text).evaluate()) (e.widget as Text).data ?? ''];
      debugPrint('SCREEN ${texts.where((t) => t.isNotEmpty).take(12).join(' | ')}');
      for (final label in ['Maybe Later', 'Not now', 'Skip', 'Continue', 'English', 'OK']) {
        final f = find.text(label);
        if (f.evaluate().isNotEmpty) {
          await tester.tap(f.first, warnIfMissed: false);
          break;
        }
      }
      await wait(tester, 3);
    }
    await tester.ensureVisible(find.text('Turbo Race').first);
    await wait(tester, 1.5);
    await tester.tap(find.text('Turbo Race').first, warnIfMissed: false);
    await wait(tester, 4);
    dump('map');
    final first = find.bySemanticsLabel(RegExp(r'^(Level|Race) 1\b'));
    debugPrint('RACE stop found: ${first.evaluate().length}');
    if (first.evaluate().isNotEmpty) {
      await tester.tap(first.first, warnIfMissed: false);
      await wait(tester, 2);
    }
    dump('after stop');
    for (final label in ['Start Race', "Let's Go!", 'Go!', 'Play']) {
      if (find.text(label).evaluate().isNotEmpty) {
        await tester.tap(find.text(label).first, warnIfMissed: false);
        break;
      }
    }
    debugPrint('RACE opened');
    await wait(tester, 4);
    await shot(tester, 'race_intro');
    await wait(tester, 10); // world builds, intro sweep, countdown
    debugPrint('RACE start driving');
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    final gesture = await tester.startGesture(Offset(size.width / 2, size.height * 0.7));
    for (var s = 0; s < 40; s++) {
      final steer = [0.0, 40.0, 0.0, -40.0][(s ~/ 3) % 4];
      await gesture.moveTo(Offset(size.width / 2 + steer, size.height * 0.7));
      await wait(tester, 1);
      debugPrint('RACE $s');
      if (s % 8 == 4) await shot(tester, 'race_$s');
    }
    await gesture.up();
    await wait(tester, 3);
    semantics.dispose();
  });
}
