import 'package:patient_app/core/theme/appearance.dart';
import 'package:patient_app/features/account/logo_slider.dart';
import 'package:asani_ui/asani_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Board P18 / D-106: the logo slider of the Appearance row and the line that paints the new theme (D-109).
void main() {
  setUp(() {
    AppText.useGoogleFonts = false;
    SharedPreferences.setMockInitialValues({});
    AppColors.dark = false;
  });
  tearDown(() => AppColors.dark = false);

  Future<void> open(WidgetTester tester, {bool reduceMotion = false}) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(ProviderScope(
      child: Consumer(builder: (context, ref, _) {
        AppColors.dark = ref.watch(appDarkProvider);
        return MaterialApp(
          theme: buildAppTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
            child: AppearanceHost(key: appearanceHostKey, child: child!),
          ),
          home: Scaffold(
            body: Column(children: [
              Consumer(builder: (_, ref, _) => Text(ref.watch(appearanceProvider).label)),
              const LogoSlider(),
            ]),
          ),
        );
      }),
    ));
    await tester.pump();
    expect(find.text('Light'), findsOneWidget);
  }

  Future<void> drag(WidgetTester tester, double dx) async {
    final g = await tester.startGesture(tester.getCenter(find.byType(LogoSlider)));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(Offset(dx / 10, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await tester.pump();
  }

  testWidgets('dragging past halfway changes the theme and keeps the choice', (tester) async {
    await open(tester);
    await drag(tester, 90);
    await tester.pump(const Duration(milliseconds: 330));
    await tester.pump(const Duration(milliseconds: 16));
    expect(find.text('Dark'), findsOneWidget, reason: 'changed under the picture of the old page');
    expect(appearanceHostKey.currentState!.painting, isTrue);
    await tester.pumpAndSettle();
    expect(appearanceHostKey.currentState!.painting, isFalse);
    expect(AppColors.dark, isTrue);
    expect((await SharedPreferences.getInstance()).getString('appearance'), 'dark');
    // And back again.
    await drag(tester, -90);
    await tester.pumpAndSettle();
    expect(AppColors.dark, isFalse);
    expect(find.text('Light'), findsOneWidget);
  });

  testWidgets('letting go early puts the old theme back', (tester) async {
    await open(tester);
    await drag(tester, 38);
    await tester.pumpAndSettle();
    expect(AppColors.dark, isFalse);
    expect(find.text('Light'), findsOneWidget);
  });

  testWidgets('a tap changes nothing', (tester) async {
    await open(tester);
    await tester.tap(find.byType(LogoSlider));
    await tester.pumpAndSettle();
    expect(AppColors.dark, isFalse);
    expect(find.text('Light'), findsOneWidget);
  });

  testWidgets('reduce motion: the theme changes at once, with no line', (tester) async {
    await open(tester, reduceMotion: true);
    await drag(tester, 90);
    await tester.pump();
    expect(appearanceHostKey.currentState!.painting, isFalse);
    expect(AppColors.dark, isTrue);
    await tester.pumpAndSettle();
  });

  testWidgets('screen readers get a switch they can turn on', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    expect(tester.getSemantics(find.byType(LogoSlider)),
        isSemantics(label: 'Dark appearance', hasToggledState: true, isToggled: false, hasTapAction: true));
    handle.dispose();
  });
}
