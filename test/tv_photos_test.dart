import 'package:chihchi/core/app_state.dart';
import 'package:chihchi/core/device_profile.dart';
import 'package:chihchi/features/puzzle/photo_puzzle_card.dart';
import 'package:chihchi/features/puzzle/tv_photo_browser.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// A pretend TV photo library on the `chihchi/tv_photos` channel.
class _FakeTv {
  _FakeTv({this.allowed = false, this.photos = const [1, 2, 3], this.allowWhenAsked = true, this.source = 'browser'});
  bool allowed;
  final String source;
  final bool allowWhenAsked;
  final List<int> photos;
  int asked = 0;

  // A 1×1 PNG.
  static final pixel = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, //
    0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0, 0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00,
    0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('chihchi/tv_photos'),
      (call) async => switch (call.method) {
        'source' => source,
        'hasPermission' => allowed,
        'requestPermission' => () {
            asked++;
            allowed = allowWhenAsked;
            return allowed;
          }(),
        'list' => photos,
        'thumbnail' || 'read' => pixel,
        _ => null,
      },
    );
  }
}

Widget _app(Widget child, {bool tv = true}) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()),
        Provider.value(value: DeviceProfile(isTv: tv)),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('chihchi/tv_photos'), null));

  testWidgets('on a TV the photo card has no camera button, only Choose Photo', (tester) async {
    _FakeTv().install();
    await tester.pumpWidget(_app(PhotoPuzzleCard(onPhoto: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Take Photo'), findsNothing);
    expect(find.text('Choose Photo'), findsOneWidget);
    expect(find.text('Choose a picture and turn it into a puzzle!'), findsOneWidget);
  });

  testWidgets('on a newer TV whose photo picker ignores the remote, the card is hidden', (tester) async {
    _FakeTv(source: 'none').install();
    await tester.pumpWidget(_app(PhotoPuzzleCard(onPhoto: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Choose Photo'), findsNothing);
    expect(find.text('Take Photo'), findsNothing);
  });

  testWidgets('on a phone both buttons stay', (tester) async {
    await tester.pumpWidget(_app(PhotoPuzzleCard(onPhoto: (_) {}), tv: false));
    expect(find.text('Take Photo'), findsOneWidget);
    expect(find.text('Choose Photo'), findsOneWidget);
  });

  testWidgets('asks once for the photos, then shows them; OK picks one', (tester) async {
    final tv = _FakeTv()..install();
    Uint8List? picked;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () async => picked = await Navigator.of(context).push<Uint8List>(MaterialPageRoute(builder: (_) => const TvPhotoBrowser())),
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Allow'), findsOneWidget);
    expect(tv.asked, 0, reason: 'only asks when the grown-up presses Allow');

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(tv.asked, 1);
    expect(find.byType(Image), findsNWidgets(3));

    // The first photo has the remote's focus: OK picks it.
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
    expect(find.byType(TvPhotoBrowser), findsNothing);
  });

  testWidgets('a TV with no photos says how to add some', (tester) async {
    _FakeTv(allowed: true, photos: const []).install();
    await tester.pumpWidget(_app(const TvPhotoBrowser()));
    await tester.pumpAndSettle();
    expect(find.text('No photos on this TV yet. Add some with a USB stick, then try again.'), findsOneWidget);
  });

  testWidgets('if a grown-up says no, it asks again only when Allow is pressed', (tester) async {
    final tv = _FakeTv(allowWhenAsked: false)..install();
    await tester.pumpWidget(_app(const TvPhotoBrowser()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(tv.asked, 1);
    expect(find.text('Allow'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
