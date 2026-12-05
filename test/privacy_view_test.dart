import 'package:chihchi/core/app_state.dart';
import 'package:chihchi/core/device_profile.dart';
import 'package:chihchi/features/parent/parent_privacy_view.dart';
import 'package:chihchi/features/parent/parent_text.dart';
import 'package:chihchi/domain/models/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  Future<void> show(WidgetTester tester, DeviceProfile device) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState()),
        Provider.value(value: device),
      ],
      child: const MaterialApp(home: ParentPrivacyView()),
    ));
    await tester.pump();
  }

  String text(dynamic localized) => localized.resolve(AppLanguage.english) as String;

  testWidgets('a phone lists its camera, photo and recording notes', (tester) async {
    await show(tester, DeviceProfile.handheld);
    expect(find.text(text(ParentText.cameraNote)), findsOneWidget);
    expect(find.text(text(ParentText.characterPhotoNote)), findsOneWidget);
    expect(find.text(text(ParentText.storesNameVoice)), findsOneWidget);
  });

  testWidgets('a TV leaves out features it does not have', (tester) async {
    await show(tester, const DeviceProfile(isTv: true));
    expect(find.text(text(ParentText.cameraNote)), findsNothing);
    expect(find.text(text(ParentText.characterPhotoNote)), findsNothing);
    expect(find.text(text(ParentText.storesNameVoice)), findsNothing);
    expect(find.text(text(ParentText.photosNote)), findsOneWidget);
  });
}
