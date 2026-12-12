import 'dart:async';

import 'package:adguard_home_client/interface/stats.dart';
import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/home.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

class _Source extends SingleDataSource {
  _Source() : super(demo());
  int writes = 0;
  bool failStats = false;
  Completer<void>? readHold;
  bool failProtection = false;
  Completer<void>? hold;
  @override
  Future<StatsSnapshot> snapshot() async {
    if (failStats) throw StateError('stats unavailable');
    return super.snapshot();
  }

  @override
  Future<ProtectionSummary> protectionSummary() async {
    await readHold?.future;
    if (failProtection) throw StateError('unreachable');
    return super.protectionSummary();
  }

  @override
  Future<void> setProtection(bool value, {Duration? pauseFor}) async {
    writes++;
    await hold?.future;
    await super.setProtection(value, pauseFor: pauseFor);
  }
}

class _Reject extends AdGuardHome {
  _Reject() : super(host: 'demo.demo.demo', username: 'demo', password: 'demo');
  @override
  Future<void> setProtection(bool enabled, {Duration? pauseFor}) async =>
      throw StateError('failed');
}

void main() {
  testWidgets('a slow protection read does not lock access to settings', (
    tester,
  ) async {
    final ds = _Source()..readHold = Completer();
    await showPage(tester, const HomePage(), source: ds);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.settings))
          .onPressed,
      isNotNull,
    );
    ds.readHold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'a partially applied Unified write re-reads both servers and names the failure',
    (tester) async {
      final good = demo();
      final ds = UnifiedDataSource([good, _Reject()], ['Office', 'Home']);
      await showPage(tester, const HomePage(), source: ds);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Disable protection'));
      await tester.pumpAndSettle();
      expect(good.demoProtectionEnabled, isFalse);
      expect(find.text('Mixed'), findsOneWidget);
      expect(find.textContaining('Update failed on Home'), findsOneWidget);
      expect(find.byTooltip('Disable protection'), findsNothing);
    },
  );

  testWidgets('app bar and card share one pending protection write', (
    tester,
  ) async {
    final ds = _Source()..hold = Completer();
    await showPage(tester, const HomePage(), source: ds);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Disable protection'));
    await tester.pump();
    await tester.tap(find.text('Protection'), warnIfMissed: false);
    await tester.pump();
    expect(ds.writes, 1);
    ds.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Enable protection'), findsOneWidget);
  });
  testWidgets('resuming in the app bar removes the active pause countdown', (
    tester,
  ) async {
    final ds = _Source();
    await ds.setProtection(false, pauseFor: const Duration(minutes: 5));
    await showPage(tester, const HomePage(), source: ds);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('remaining'), findsOneWidget);
    await tester.tap(find.byTooltip('Enable protection'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('remaining'), findsNothing);
  });
  testWidgets(
    'replacing a source removes old stats even on a failed new read',
    (tester) async {
      await showPage(tester, const HomePage());
      await tester.pumpAndSettle();
      expect(find.textContaining('Statistics for'), findsOneWidget);
      app.dataSource = _Source()..failStats = true;
      await tester.pumpAndSettle();
      expect(find.textContaining('Statistics for'), findsNothing);
      expect(find.text('Could not load statistics.'), findsOneWidget);
      expect(find.text('Protection'), findsOneWidget);
    },
  );
  testWidgets('failed refresh stops claiming the last known state', (
    tester,
  ) async {
    final ds = _Source();
    await showPage(tester, const HomePage(), source: ds);
    await tester.pumpAndSettle();
    ds.failProtection = true;
    ds.failStats = true;
    unawaited(
      tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show(),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Disable protection'), findsNothing);
    expect(find.text('Retry'), findsWidgets);
  });
}
