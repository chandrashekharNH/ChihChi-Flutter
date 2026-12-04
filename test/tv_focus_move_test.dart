import 'package:chihchi/core/app_state.dart';
import 'package:chihchi/core/device_profile.dart';
import 'package:chihchi/features/character/avatar_appearance.dart';
import 'package:chihchi/features/character/character_onboarding_view.dart';
import 'package:chihchi/services/progress/progress_service.dart';
import 'package:chihchi/core/tv/tv_directional_focus.dart';
import 'package:chihchi/core/tv/tv_root.dart';
import 'package:chihchi/core/tv/tv_tappable.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget _tvApp(Widget home) => Provider.value(
  value: const DeviceProfile(isTv: true),
  child: MaterialApp(
    actions: {
      ...WidgetsApp.defaultActions,
      DirectionalFocusIntent: TvDirectionalFocusAction(),
    },
    home: home,
  ),
);

Widget _card(String label, FocusNode node, {bool takesFocus = false}) =>
    TvTappable(
      focusNode: node,
      takesFocus: takesFocus,
      onTap: () {},
      child: Container(
        height: 90,
        width: 480,
        alignment: Alignment.center,
        child: Text(label),
      ),
    );

void main() {
  testWidgets('Down moves from one stacked button to the one below', (
    tester,
  ) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    final first = FocusNode(), second = FocusNode();
    await tester.pumpWidget(
      _tvApp(
        Scaffold(
          body: Center(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _card('Create', first),
                  const SizedBox(height: 16),
                  _card('Later', second),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    first.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(second.hasPrimaryFocus, isTrue);
  });

  testWidgets(
    'the real "Great, Mia!" screen: Down moves from Create to Maybe Later',
    (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      var later = 0, create = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AppState()),
            ChangeNotifierProvider(create: (_) => ProgressService()),
            Provider.value(value: const DeviceProfile(isTv: true)),
          ],
          child: MaterialApp(
            actions: {
              ...WidgetsApp.defaultActions,
              DirectionalFocusIntent: TvDirectionalFocusAction(),
            },
            home: CharacterOfferView(
              preview: AvatarAppearance(),
              onCreate: () => create++,
              onLater: () => later++,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final f = FocusManager.instance.primaryFocus;
      (f is FocusScopeNode ? f : f!.enclosingScope!).nextFocus();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 300));
      expect((create: create, later: later), (create: 0, later: 1));
    },
  );

  testWidgets(
    'first launch: after the name, Down moves from Create to Maybe Later',
    (tester) async {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
      // A 1080p Android TV: 960 × 540 logical pixels.
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      var finished = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => AppState()),
            ChangeNotifierProvider(create: (_) => ProgressService()),
            Provider.value(value: const DeviceProfile(isTv: true)),
          ],
          child: MaterialApp(
            actions: {
              ...WidgetsApp.defaultActions,
              DirectionalFocusIntent: TvDirectionalFocusAction(),
            },
            builder: (context, child) => TvRoot(child: child!),
            home: FirstLaunchFlow(onFinished: () => finished++),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), 'Mia');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.textContaining("Let's Play"));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Mia'), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        finished,
        1,
        reason: 'OK on Maybe Later finishes the first launch',
      );
    },
  );

  testWidgets('Down leaves a text field for the button below (Add Child dialog)', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    var saved = 0;
    await tester.pumpWidget(MaterialApp(
      actions: {...WidgetsApp.defaultActions, DirectionalFocusIntent: TvDirectionalFocusAction()},
      builder: (context, child) => TvRoot(child: child!),
      home: Scaffold(
        body: AlertDialog(
          content: const TextField(autofocus: true),
          actions: [TextButton(onPressed: () => saved++, child: const Text('Save'))],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Leo');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(saved, 1);
  });

  testWidgets('Right reaches a button inside a list row, Left goes back (Children: delete)', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    var opened = 0, deleted = 0;
    final row = FocusNode();
    await tester.pumpWidget(MaterialApp(
      actions: {...WidgetsApp.defaultActions, DirectionalFocusIntent: TvDirectionalFocusAction()},
      builder: (context, child) => TvRoot(child: child!),
      home: Scaffold(
        body: ListView(children: [
          ListTile(
            focusNode: row,
            title: const Text('Leo'),
            onTap: () => opened++,
            trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => deleted++),
          ),
        ]),
      ),
    ));
    row.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect((opened: opened, deleted: deleted), (opened: 0, deleted: 1));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(row.hasPrimaryFocus, isTrue);
  });

  testWidgets('Down scrolls a page of text when only the back arrow can be chosen (Privacy)', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    final back = FocusNode();
    final list = ScrollController();
    await tester.pumpWidget(MaterialApp(
      actions: {...WidgetsApp.defaultActions, DirectionalFocusIntent: TvDirectionalFocusAction()},
      builder: (context, child) => TvRoot(child: child!),
      home: Scaffold(
        body: Column(children: [
          IconButton(focusNode: back, icon: const Icon(Icons.arrow_back), onPressed: () {}),
          Expanded(
            child: ListView(controller: list, children: [for (var i = 0; i < 40; i++) Text('Line $i')]),
          ),
        ]),
      ),
    ));
    back.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(list.offset, greaterThan(0));
    expect(back.hasPrimaryFocus, isTrue, reason: 'nothing to choose below, so the arrow keeps the focus');
  });
}
