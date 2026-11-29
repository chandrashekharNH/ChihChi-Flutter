import 'dart:io';

import 'package:chihchi/domain/models/home_game.dart';
import 'package:chihchi/features/home/home_view.dart';
import 'package:chihchi/features/store/full_adventure_unlock_flow.dart';
import 'package:chihchi/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Walks the Full Adventure screens against the device's real store (App Store / Google Play, or
/// whatever the simulator/emulator offers) and takes a screenshot of each:
/// child card after level 10 → parent gate (wrong answer, then right) → purchase page →
/// Restore → back to Home. Needs a fresh install (it skips the character with "Maybe Later").
/// Run like first_launch_test.dart; `--dart-define=ROTATE=true` lays it out turned.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> wait(WidgetTester tester, double seconds) async {
    for (var i = 0; i < (seconds * 10).round(); i++) {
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

  /// Answers the parent gate shown on screen ("14 × 6 = ?"), right or deliberately wrong.
  Future<void> answerGate(WidgetTester tester, {required bool right}) async {
    final question = find.textContaining(RegExp(r'^\d+ × \d+ = \?$'));
    final m = RegExp(r'(\d+) × (\d+)').firstMatch(tester.widget<Text>(question).data!)!;
    final answer = int.parse(m[1]!) * int.parse(m[2]!) + (right ? 0 : 1);
    await tester.enterText(find.byType(TextField), '$answer');
    await wait(tester, 0.5);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, 1.5);
  }

  testWidgets('full adventure purchase flow', (tester) async {
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.toString();
      final where = RegExp(r'file:///[^\s)]+lib/[^\s)]+').allMatches(text).map((m) => m[0]).toSet().join(', ');
      layoutErrors.add('after $step: ${details.exceptionAsString().split('\n').first} $where');
      debugPrint('LAYOUT ERROR after $step:\n$text');
    };
    addTearDown(() => FlutterError.onError = original);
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
    await tester.enterText(find.byType(TextField), 'Mia');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await wait(tester, 5);
    await tap(tester, find.text('Maybe Later'));
    await wait(tester, 4);
    expect(find.byType(HomeView), findsOneWidget);

    // What a child sees after finishing level 10: no price, no buy button.
    final home = tester.element(find.byType(HomeView));
    FullAdventureUnlockFlow.show(home, HomeGame.catchLetter, freeLevelsDone: true);
    await wait(tester, 2);
    expect(find.text('Amazing! You completed your first 10 adventures!'), findsOneWidget);
    expect(find.textContaining(RegExp(r'[$₹€£]\s?\d')), findsNothing, reason: 'no price before the gate');
    await shot(tester, '01_child_card');
    await tap(tester, find.text('Ask a Grown-up'));
    await wait(tester, 1.5);
    expect(find.text('Parent Zone'), findsOneWidget);
    await shot(tester, '02_gate');

    await answerGate(tester, right: false);
    expect(find.text('Unlock Full Adventure'), findsNothing, reason: 'wrong answer must not open the purchase page');
    await shot(tester, '03_gate_wrong');
    if (find.text('Try Again').evaluate().isNotEmpty) {
      await tap(tester, find.text('Try Again'));
      await wait(tester, 1);
    }
    await answerGate(tester, right: true);

    // The purchase page, with whatever the store answered: a price, "Loading price…" or offline.
    await wait(tester, 13);
    expect(find.text('ChihChi Full Adventure'), findsWidgets);
    await shot(tester, '04_purchase_page');
    final priced = find.text('Unlock Full Adventure').evaluate().isNotEmpty;
    final offline = find.textContaining("can't be reached").evaluate().isNotEmpty;
    debugPrint('STORE STATE: ${priced ? 'price shown' : offline ? 'store unreachable' : 'still loading'}');
    expect(find.text('Loading price…'), findsNothing, reason: 'the price must not spin forever');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await wait(tester, 1);
    await shot(tester, '05_purchase_page_scrolled');

    await tap(tester, find.text('Restore Purchases'));
    await wait(tester, 1);
    await shot(tester, '06_restoring');
    await wait(tester, 15);
    final restoreMessage = [
      'No previous purchase was found',
      'Purchases restored',
      "couldn't be completed",
      "can't be reached",
    ].where((t) => find.textContaining(t).evaluate().isNotEmpty);
    debugPrint('RESTORE RESULT: $restoreMessage');
    expect(restoreMessage, isNotEmpty, reason: 'Restore must end with a message');
    await shot(tester, '07_restore_result');

    await tap(tester, find.text('Continue Playing Free'));
    await wait(tester, 2);
    expect(find.text('Restore Purchases'), findsNothing);
    await shot(tester, '08_back_home');

    // The child's card for a locked part (not after level 10), closed with "Keep Playing".
    FullAdventureUnlockFlow.show(home, HomeGame.turboRace, freeLevelsDone: false);
    await wait(tester, 2);
    expect(find.text('This is part of ChihChi Full Adventure!'), findsOneWidget);
    await shot(tester, '09_locked_card');
    await tap(tester, find.text('Keep Playing'));
    await wait(tester, 1.5);
    expect(find.text('Keep Playing'), findsNothing);
    FlutterError.onError = original;
    expect(layoutErrors, isEmpty);
  });
}
