// Run with flutter test. No Android device, user data or network is needed.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:adguard_home_client/app.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/blocked_services.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:adguard_home_client/utils/instances.dart';
import 'package:adguard_home_client/utils/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const output = 'build/store/screens';
  setUpAll(() async {
    Directory(output).createSync(recursive: true);
    final cache = '${Platform.environment['FLUTTER_ROOT']}/bin/cache';
    final fonts = '$cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      roboto.addFont(
        File('$fonts/Roboto-$weight.ttf')
            .readAsBytes()
            .then(ByteData.sublistView),
      );
    }
    await roboto.load();
    final mono = File(
      '$cache/dart-sdk/bin/resources/devtools/assets/fonts/Roboto_Mono/RobotoMono-Regular.ttf',
    );
    await (FontLoader(
      'monospace',
    )..addFont(mono.readAsBytes().then(ByteData.sublistView))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('instances', bytes: Uint8List(0));
    for (final name in ['Home', 'Office', 'Studio']) {
      await Instances.save(
        Instance(
          id: name,
          name: name,
          host: '${name.toLowerCase()}.example.org',
          port: 443,
          tls: true,
          username: 'demo',
        ),
      );
    }
    await Instances.setActiveId('Home');
  });
  tearDownAll(Hive.close);

  testWidgets('capture the Android store gallery', (tester) async {
    const smallTablet = Size(1296, 2304);
    tester.view.physicalSize = smallTablet;
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    final client = demo();
    expect(client.isDemo, isTrue);
    app.dataSource = SingleDataSource(client);
    app.activeInstanceName.value = 'Home';

    // The demo log uses the current time. Use stable local times in the gallery.
    final today = DateTime.now();
    final entries = (await client.request('querylog'))['data'] as List;
    for (final (i, entry) in entries.indexed) {
      entry['time'] = DateTime(
        today.year,
        today.month,
        today.day,
        10,
        28 - 4 * i,
        12,
      ).toIso8601String();
    }

    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const AdGuardHomeClientApp(useDynamicColors: false),
      ),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    // Frame full rows at phone widths without stretching or trimming the UI.
    Future<void> prepare(ThemeMode mode, double density) async {
      tester.view.devicePixelRatio = density;
      themeModeNotifier.value = mode;
      await tester.pumpAndSettle();
    }

    Future<void> capture(String name, String label) async {
      await tester.pumpAndSettle();
      expect(find.text(label).hitTestable(), findsWidgets);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(
          pixelRatio: tester.view.devicePixelRatio,
        );
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File('$output/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
      while (navigator.canPop()) {
        navigator.pop();
        await tester.pumpAndSettle();
      }
    }

    for (final (device, size) in [
      ('tablet-7', smallTablet),
      ('tablet-10', const Size(1566, 2784)),
    ]) {
      tester.view.physicalSize = size;
      await prepare(ThemeMode.light, device == 'tablet-10' ? 1.985 : 2);
      await capture('$device-01-dashboard', 'DNS Queries');
      if (device == 'tablet-10') {
        tester.platformDispatcher.textScaleFactorTestValue = 1.45;
      }
      await prepare(ThemeMode.dark, 2);
      navigator.pushNamed('/querylog');
      await capture('$device-02-log', 'doubleclick.net');
      await prepare(ThemeMode.light, 2);
      navigator.pushNamed('/dns-tools');
      await capture('$device-03-dns', 'DNS diagnostics');
      await prepare(ThemeMode.dark, 2);
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const BlockedServicesPage()),
      );
      if (device == 'tablet-10') {
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Allowed periods'));
        await tester.pumpAndSettle();
        for (final day in [
          'Monday',
          'Tuesday',
          'Wednesday',
          'Thursday',
          'Friday',
        ]) {
          await tester.tap(find.text(day));
          await tester.pumpAndSettle();
        }
        await capture('$device-04-services', 'Service schedule');
      } else {
        await capture('$device-04-services', 'Instagram');
      }
    }

    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(900, 1530);
    // Keep the toolbar below the rounded corners of the phone artwork.
    tester.view.padding = const FakeViewPadding(top: 24);
    // Fit complete lists in the phone gallery after capturing the full tablet lists.
    entries.removeRange(7, entries.length);
    final services = await client.blockedServices.getAvailableServices();
    services.removeRange(7, services.length);

    await prepare(ThemeMode.light, 2.36);
    await capture('dashboard', 'DNS Queries');
    await prepare(ThemeMode.dark, 2.145);
    navigator.pushNamed('/querylog');
    await capture('log', 'doubleclick.net');
    await prepare(ThemeMode.light, 2.06);
    await tester.tap(find.text('Home'));
    await capture('servers', 'Unified');
    await prepare(ThemeMode.dark, 2.14);
    await tester.tap(find.byIcon(Icons.timer_outlined));
    await capture('pause', '15 minutes');
    await prepare(ThemeMode.light, 2.25);
    await client.clientsHandler.deleteClient('Smart TV');
    navigator.pushNamed('/clients');
    await capture('clients', 'Work Laptop');
    await prepare(ThemeMode.dark, 2.5);
    navigator.pushNamed('/filters');
    await capture('filters', 'Blocklists');
    await prepare(ThemeMode.light, 2.17);
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const BlockedServicesPage()),
    );
    await capture('services', 'Instagram');
    await prepare(ThemeMode.dark, 1.885);
    navigator.pushNamed('/privacy');
    await capture('privacy', 'Record queries');
  });
}
