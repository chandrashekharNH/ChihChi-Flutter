import 'dart:io';

import 'package:chihchi/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Walks the first-launch flow on a freshly installed app and takes a screenshot of every screen:
/// name → greeting → character offer → studio tabs → parent gate → Home.
/// Run with
/// `flutter drive --driver=test_driver/integration_test.dart --target=integration_test/first_launch_test.dart -d DEVICE`
/// on a fresh install (SHOT_DIR picks the screenshot folder).
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // The screens keep animating, so wait by time rather than pumpAndSettle.
  Future<void> wait(WidgetTester tester, double seconds) async {
    final steps = (seconds * 10).round();
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  var shotsReady = false;
  var step = 'start';
  final layoutErrors = <String>[];
  Future<void> shot(WidgetTester tester, String name) async {
    step = name;
    if (Platform.isAndroid && !shotsReady) {
      await binding.convertFlutterSurfaceToImage();
      shotsReady = true;
    }
    await wait(tester, 0.3);
    await binding.takeScreenshot(name);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await wait(tester, 0.3);
    await tester.tap(finder.first, warnIfMissed: false);
  }

  testWidgets('first launch', (tester) async {
    // Layout errors (overflows) are collected with the screen they happened after, then reported
    // together at the end instead of stopping at the first.
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.toString();
      final where = RegExp(r'file:///[^\s)]+lib/[^\s)]+').allMatches(text).map((m) => m[0]).toSet().join(', ');
      layoutErrors.add('after $step: ${details.exceptionAsString().split('\n').first} $where');
      debugPrint('LAYOUT ERROR after $step:\n$text');
    };
    addTearDown(() => FlutterError.onError = original);
    // --dart-define=ROTATE=true lays the app out as if the device were turned the other way
    // (portrait ↔ landscape), with the safe-area insets swapped to match.
    if (const bool.fromEnvironment('ROTATE')) {
      final view = tester.view;
      final size = view.physicalSize;
      final p = view.padding;
      view.physicalSize = Size(size.height, size.width);
      view.padding = FakeViewPadding(left: p.top, top: p.left, right: p.bottom, bottom: p.right);
      view.viewPadding = FakeViewPadding(left: p.top, top: p.left, right: p.bottom, bottom: p.right);
      addTearDown(view.reset);
    }
    await app.main();
    await wait(tester, 4);
    expect(find.text("Hello! What's your name?"), findsOneWidget, reason: 'needs a fresh install');
    await shot(tester, '01_name');

    // Typing with the keyboard up: "Let's Play!" must stay visible.
    await tap(tester, find.byType(TextField));
    await wait(tester, 1.5);
    await tester.enterText(find.byType(TextField), 'Aarav');
    await wait(tester, 1);
    await shot(tester, '02_name_typed');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, 1);
    await shot(tester, '03_greeting');
    await wait(tester, 4);
    expect(find.text('Create My Character'), findsOneWidget);
    await shot(tester, '04_offer');

    await tap(tester, find.text('Create My Character'));
    await wait(tester, 3);
    await shot(tester, '05_studio');
    for (final (i, tab) in ['Skin', 'Hair', 'Face', 'Glasses', 'Outfit', 'Hat', 'Extras'].indexed) {
      await tap(tester, find.text(tab));
      await wait(tester, 1.5);
      await shot(tester, '06_${i + 1}_tab_${tab.toLowerCase()}');
    }

    await tap(tester, find.textContaining('From my photo'));
    await wait(tester, 2);
    expect(find.text('Parent Zone'), findsOneWidget);
    await shot(tester, '07_parent_gate');
    await tap(tester, find.text('Close'));
    await wait(tester, 2);

    await tap(tester, find.text('Use This Character'));
    await wait(tester, 4);
    expect(find.text('Use This Character'), findsNothing);
    await shot(tester, '08_home');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await wait(tester, 1.5);
    await shot(tester, '09_home_scrolled');
    FlutterError.onError = original;
    expect(layoutErrors, isEmpty);
  });
}
