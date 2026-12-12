import 'dart:async';

import 'package:adguard_home_client/interface/querylog.dart';
import 'package:adguard_home_client/pages/querylog.dart';
import 'package:adguard_home_client/utils/datasource.dart';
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

class _Older extends SingleDataSource {
  _Older() : super(demo());
  int attempts = 0;
  @override
  Future<QueryLogBatch> queryLog({
    int limit = 100,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
    QueryLogCursor? cursor,
    String? source,
  }) async {
    if (cursor == null) {
      return const QueryLogBatch(
        entries: [],
        nextCursor: QueryLogCursor({'0': '2026-01-04T00:00:00Z'}),
      );
    }
    if (++attempts == 1) throw StateError('offline');
    return QueryLogBatch(
      entries: [
        for (final type in ['A', 'AAAA'])
          QueryLogEntry.fromJson({
            'time': '2026-01-03T00:00:00Z',
            'question': {'type': type, 'name': 'example.test'},
          }),
      ],
    );
  }
}

void main() {
  testWidgets(
    'older queries remain retryable after an empty scan and a failed fetch',
    (tester) async {
      final ds = _Older();
      await showPage(tester, const QueryLogPage(), source: ds);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Load older queries'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Could not load older queries'),
        findsOneWidget,
      );
      await tester.tap(find.text('Load older queries'));
      await tester.pumpAndSettle();
      expect(find.text('example.test'), findsNWidgets(2));
      expect(find.text('Load older queries'), findsNothing);
    },
  );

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
      // CheckedPopupMenuItem handles taps above its IgnorePointer label.
      await tester.tapAt(tester.getCenter(find.text('Home (2)')));
      await tester.pumpAndSettle();
      expect(find.text('doubleclick.net'), findsOneWidget);
      await tester.tap(find.text('doubleclick.net'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unblock Domain'));
      await tester.pumpAndSettle();
      expect(first.demoUserRules, contains('||doubleclick.net^'));
      expect(second.demoUserRules, isNot(contains('||doubleclick.net^')));
    },
  );
}
