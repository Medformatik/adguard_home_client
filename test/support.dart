import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/main.dart' as app;
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AdGuardHome demo() =>
    AdGuardHome(host: 'demo.demo.demo', username: 'demo', password: 'demo');

Future<void> showPage(
  WidgetTester tester,
  Widget page, {
  DataSource? source,
  Size? size,
}) async {
  app.dataSource = source ?? SingleDataSource(demo());
  addTearDown(() => app.dataSource = null);
  if (size != null) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pump();
}
