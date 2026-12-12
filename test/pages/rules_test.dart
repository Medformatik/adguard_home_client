import 'package:adguard_home_client/pages/custom_rules.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support.dart';

class _Offline extends SingleDataSource {
  _Offline() : super(demo());
  @override
  Future<List<String>> getUserRules() async => throw Exception('offline');
}

void main() {
  testWidgets('a failed rules read never offers Save', (tester) async {
    await showPage(tester, const CustomRulesPage(), source: _Offline());
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Save'), findsNothing);
  });
  testWidgets('emptying the rules needs confirmation and sends an empty list', (
    tester,
  ) async {
    final client = demo();
    await showPage(
      tester,
      const CustomRulesPage(),
      source: SingleDataSource(client),
    );
    await tester.enterText(find.byType(TextFormField), ' \n');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(client.demoUserRules, isNotEmpty);
    await tester.tap(find.text('Delete all'));
    await tester.pumpAndSettle();
    expect(client.demoUserRules, isEmpty);
  });
  testWidgets('saving stale rules protects concurrent edits', (tester) async {
    final client = demo();
    await showPage(
      tester,
      const CustomRulesPage(),
      source: SingleDataSource(client),
    );
    client.demoUserRules.add('||keep.example^');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(client.demoUserRules.last, '||keep.example^');
  });
}
