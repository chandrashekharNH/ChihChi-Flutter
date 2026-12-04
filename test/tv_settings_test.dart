import 'package:chihchi/core/app_state.dart';
import 'package:chihchi/core/device_profile.dart';
import 'package:chihchi/core/tv/tv_directional_focus.dart';
import 'package:chihchi/core/tv/tv_root.dart';
import 'package:chihchi/core/tv/tv_tappable.dart';
import 'package:chihchi/domain/models/app_language.dart';
import 'package:chihchi/features/settings/settings_view.dart';
import 'package:chihchi/services/progress/progress_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// The child Settings screen on a TV (1080p Android TV: 960 × 540 logical pixels).
Future<AppState> _pumpSettings(WidgetTester tester, {bool tv = true}) async {
  if (tv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final appState = AppState();
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: appState),
      ChangeNotifierProvider(create: (_) => ProgressService()),
      Provider.value(value: DeviceProfile(isTv: tv)),
    ],
    child: MaterialApp(
      actions: tv ? {...WidgetsApp.defaultActions, DirectionalFocusIntent: TvDirectionalFocusAction()} : null,
      builder: tv ? (context, child) => TvRoot(child: child!) : null,
      home: const SettingsView(),
    ),
  ));
  await tester.pump(const Duration(seconds: 1));
  return appState;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  // Real frames, so a list scroll started by the key can play out.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

bool _ringOn(WidgetTester tester, Finder row) {
  final ring = find.ancestor(of: row, matching: find.byType(TvFocusRing));
  return ring.evaluate().isNotEmpty && tester.widget<TvFocusRing>(ring.first).visible;
}

/// Presses Down until [row] is the chosen one (the list scrolls along the way).
Future<void> _downTo(WidgetTester tester, Finder row) async {
  for (var i = 0; i < 60 && !_ringOn(tester, row); i++) {
    await _press(tester, LogicalKeyboardKey.arrowDown);
  }
}

void main() {
  testWidgets('remote: the chosen language row shows the ring and OK picks it', (tester) async {
    final appState = await _pumpSettings(tester);
    await _downTo(tester, find.text('Español'));
    expect(_ringOn(tester, find.text('Español')), isTrue);
    expect(_ringOn(tester, find.text('English')), isFalse);
    await _press(tester, LogicalKeyboardKey.enter);
    expect(appState.language, AppLanguage.spanish);
  });

  testWidgets('remote: a sound switch row is one stop and OK flips it', (tester) async {
    final appState = await _pumpSettings(tester);
    final music = find.textContaining('Music');
    await _downTo(tester, music);
    expect(_ringOn(tester, music), isTrue);
    final before = appState.audioService.musicEnabled;
    await _press(tester, LogicalKeyboardKey.enter);
    expect(appState.audioService.musicEnabled, !before);
  });

  testWidgets('phone: rows and switches work by touch as before, with no ring', (tester) async {
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic;
    final appState = await _pumpSettings(tester, tv: false);
    await tester.tap(find.text('Español'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(appState.language, AppLanguage.spanish);
    expect(tester.widgetList<TvFocusRing>(find.byType(TvFocusRing)).where((r) => r.visible), isEmpty);
    final music = find.textContaining(RegExp('M[uú]sic'));
    await tester.scrollUntilVisible(music, 300,
        scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first);
    final before = appState.audioService.musicEnabled;
    await tester.tap(find.descendant(of: find.ancestor(of: music, matching: find.byType(Row)).first, matching: find.byType(Switch)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(appState.audioService.musicEnabled, !before);
    expect(find.ancestor(of: music, matching: find.byType(InkWell)), findsNothing,
        reason: 'on a phone the switch row is not one big button');
  });
}
