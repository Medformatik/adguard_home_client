import 'dart:async';

import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/privacy_settings.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

class _Privacy extends SingleDataSource {
  _Privacy() : super(demo());
  final changes = <GetQueryLogConfigResponse>[];
  final stats = <GetStatsConfigResponse>[];
  Completer<void>? hold;
  bool failStats = false;
  List<String> ignored = [];
  @override
  Future<GetQueryLogConfigResponse> getQueryLogConfig() async =>
      GetQueryLogConfigResponse(
        enabled: true,
        anonymizeClientIp: false,
        interval: 86400000,
        ignored: ignored,
      );
  @override
  Future<void> updateQueryLogConfig(GetQueryLogConfigResponse config) async {
    changes.add(config);
    await hold?.future;
  }

  @override
  Future<void> updateStatsConfig(GetStatsConfigResponse config) async {
    if (failStats) throw StateError('offline');
    stats.add(config);
  }
}

void main() {
  testWidgets(
    'untouched exclusions are not rewritten when another field changes',
    (tester) async {
      final source = _Privacy()..ignored = ['one.test', 'one.test'];
      await showPage(tester, const PrivacySettingsPage(), source: source);
      source.ignored = ['other.test'];
      await tester.tap(find.text('Record queries'));
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(source.changes.single.ignored, ['other.test']);
    },
  );

  testWidgets(
    'a query edit preserves later remote exclusions and skips unchanged stats',
    (tester) async {
      final ds = _Privacy();
      await showPage(tester, const PrivacySettingsPage(), source: ds);
      ds.ignored = ['new.example'];
      await tester.tap(find.text('Record queries'));
      await tester.tap(find.byTooltip('Save'));
      await tester.pumpAndSettle();
      expect(ds.changes.single.enabled, isFalse);
      expect(ds.changes.single.ignored, ['new.example']);
      expect(ds.stats, isEmpty);
    },
  );
  testWidgets('both parts of an in-flight save stay on the original instance', (
    tester,
  ) async {
    final ds = _Privacy()..hold = Completer();
    final other = _Privacy();
    await showPage(
      tester,
      const PrivacySettingsPage(),
      source: ds,
      size: const Size(480, 1100),
    );
    await tester.tap(find.text('Record queries'));
    await tester.tap(find.text('Collect statistics'));
    await tester.tap(find.byTooltip('Save'));
    await tester.pump();
    expect(ds.changes, hasLength(1));
    app.dataSource = other;
    ds.hold!.complete();
    await tester.pumpAndSettle();
    expect(other.stats, isEmpty);
    expect(ds.stats.single.enabled, isFalse);
  });
  testWidgets('a partial save retries only the failed section', (tester) async {
    final ds = _Privacy()..failStats = true;
    await showPage(
      tester,
      const PrivacySettingsPage(),
      source: ds,
      size: const Size(480, 1100),
    );
    await tester.tap(find.text('Record queries'));
    await tester.tap(find.text('Collect statistics'));
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Query log saved'), findsOneWidget);
    ds.failStats = false;
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(ds.changes, hasLength(1));
    expect(ds.stats.single.enabled, isFalse);
  });
}
