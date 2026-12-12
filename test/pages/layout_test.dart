import 'dart:typed_data';

import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/filters.dart';
import 'package:adguard_home_client/pages/home.dart';
import 'package:adguard_home_client/pages/querylog.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:adguard_home_client/utils/instances.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

class _Updated extends SingleDataSource {
  _Updated() : super(demo());
  @override
  Future<FilterStatus> getFilteringStatus() async => FilterStatus(
    enabled: true,
    filters: [
      Filter(
        id: 1,
        name: 'AdGuard DNS filter',
        enabled: true,
        url: 'https://example.test/filter',
        rulesCount: 156789,
        lastUpdated: DateTime(2026, 1, 1, 11, 45),
      ),
    ],
  );
}

void main() {
  testWidgets('a short instance name fits beside the dashboard actions', (
    tester,
  ) async {
    app.activeInstanceName.value = 'Home 01';
    addTearDown(() => app.activeInstanceName.value = null);
    await showPage(tester, const HomePage(), size: const Size(360, 720));
    await tester.pumpAndSettle();
    final name = tester.renderObject<RenderParagraph>(find.text('Home 01'));
    expect(name.didExceedMaxLines, isFalse);
    expect(find.byTooltip('Settings').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Query log').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Disable protection').hitTestable(), findsOneWidget);
  });

  testWidgets('filter title fits between the back button and both actions', (
    tester,
  ) async {
    await showPage(tester, const Scaffold(), size: const Size(360, 720));
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(MaterialPageRoute<void>(builder: (_) => const FiltersPage()));
    await tester.pumpAndSettle();
    expect(find.byType(BackButton).hitTestable(), findsOneWidget);
    expect(find.byTooltip('Force Reload Rules').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Reload Status').hitTestable(), findsOneWidget);
    final title = tester.widget<AppBar>(find.byType(AppBar)).title!;
    final label = tester.renderObject<RenderParagraph>(find.byWidget(title));
    expect(label.didExceedMaxLines, isFalse);
  });

  testWidgets('switcher scrolls to management on a phone', (tester) async {
    await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('instances', bytes: Uint8List(0));
    addTearDown(Hive.close);
    for (var i = 1; i <= 4; i++) {
      await Instances.save(
        Instance(
          id: '$i',
          name: 'Server $i',
          host: 'dns-$i.example.org',
          port: 3000,
          username: 'user',
        ),
      );
    }
    app.activeInstanceName.value = 'Server 1';
    addTearDown(() => app.activeInstanceName.value = null);
    await showPage(tester, const HomePage(), size: const Size(412, 800));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Server 1'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Manage instances'));
    expect(find.text('Manage instances').hitTestable(), findsOneWidget);
  });
  testWidgets('pause choices fit a short display', (tester) async {
    await showPage(tester, const HomePage(), size: const Size(360, 640));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.timer_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Until resumed').hitTestable(), findsOneWidget);
  });
  testWidgets('query details keep the rule action reachable', (tester) async {
    await showPage(tester, const QueryLogPage(), size: const Size(360, 720));
    await tester.pumpAndSettle();
    await tester.tap(find.text('doubleclick.net'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Unblock Domain'));
    expect(find.text('Unblock Domain').hitTestable(), findsOneWidget);
  });
  testWidgets('filter metadata wraps beside the switches', (tester) async {
    await showPage(
      tester,
      const FiltersPage(),
      size: const Size(360, 720),
      source: _Updated(),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Updated:'), findsOneWidget);
  });
}
