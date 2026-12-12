import 'dart:async';
import 'package:adguard_home_client/interface/querylog.dart';
import 'package:adguard_home_client/pages/querylog.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support.dart';

class _Queries extends SingleDataSource {
  _Queries() : super(demo());
  final pending = Completer<QueryLogBatch>();
  @override
  Future<QueryLogBatch> queryLog({
    int limit = 100,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
    QueryLogCursor? cursor,
    String? source,
  }) async {
    if (reasonFilter == QueryLogReasonFilter.all) return pending.future;
    return super.queryLog(reasonFilter: reasonFilter);
  }
}

void main() {
  testWidgets('a slow previous request cannot replace a filtered log', (
    tester,
  ) async {
    final source = _Queries();
    await showPage(tester, const QueryLogPage(), source: source);
    await tester.tap(find.text('Blocked'));
    await tester.pumpAndSettle();
    expect(find.text('doubleclick.net'), findsOneWidget);
    source.pending.complete(const QueryLogBatch(entries: []));
    await tester.pumpAndSettle();
    expect(find.text('doubleclick.net'), findsOneWidget);
  });
  testWidgets(
    'same-name instances stay distinct, rule actions affect only the origin',
    (tester) async {
      final first = demo();
      final second = demo();
      final ds = UnifiedDataSource([first, second], ['Home', 'Home']);
      await showPage(tester, const QueryLogPage(), source: ds);
      await tester.pumpAndSettle();
      expect(find.text('doubleclick.net'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Filter by instance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('doubleclick.net'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unblock Domain'));
      await tester.pumpAndSettle();
      expect(first.demoUserRules, contains('||doubleclick.net^'));
      expect(second.demoUserRules, isNot(contains('||doubleclick.net^')));
    },
  );
}
