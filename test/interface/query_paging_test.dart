import 'dart:convert';
import 'dart:io';

import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/interface/querylog.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

Future<AdGuardHome> _serve(Object? Function(Uri) response) async {
  final server = await HttpServer.bind('127.0.0.1', 0);
  addTearDown(() => server.close(force: true));
  server.listen((r) async {
    final payload = response(r.uri);
    if (payload == null) r.response.statusCode = 503;
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(payload));
    await r.response.close();
  });
  final client = AdGuardHome(host: '127.0.0.1', port: server.port);
  addTearDown(client.close);
  return client;
}

Map<String, dynamic> _item(String time) => {
  'time': time,
  'question': {
    'name': 'xn--bcher-kva.example',
    'unicode_name': 'bücher.example',
    'type': 'A',
  },
  'rules': [
    {'text': '||example^'},
  ],
  'reason': 'FilteredFutureReason',
  'elapsedMs': '2.3',
};

void main() {
  test(
    'live log preserves future reasons and follows empty scan windows',
    () async {
      final requests = <Uri>[];
      final client = await _serve((uri) {
        requests.add(uri);
        return requests.length == 1
            ? {'data': [], 'oldest': '2026-02-01T12:00:00Z'}
            : {
                'data': [_item('2026-02-01T11:00:00Z')],
              };
      });
      final page = await client.queryLog.recent(
        reasonFilter: QueryLogReasonFilter.blocked,
      );
      expect(requests, hasLength(2));
      expect(
        requests.last.queryParameters['older_than'],
        '2026-02-01T12:00:00Z',
      );
      expect(
        requests.last.queryParametersAll['reason'],
        containsAll(['FilteredBlackList', 'FilteredBlockedService']),
      );
      expect(page.entries.single.blocked, isTrue);
      expect(page.entries.single.reason, 'FilteredFutureReason');
      expect(page.entries.single.question, 'bücher.example');
      expect(page.entries.single.rule, '||example^');
    },
  );
  test('repeated server cursor terminates the scan', () async {
    var calls = 0;
    final client = await _serve((uri) {
      calls++;
      return {'data': [], 'oldest': '2026-01-03T00:00:00Z'};
    });
    expect((await client.queryLog.recent()).nextCursor, isNull);
    expect(calls, 2);
  });
  test('unified pagination never restarts an exhausted server', () async {
    final calls = [0, 0];
    final clients = [
      for (var i = 0; i < 2; i++)
        await _serve((uri) {
          calls[i]++;
          final data = uri.queryParameters.containsKey('older_than')
              ? []
              : [
                  for (var j = 0; j < 100; j++)
                    _item(
                      DateTime.utc(
                        2026,
                        1,
                        3 - i,
                        0,
                        0,
                        100 - j,
                      ).toIso8601String(),
                    ),
                ];
          return {
            'data': data,
            if (data.isNotEmpty) 'oldest': data.last['time'],
          };
        }),
    ];
    final ds = UnifiedDataSource(clients, ['A', 'B']);
    final first = await ds.queryLog();
    expect(first.entries.length, 100);
    final second = await ds.queryLog(cursor: first.nextCursor);
    expect(second.entries.length, 100);
    expect(second.entries.first.source, 'B');
    final end = await ds.queryLog(cursor: second.nextCursor);
    expect(end.entries, isEmpty);
    expect(end.nextCursor, isNull);
    expect(calls, [2, 3]);
  });
  test(
    'partly consumed terminal page preserves the nanosecond boundary',
    () async {
      const stamp = '2026-01-03T12:00:00.123456789Z';
      final left = await _serve(
        (uri) => {
          'data': [_item('2026-01-03T13:00:00Z')],
        },
      );
      final right = await _serve(
        (uri) => {
          'data': [_item(stamp), _item('2026-01-03T11:00:00Z')],
        },
      );
      final ds = UnifiedDataSource([left, right], ['A', 'B']);
      final page = await ds.queryLog(limit: 2);
      expect(page.nextCursor?.bySource.values, contains(stamp));
    },
  );
  test('a server failure leaves reachable log entries visible', () async {
    final bad = await _serve((uri) => null);
    final ds = UnifiedDataSource([bad, demo()], ['Bad', 'Good']);
    final page = await ds.queryLog();
    expect(page.entries, isNotEmpty);
    expect(page.entries.first.source, 'Good');
  });
  test('unscoped rule writes are refused in Unified', () async {
    final ds = UnifiedDataSource([demo(), demo()], ['A', 'B']);
    await expectLater(ds.addUserRule('||example^'), throwsUnsupportedError);
  });
}
