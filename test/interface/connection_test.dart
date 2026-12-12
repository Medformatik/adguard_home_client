import 'dart:io';

import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('bare IPv6 works with raw and generated endpoints', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv6, 0);
    addTearDown(() => server.close(force: true));
    final paths = <String>[];
    server.listen((r) async {
      paths.add(r.uri.path);
      r.response.headers.contentType = ContentType.json;
      r.response.write('{}');
      await r.response.close();
    });
    final client = AdGuardHome(host: '::1', port: server.port);
    addTearDown(client.close);
    await client.request('stats');
    await client.successfullyConnected();
    expect(paths, ['/control/stats', '/control/status']);
  });
  test('invalid host strings cannot change the URL authority', () {
    for (final host in [
      'http://example.org',
      'some/path',
      'example.org:3000',
      'a@b',
      'local host',
      '[bad]',
      '',
    ]) {
      expect(
        () => AdGuardHome(host: host),
        throwsFormatException,
        reason: host,
      );
    }
  });
  test('raw request enforces receive timeout after connecting', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await r.response.close();
    });
    final client = AdGuardHome(
      host: '127.0.0.1',
      port: server.port,
      requestTimeout: 100,
    );
    addTearDown(client.close);
    await expectLater(
      client.request('stats'),
      throwsA(
        isA<DioException>().having(
          (e) => e.type,
          'type',
          DioExceptionType.receiveTimeout,
        ),
      ),
    );
  });
}
