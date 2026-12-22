import 'dart:typed_data';

import 'package:adguard_home_client/app.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/home.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void provideAndroidPalette(WidgetTester tester) {
  // Android returns five palettes of 13 signed ARGB tones. Distinguish the
  // primary tones used by light (40) and dark (80) themes from the neutrals.
  final palette = Int32List(5 * 13);
  for (var i = 0; i < 5; i++) {
    palette.setAll(i * 13, [
      0xff000000,
      0xff1b1b1b,
      0xff303030,
      0xff474747,
      0xff5e5e5e,
      0xff777777,
      0xff919191,
      0xffababab,
      0xffc6c6c6,
      0xffe2e2e2,
      0xfff1f1f1,
      0xfffcfcfc,
      0xffffffff,
    ]);
  }
  palette[4] = 0xff005ac1;
  palette[8] = 0xffadc6ff;
  const channel = MethodChannel('io.material.plugins/dynamic_color');
  final messenger = tester.binding.defaultBinaryMessenger;
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  messenger.setMockMethodCallHandler(
    channel,
    (call) async => call.method == 'getCorePalette' ? palette : null,
  );
}

ColorScheme dashboardColors(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(HomePage))).colorScheme;

void main() {
  setUp(() {
    app.dataSource = SingleDataSource(demo());
    addTearDown(() => app.dataSource = null);
  });

  testWidgets('dashboard follows the Android palette in light and dark mode', (
    tester,
  ) async {
    provideAndroidPalette(tester);
    await tester.pumpWidget(const AdGuardHomeClientApp());
    await tester.pumpAndSettle();
    expect(dashboardColors(tester).primary, const Color(0xff005ac1));
    expect(dashboardColors(tester).surface, const Color(0xfffcfcfc));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(dashboardColors(tester).primary, const Color(0xffadc6ff));
    expect(dashboardColors(tester).surface, const Color(0xff1b1b1b));
  });

  testWidgets('devices without a palette use the blue fallback', (
    tester,
  ) async {
    await tester.pumpWidget(const AdGuardHomeClientApp());
    await tester.pumpAndSettle();
    expect(dashboardColors(tester).primary, const Color(0xff30628c));
    expect(dashboardColors(tester).surface, const Color(0xfff7f9ff));

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    expect(dashboardColors(tester).primary, const Color(0xff9ccbfb));
    expect(dashboardColors(tester).surface, const Color(0xff101418));
  });

  testWidgets('screenshot mode ignores an available system palette', (
    tester,
  ) async {
    provideAndroidPalette(tester);
    await tester.pumpWidget(
      const AdGuardHomeClientApp(useDynamicColors: false),
    );
    await tester.pumpAndSettle();
    expect(dashboardColors(tester).primary, const Color(0xff30628c));
  });
}
