import 'dart:typed_data';

import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/pages/settings.dart';
import 'package:adguard_home_client/utils/init.dart';
import 'package:adguard_home_client/utils/instances.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

Instance server(String id, {String host = 'demo.demo.demo'}) =>
    Instance(id: id, name: id, host: host, port: 3000, username: 'demo');
Future<void> configure(String id, {String host = 'demo.demo.demo'}) async {
  await Instances.save(server(id, host: host));
  await Instances.setPassword(id, 'demo');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Box settings;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    settings = await Hive.openBox('settings', bytes: Uint8List(0));
    await Hive.openBox('instances', bytes: Uint8List(0));
  });
  tearDown(() async {
    await Hive.close();
    app.dataSource = null;
    app.adGuardHome = null;
    app.activeInstanceName.value = null;
  });
  test('failed switch retains the live client, selected id and name', () async {
    await configure('first');
    await configure('other', host: 'localhost');
    expect(await initAdGuardHome(switchTo: 'first'), isTrue);
    final old = app.dataSource;
    expect(await initAdGuardHome(switchTo: 'other'), isFalse);
    expect(Instances.getActiveId(), 'first');
    expect(app.dataSource, same(old));
    expect(app.activeInstanceName.value, 'first');
  });
  test(
    'startup prepares an offline server without testing the network',
    () async {
      await configure('offline', host: 'localhost');
      await Instances.setActiveId('offline');
      expect(await initAdGuardHome(), isTrue);
      expect(app.activeInstanceName.value, 'offline');
    },
  );
  test('a malformed saved host leaves setup accessible', () async {
    await configure('bad', host: 'https://bad');
    await Instances.setActiveId('bad');
    expect(await initAdGuardHome(), isFalse);
    expect(app.dataSource, isNull);
  });
  test('deleting down to one and zero exits unified mode', () async {
    await configure('one');
    await configure('two');
    await Instances.setActiveId(Instances.unifiedId);
    await Instances.delete('two');
    expect(Instances.getActiveId(), 'one');
    await Instances.delete('one');
    expect(Instances.getActiveId(), isNull);
  });
  for (final migrated in [false, true]) {
    test(
      'legacy cleanup after migration (previously migrated: $migrated)',
      () async {
        const secure = FlutterSecureStorage();
        await secure.write(key: 'password', value: 'legacy');
        await settings.putAll({
          'host': 'localhost',
          'username': 'admin',
          'port': 3000,
          'tls': false,
          'verifySsl': true,
          'migratedToMultiInstance': migrated,
        });
        await Instances.migrateLegacy();
        await Instances.migrateLegacy();
        if (!migrated) {
          final id = Instances.list().single.id;
          expect(await Instances.getPassword(id), 'legacy');
          await Instances.delete(id);
        }
        expect(Instances.list(), isEmpty);
        expect(await secure.read(key: 'password'), isNull);
        expect(
          settings.keys.toSet().intersection({
            'host',
            'username',
            'port',
            'tls',
            'verifySsl',
          }),
          isEmpty,
        );
      },
    );
  }
  testWidgets('missing password can be replaced, Save disabled until read', (
    tester,
  ) async {
    await Instances.save(server('one'));
    await tester.pumpWidget(
      const MaterialApp(home: InstanceEditPage(id: 'one')),
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Password'), findsOneWidget);
  });
  testWidgets('no management shortcuts before setup', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    expect(
      tester
          .widget<ListTile>(
            find.widgetWithText(ListTile, 'Privacy & Retention'),
          )
          .onTap,
      isNull,
    );
  });
}
