import 'dart:convert';
import 'dart:io';

import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

void main() {
  test('refresh requests both filter types in sequence', () async {
    final requests = <Object?>[];
    final server = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) async {
      final text = await utf8.decoder.bind(r).join();
      requests.add(text.isEmpty ? null : jsonDecode(text)['whitelist']);
      r.response.headers.contentType = ContentType.json;
      r.response.write('{"updated":1}');
      await r.response.close();
    });
    final client = AdGuardHome(host: '127.0.0.1', port: server.port);
    addTearDown(client.close);
    await client.filtering.refreshFilters();
    expect(requests, [false, true]);
  });
  test('diagnostics refuse inline resolvers shadowed by a file', () async {
    await expectLater(
      demo().dns.testUpstreams(
        const GetDnsInfoResponse(
          upstreamDnsFile: '/etc/dns.conf',
          upstreamDns: ['1.1.1.1'],
        ),
      ),
      throwsUnsupportedError,
    );
  });
  test('demo rewrite reads never alias mutable storage', () async {
    final client = demo();
    final initial = await client.rewrite.getRewrites();
    final count = initial.length;
    await client.rewrite.addRewrite('mine.test', '192.0.2.1');
    expect(initial.length, count);
    expect((await client.rewrite.getRewrites()).length, count + 1);
    expect((await demo().rewrite.getRewrites()).length, count);
  });
  test('demo client reads never alias mutable storage', () async {
    final client = demo();
    final initial = await client.clientsHandler.getClients();
    final count = initial.clients!.length;
    await client.clientsHandler.addClient(
      const Client(name: 'Test', ids: ['192.0.2.1']),
    );
    expect(initial.clients!.length, count);
    expect((await demo().clientsHandler.getClients()).clients!.length, count);
  });
}
