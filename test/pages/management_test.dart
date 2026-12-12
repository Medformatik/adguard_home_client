import 'dart:async';

import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/pages/blocked_services.dart';
import 'package:adguard_home_client/pages/blocked_services_schedule.dart';
import 'package:adguard_home_client/pages/client_edit.dart';
import 'package:adguard_home_client/pages/clients.dart';
import 'package:adguard_home_client/pages/dns_rewrites.dart';
import 'package:adguard_home_client/pages/dns_tools.dart';
import 'package:adguard_home_client/pages/filters.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

class _Management extends SingleDataSource {
  _Management() : super(demo());
  final pending = Completer<void>();
  bool delayRead = false;
  int calls = 0;
  int reads = 0;
  Client? saved;
  @override
  Future<void> addClient(Client newClient) async {
    saved = newClient;
  }

  @override
  Future<void> updateClient(String originalName, Client updatedClient) async {
    saved = updatedClient;
  }

  @override
  Future<void> updateBlockedServices(List<String> serviceIds) async {
    calls++;
    await pending.future;
    await super.updateBlockedServices(serviceIds);
  }

  @override
  Future<List<RewriteEntry>> getRewrites() async {
    reads++;
    if (delayRead) await pending.future;
    return super.getRewrites();
  }

  @override
  Future<void> updateRewrite(RewriteEntry target, RewriteEntry update) async {
    calls++;
    await pending.future;
    await super.updateRewrite(target, update);
    throw StateError('lost response');
  }

  @override
  Future<void> toggleFilter(
    String url,
    String name,
    bool enabled,
    bool whitelist,
  ) async {
    calls++;
    await pending.future;
    await super.toggleFilter(url, name, enabled, whitelist);
  }

  @override
  Future<void> deleteClient(String name) async {
    calls++;
    await pending.future;
    await super.deleteClient(name);
  }

  @override
  Future<GetDnsInfoResponse> getDnsInfo() async => const GetDnsInfoResponse(
    upstreamDnsFile: '/etc/dns.conf',
    upstreamDns: ['1.1.1.1'],
  );
}

void main() {
  testWidgets(
    'editing a client preserves an explicit Safe Search provider subset',
    (tester) async {
      final ds = _Management();
      await showPage(
        tester,
        const Scaffold(),
        source: ds,
        size: const Size(720, 1600),
      );
      const existing = Client(
        name: 'Family',
        ids: ['192.0.2.5'],
        useGlobalSettings: false,
        safeSearch: SafeSearchConfig(
          enabled: true,
          google: true,
          bing: false,
          youtube: false,
        ),
      );
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<bool>(
                builder: (_) => const ClientEditPage(client: existing),
              ),
            ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();
      expect(ds.saved?.safeSearch?.google, isTrue);
      expect(ds.saved?.safeSearch?.bing, isFalse);
      expect(ds.saved?.safeSearch?.youtube, isFalse);
    },
  );

  for (final page in [
    const ClientsPage(),
    const DnsRewritesPage(),
    const BlockedServicesPage(),
  ]) {
    testWidgets('clear resets the visible search in ${page.runtimeType}', (
      tester,
    ) async {
      await showPage(tester, page);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'example');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
    });
  }
  testWidgets('service toggles and schedule edits wait for the pending write', (
    tester,
  ) async {
    final ds = _Management();
    await showPage(tester, const BlockedServicesPage(), source: ds);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.tap(find.byType(Switch).at(1), warnIfMissed: false);
    await tester.pump();
    expect(ds.calls, 1);
    expect(
      tester
          .widget<IconButton>(
            find
                .widgetWithIcon(IconButton, Icons.calendar_month_outlined)
                .first,
          )
          .onPressed,
      isNull,
    );
    ds.pending.complete();
    await tester.pumpAndSettle();
  });
  testWidgets('rewrite addition waits for successful initial read', (
    tester,
  ) async {
    final ds = _Management()..delayRead = true;
    await showPage(tester, const DnsRewritesPage(), source: ds);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    ds.pending.complete();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNotNull,
    );
  });
  testWidgets('rewrite toggle locks deletion and refetches a lost response', (
    tester,
  ) async {
    final ds = _Management();
    await showPage(tester, const DnsRewritesPage(), source: ds);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.delete_outline).first,
          )
          .onPressed,
      isNull,
    );
    ds.pending.complete();
    await tester.pumpAndSettle();
    expect(ds.reads, 2);
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
  });
  testWidgets('filter writes cannot overlap across rows', (tester) async {
    final ds = _Management();
    await showPage(tester, const FiltersPage(), source: ds);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.tap(find.byType(Switch).at(1), warnIfMissed: false);
    await tester.pump();
    expect(ds.calls, 1);
    ds.pending.complete();
    await tester.pumpAndSettle();
  });
  testWidgets('client deletion disables further mutations until it settles', (
    tester,
  ) async {
    final ds = _Management();
    await showPage(tester, const ClientsPage(), source: ds);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pump();
    expect(ds.calls, 1);
    expect(
      tester
          .widget<FloatingActionButton>(find.byType(FloatingActionButton))
          .onPressed,
      isNull,
    );
    ds.pending.complete();
    await tester.pumpAndSettle();
  });
  for (final rewrite in [true, false]) {
    testWidgets(
      'submit ${rewrite ? 'rewrite' : 'filter'} dialog safely and add only once',
      (tester) async {
        final ds = _Management();
        await showPage(
          tester,
          rewrite ? const DnsRewritesPage() : const FiltersPage(),
          source: ds,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, 'added.test');
        await tester.enterText(
          find.byType(TextFormField).last,
          rewrite ? '192.0.2.1' : 'https://example.test/filters',
        );
        await tester.tap(find.text('Add'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('added.test'), findsOneWidget);
      },
    );
  }
  testWidgets('new Safe Search clients enable providers', (tester) async {
    final ds = _Management();
    await showPage(
      tester,
      const Scaffold(),
      source: ds,
      size: const Size(720, 1600),
    );
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<bool>(builder: (_) => const ClientEditPage()),
          ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Family');
    await tester.enterText(find.byType(TextFormField).last, '192.0.2.5');
    await tester.tap(find.text('Use Global Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Safe Search'));
    await tester.pump();
    await tester.tap(find.text('Create Client'));
    await tester.pumpAndSettle();
    final config = ds.saved!.safeSearch!;
    expect(config.enabled, isTrue);
    expect([
      config.bing,
      config.duckduckgo,
      config.ecosia,
      config.google,
      config.pixabay,
      config.yandex,
      config.youtube,
    ], everyElement(isTrue));
  });
  testWidgets(
    'file-backed upstream diagnostics explain why testing is disabled',
    (tester) async {
      await showPage(
        tester,
        const DnsToolsPage(),
        source: _Management(),
        size: const Size(600, 1500),
      );
      await tester.pumpAndSettle();
      expect(find.text('/etc/dns.conf'), findsOneWidget);
      expect(find.text('1.1.1.1'), findsNothing);
      expect(
        tester
            .widget<ListTile>(
              find.widgetWithText(ListTile, 'Test upstream DNS servers'),
            )
            .onTap,
        isNull,
      );
    },
  );
  testWidgets('an allowed period can end at midnight', (tester) async {
    await showPage(
      tester,
      const BlockedServicesSchedulePage(
        schedule: Schedule(sun: DayRange(start: 0, end: 61200000)),
      ),
    );
    await tester.tap(find.text('End 17:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End of day (24:00)'));
    await tester.pumpAndSettle();
    expect(find.text('00:00–24:00'), findsOneWidget);
  });
}
