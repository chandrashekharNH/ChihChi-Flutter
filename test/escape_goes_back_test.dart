import 'package:chihchi/core/ui/escape_goes_back.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final navigator = GlobalKey<NavigatorState>();

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      builder: (context, child) => EscapeGoesBack(navigatorKey: navigator, child: child!),
      home: const Scaffold(body: Text('Home')),
    ));
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Focus(autofocus: true, child: Text('Settings')))));
    await tester.pumpAndSettle();
  }

  testWidgets('Esc goes back a screen', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('Esc on the first screen keeps the app open', (tester) async {
    await open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a screen that uses Esc itself keeps it', (tester) async {
    var used = 0;
    await open(tester);
    navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
              body: Focus(
                autofocus: true,
                onKeyEvent: (_, e) {
                  if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) used++;
                  return KeyEventResult.handled;
                },
                child: const Text('Game'),
              ),
            )));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(used, 1);
    expect(find.text('Game'), findsOneWidget);
  });
}
