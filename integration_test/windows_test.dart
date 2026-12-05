import 'dart:io';
import 'dart:ui' as ui;

import 'package:chihchi/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Walks the Windows app on a fresh install and saves a screenshot of every screen into $SHOT_DIR:
/// first launch → Home (no AR Explorer) → every game's map → a Catch Letter level (Esc pauses) →
/// Parent Zone (lock, dashboard, settings without a purchase row, privacy text).
/// Run on Windows with `flutter test integration_test/windows_test.dart -d windows`
/// (see .github/workflows/windows.yml).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final shotDir = Directory(Platform.environment['SHOT_DIR'] ?? '${Directory.systemTemp.path}/chihchi_shots');

  // The screens keep animating, so wait by time rather than pumpAndSettle.
  Future<void> wait(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 10).round(); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  var step = 'start';
  final problems = <String>[];

  // Desktop has no screenshot channel: draw the app's own layer tree into a PNG instead.
  Future<void> shot(WidgetTester tester, String name) async {
    step = name;
    await wait(tester, 0.5);
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final ratio = tester.view.devicePixelRatio;
    final size = tester.view.physicalSize / ratio;
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size, pixelRatio: ratio);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final file = File('${shotDir.path}/$name.png');
      await file.create(recursive: true);
      await file.writeAsBytes(png!.buffer.asUint8List());
    });
    debugPrint('SHOT $name');
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await wait(tester, 0.4);
    await tester.tap(finder.first, warnIfMissed: false);
  }

  Future<void> backToHome(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).popUntil((route) => route.isFirst);
    await wait(tester, 2);
  }

  testWidgets('Windows walk-through', (tester) async {
    final semantics = tester.ensureSemantics();
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      problems.add('after $step: ${details.exceptionAsString().split('\n').first}');
      debugPrint('ERROR after $step:\n$details');
    };
    addTearDown(() => FlutterError.onError = original);

    await app.main();
    await wait(tester, 5);
    expect(find.text("Hello! What's your name?"), findsOneWidget, reason: 'needs a fresh install');
    // No microphone on Windows: the name is typed.
    expect(find.textContaining('say your name'), findsNothing);
    await shot(tester, '01_name');

    await tap(tester, find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Aarav');
    await wait(tester, 1);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, 5);
    await shot(tester, '02_character_offer');
    await tap(tester, find.text('Maybe Later'));
    await wait(tester, 4);
    await shot(tester, '03_home');

    expect(find.textContaining('AR Explorer'), findsNothing, reason: 'no camera features on Windows');
    for (final game in ['Catch Letter', 'Catch World', 'Learn Blaster 3D', 'Build the Picture', 'Turbo Race']) {
      expect(find.text(game), findsWidgets, reason: '$game on Home');
    }

    // Every game opens its map.
    for (final (i, game) in ['Catch Letter', 'Catch World', 'Learn Blaster 3D', 'Build the Picture', 'Turbo Race'].indexed) {
      await tap(tester, find.text(game));
      await wait(tester, 4);
      await shot(tester, '04_${i + 1}_${game.toLowerCase().replaceAll(' ', '_')}');
      await backToHome(tester);
    }

    // Play Catch Letter level 1 for a few seconds; Esc pauses.
    await tap(tester, find.text('Catch Letter'));
    await wait(tester, 4);
    await tap(tester, find.bySemanticsLabel(RegExp(r'^Level 1$')));
    await wait(tester, 8);
    await shot(tester, '05_catch_letter_playing');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await wait(tester, 2);
    await shot(tester, '06_catch_letter_paused');
    await backToHome(tester);

    // Learn Blaster 3D level 1 draws its 3D scene.
    await tap(tester, find.text('Learn Blaster 3D'));
    await wait(tester, 4);
    await tap(tester, find.bySemanticsLabel(RegExp(r'^Level 1$')));
    await wait(tester, 8);
    await shot(tester, '07_learn_blaster_playing');
    await backToHome(tester);

    // Parent Zone: answer the grown-up question.
    await tap(tester, find.text('Parent Zone'));
    await wait(tester, 2);
    await shot(tester, '08_parent_gate');
    final question = tester.widget<Text>(find.textContaining(' × ')).data!;
    final numbers = RegExp(r'\d+').allMatches(question).map((m) => int.parse(m[0]!)).toList();
    await tester.enterText(find.byType(TextField), '${numbers[0] * numbers[1]}');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, 3);
    await shot(tester, '09_parent_dashboard');

    await tester.scrollUntilVisible(find.text('Parent Settings'), 300, scrollable: find.byType(Scrollable).first);
    await tap(tester, find.text('Parent Settings'));
    await wait(tester, 2);
    await shot(tester, '10_parent_settings');
    expect(find.textContaining('Full Adventure'), findsNothing, reason: 'no purchase on Windows');

    await tap(tester, find.text('Privacy & Data'));
    await wait(tester, 2);
    await tester.scrollUntilVisible(find.textContaining('Photos taken or chosen'), 300,
        scrollable: find.byType(Scrollable).last);
    await wait(tester, 1);
    await shot(tester, '11_privacy');
    expect(find.text('Works fully offline. No personal data is sent'), findsOneWidget);
    expect(find.textContaining('AR Explorer uses the camera'), findsNothing);

    // Esc goes back a screen.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await wait(tester, 2);
    expect(find.text('Parent Settings'), findsWidgets);
    await shot(tester, '12_after_escape');

    FlutterError.onError = original;
    semantics.dispose();
    expect(problems, isEmpty);
  });
}
