import 'package:chihchi/core/device_profile.dart';
import 'package:chihchi/core/tv/tv_game_keys.dart';
import 'package:chihchi/core/tv/tv_tappable.dart';
import 'package:chihchi/game/engine/remote_control.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  group('RemoteNavigation', () {
    const points = {
      'centre': Offset(100, 100),
      'right': Offset(200, 110),
      'farRight': Offset(400, 100),
      'below': Offset(105, 220),
      'upLeft': Offset(20, 30),
    };
    Offset at(String k) => points[k]!;

    test('moves to the closest thing straight ahead', () {
      final others = points.keys.where((k) => k != 'centre');
      expect(RemoteNavigation.next(at('centre'), AxisDirection.right, others, at), 'right');
      expect(RemoteNavigation.next(at('centre'), AxisDirection.down, others, at), 'below');
      expect(RemoteNavigation.next(at('centre'), AxisDirection.up, others, at), 'upLeft');
    });

    test('returns null when nothing lies that way', () {
      final others = points.keys.where((k) => k != 'farRight');
      expect(RemoteNavigation.next(at('farRight'), AxisDirection.right, others, at), isNull);
    });

    test('ignores things far off to the side', () {
      // Straight below is far, but a thing far to the right and only a little lower is not "down".
      final candidates = {'down': const Offset(100, 400), 'side': const Offset(500, 130)};
      expect(RemoteNavigation.next(const Offset(100, 100), AxisDirection.down, candidates.keys, (k) => candidates[k]!), 'down');
    });

    test('nearest picks the closest', () {
      expect(RemoteNavigation.nearest(const Offset(190, 100), points.keys, at), 'right');
    });
  });

  group('TvTappable', () {
    testWidgets('a tap still works exactly as before', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(home: Center(child: TvTappable(onTap: () => taps++, child: const Text('Play')))));
      await tester.tap(find.text('Play'));
      expect(taps, 1);
    });

    testWidgets('a remote can focus it and press OK', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        home: Center(child: TvTappable(autofocus: true, onTap: () => taps++, child: const Text('Play'))),
      ));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(taps, 2);
    });

    testWidgets('OK uses onActivate for press-and-hold buttons', (tester) async {
      var activated = 0;
      await tester.pumpWidget(MaterialApp(
        home: Center(child: TvTappable(autofocus: true, onActivate: () => activated++, child: const Text('Peek'))),
      ));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(activated, 1);
    });

    testWidgets('a disabled button cannot be focused or pressed', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Center(child: TvTappable(autofocus: true, child: Text('Off')))));
      await tester.pump();
      expect(FocusManager.instance.primaryFocus?.debugLabel, isNot(contains('FocusableActionDetector')));
    });
  });

  group('TvGameKeys', () {
    Future<(int, int)> pressBack(WidgetTester tester,
        {required bool isTv, required bool paused, LogicalKeyboardKey key = LogicalKeyboardKey.escape}) async {
      var pauses = 0, resumes = 0;
      await tester.pumpWidget(Provider<DeviceProfile>.value(
        value: DeviceProfile(isTv: isTv),
        child: MaterialApp(
          home: TvGameKeys(
            isPaused: paused,
            onPause: () => pauses++,
            onResume: () => resumes++,
            child: const Focus(autofocus: true, child: SizedBox.expand()),
          ),
        ),
      ));
      await tester.pump();
      // Escape takes the same path as the remote's Back (which the test keyboard can't simulate).
      await tester.sendKeyEvent(key);
      return (pauses, resumes);
    }

    testWidgets('on a TV, Back pauses a running game', (tester) async {
      expect(await pressBack(tester, isTv: true, paused: false), (1, 0));
    });

    testWidgets('on a TV, Back resumes a paused game', (tester) async {
      expect(await pressBack(tester, isTv: true, paused: true), (0, 1));
    });

    testWidgets('on a phone, Back (here a controller B) is left alone', (tester) async {
      expect(await pressBack(tester, isTv: false, paused: false, key: LogicalKeyboardKey.gameButtonB), (0, 0));
    });

    testWidgets("a keyboard's Esc pauses and resumes on any device (Chromebooks)", (tester) async {
      expect(await pressBack(tester, isTv: false, paused: false), (1, 0));
      expect(await pressBack(tester, isTv: false, paused: true), (0, 1));
    });

    testWidgets('controller shortcuts work on any device', (tester) async {
      var rotations = 0;
      await tester.pumpWidget(MaterialApp(
        home: TvGameKeys(
          buttons: {LogicalKeyboardKey.gameButtonY: () => rotations++},
          child: const Focus(autofocus: true, child: SizedBox.expand()),
        ),
      ));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonY);
      expect(rotations, 1);
    });
  });
}
