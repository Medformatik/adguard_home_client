import 'dart:convert';
import 'dart:io';
import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';

Future<AdGuardHome> _stats(int Function() hours, {List<Uri>? requests}) async {
  final server = await HttpServer.bind('127.0.0.1', 0);
  addTearDown(() => server.close(force: true));
  server.listen((r) async {
    requests?.add(r.uri);
    final interval = hours() * 3600000;
    final recent =
        int.tryParse(r.uri.queryParameters['recent'] ?? '') ?? interval;
    final hourly = recent <= 604800000;
    if (interval <= 0) r.response.statusCode = 503;
    r.response.headers.contentType = ContentType.json;
    r.response.write(
      jsonEncode(
        r.uri.path.endsWith('/config')
            ? {'interval': interval, 'enabled': true, 'ignored': []}
            : {
                'time_units': hourly ? 'hours' : 'days',
                'num_dns_queries': 5,
                'dns_queries': List.filled(
                  recent ~/ (hourly ? 3600000 : 86400000),
                  1,
                ),
              },
      ),
    );
    await r.response.close();
  });
  final client = AdGuardHome(host: '127.0.0.1', port: server.port);
  addTearDown(client.close);
  return client;
}

void main() {
  test(
    'stats configuration retries after failure and reflects external changes',
    () async {
      var h = 0;
      final client = await _stats(() => h);
      await expectLater(client.stats.config(), throwsException);
      h = 6;
      expect((await client.stats.config()).interval, 21600000);
      h = 24;
      expect((await client.stats.config()).interval, 86400000);
    },
  );
  test('six-hour retention survives snapshot creation', () async {
    final client = await _stats(() => 6);
    expect((await client.stats.snapshot()).period, 0.25);
  });
  test(
    'unified requests a common lookback before combining hourly and daily servers',
    () async {
      final requests = <Uri>[];
      final ds = UnifiedDataSource(
        [await _stats(() => 6), await _stats(() => 720, requests: requests)],
        ['Short', 'Long'],
      );
      final stats = await ds.snapshot();
      expect(requests.last.queryParameters['recent'], '21600000');
      expect(stats.dnsQueriesSeries, [2, 2, 2, 2, 2, 2]);
      expect(stats.period, 0.25);
    },
  );
  test('an offline server leaves healthy statistics available', () async {
    final ds = UnifiedDataSource(
      [await _stats(() => 0), await _stats(() => 24)],
      ['Offline', 'Good'],
    );
    final partial = await ds.snapshot();
    expect(partial.dnsQueries, 5);
    expect(partial.unavailable, ['Offline']);
  });
}
