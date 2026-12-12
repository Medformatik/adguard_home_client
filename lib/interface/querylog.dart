import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/generated_api/export.dart';

enum QueryLogReasonFilter { all, allowed, blocked, rewritten }

extension QueryLogReasonFilterValues on QueryLogReasonFilter {
  List<FilteringReason>? get apiReasons => switch (this) {
    QueryLogReasonFilter.all => null,
    QueryLogReasonFilter.allowed => const [
      FilteringReason.notFilteredNotFound,
      FilteringReason.notFilteredWhiteList,
      FilteringReason.notFilteredError,
    ],
    QueryLogReasonFilter.blocked => const [
      FilteringReason.filteredBlackList,
      FilteringReason.filteredSafeBrowsing,
      FilteringReason.filteredParental,
      FilteringReason.filteredInvalid,
      FilteringReason.filteredSafeSearch,
      FilteringReason.filteredBlockedService,
    ],
    QueryLogReasonFilter.rewritten => const [
      FilteringReason.rewrite,
      FilteringReason.rewriteEtcHosts,
      FilteringReason.rewriteRule,
    ],
  };
}

class QueryLogCursor {
  const QueryLogCursor(this.bySource);

  /// Missing = not yet consumed, null = exhausted, timestamp = resume here.
  final Map<String, String?> bySource;
}

class QueryLogBatch {
  const QueryLogBatch({
    required this.entries,
    this.nextCursor,
    this.unavailable = const [],
  });
  final List<String> unavailable;

  final List<QueryLogEntry> entries;
  final QueryLogCursor? nextCursor;
}

class QueryLogEntry {
  final DateTime time;
  final String client;
  final String question;
  final String questionType;
  final String reason;
  final int elapsedMs;
  final String? rule;
  final List<String> answers;

  /// Set by [UnifiedDataSource] to identify the originating instance.
  /// Null for single-instance views.
  final String? source;
  final String? sourceId;
  final String? rawTime;
  final String? domain;

  String get timestamp => rawTime ?? time.toUtc().toIso8601String();
  String get ruleDomain => domain ?? question;
  bool get rewritten => reason.startsWith('Rewrite');
  String get status {
    if (blocked) return 'Blocked';
    if (rewritten) return 'Rewritten';
    return switch (reason) {
      'NotFilteredNotFound' ||
      'NotFilteredWhiteList' ||
      'NotFilteredAllowList' => 'Allowed',
      'NotFilteredError' => 'Error',
      _ => 'Unknown',
    };
  }

  QueryLogEntry fromSource(String id, String label) => QueryLogEntry(
    time: time,
    rawTime: rawTime,
    client: client,
    question: question,
    domain: domain,
    questionType: questionType,
    reason: reason,
    elapsedMs: elapsedMs,
    rule: rule,
    answers: answers,
    source: label,
    sourceId: id,
  );

  QueryLogEntry({
    required this.time,
    required this.client,
    required this.question,
    required this.questionType,
    required this.reason,
    required this.elapsedMs,
    required this.rule,
    required this.answers,
    this.source,
    this.sourceId,
    this.rawTime,
    this.domain,
  });

  bool get blocked => reason.startsWith('Filtered');

  factory QueryLogEntry.fromJson(Map<String, dynamic> j) {
    final question = (j['question'] as Map?) ?? const {};
    final answerList = (j['answer'] as List?) ?? const [];
    final rules = j['rules'];
    final first = rules is List ? rules.firstOrNull : null;
    final domain = (question['name'] ?? '').toString();
    final display = question['unicode_name']?.toString();
    return QueryLogEntry(
      rawTime: j['time']?.toString(),
      domain: domain,
      time:
          DateTime.tryParse(j['time']?.toString() ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      client: (j['client'] ?? '').toString(),
      question: display?.isNotEmpty == true ? display! : domain,
      questionType: (question['type'] ?? '').toString(),
      reason: (j['reason'] ?? '').toString(),
      elapsedMs: _parseElapsedMs(j['elapsedMs']),
      rule: ((first is Map ? first['text'] : null) ?? j['rule'])?.toString(),
      answers: [
        for (final a in answerList)
          if (a is Map && a['value'] != null) a['value'].toString(),
      ],
    );
  }

  static int _parseElapsedMs(dynamic value) {
    if (value == null) return 0;
    final parsed = double.tryParse(value.toString());
    return parsed == null || !parsed.isFinite ? 0 : parsed.round();
  }
}

class AdGuardHomeQueryLog {
  final AdGuardHome _adGuardHome;
  AdGuardHomeQueryLog(this._adGuardHome);

  Future<QueryLogBatch> recent({
    int limit = 100,
    String? olderThan,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
  }) async {
    if (_adGuardHome.isDemo) {
      final params = <String, String>{'limit': '$limit'};
      if (search != null && search.isNotEmpty) params['search'] = search;
      final response = await _adGuardHome.request('querylog', params: params);
      final raw = (response['data'] as List?) ?? const [];
      final allEntries =
          [
                for (final item in raw)
                  if (item is Map)
                    QueryLogEntry.fromJson(Map<String, dynamic>.from(item)),
              ]
              .where((entry) {
                final reasons = reasonFilter.apiReasons;
                return reasons == null ||
                    reasons.any((reason) => reason.json == entry.reason);
              })
              .where((entry) {
                final cursor = DateTime.tryParse(olderThan ?? '');
                return cursor == null || entry.time.isBefore(cursor);
              })
              .toList();
      final entries = allEntries.take(limit).toList();
      return QueryLogBatch(
        entries: entries,
        nextCursor: allEntries.length > entries.length && entries.isNotEmpty
            ? QueryLogCursor({'': entries.last.time.toUtc().toIso8601String()})
            : null,
      );
    }

    // The generated enum discards new server reasons. Keep wire values and
    // the original nanosecond timestamp (DateTime truncates to microseconds).
    var cursor = olderThan;
    for (var scan = 0; ; scan++) {
      final response = await _adGuardHome.request(
        'querylog',
        params: {
          'limit': limit,
          if (cursor != null) 'older_than': cursor,
          if (search != null && search.isNotEmpty) 'search': search,
          if (reasonFilter.apiReasons case final reasons?)
            'reason': [for (final reason in reasons) reason.json],
        },
      );
      final entries = [
        for (final item in response['data'] as List? ?? const [])
          if (item is Map<String, dynamic>) QueryLogEntry.fromJson(item),
      ];
      final oldest = response['oldest']?.toString();
      final next = oldest != null && _advances(oldest, cursor) ? oldest : null;
      // A server-side scan limit can produce an empty page with a cursor.
      // Bound automatic scans and let the user continue manually afterwards.
      if (entries.isNotEmpty || next == null || scan >= 2) {
        return QueryLogBatch(
          entries: entries,
          nextCursor: next == null ? null : QueryLogCursor({'': next}),
        );
      }
      cursor = next;
    }
  }

  static bool _advances(String next, String? previous) {
    final time = DateTime.tryParse(next);
    if (time == null || time.year <= 1) return false;
    if (previous == null) return true;
    return compareQueryTimes(next, previous) < 0;
  }

  Future<GetQueryLogConfigResponse> config() async {
    if (_adGuardHome.isDemo) {
      return const GetQueryLogConfigResponse(
        enabled: true,
        interval: 604800000,
        anonymizeClientIp: false,
        ignored: [],
        ignoredEnabled: false,
      );
    }
    return _adGuardHome.restClient.log.getQueryLogConfig();
  }

  Future<void> updateConfig(GetQueryLogConfigResponse config) async {
    if (_adGuardHome.isDemo) return;
    await _adGuardHome.restClient.log.putQueryLogConfig(body: config);
  }

  Future<void> clear() async {
    if (_adGuardHome.isDemo) return;
    await _adGuardHome.restClient.log.querylogClear();
  }
}

/// Compare RFC3339 timestamps without losing the sub-microsecond suffix.
int compareQueryTimes(String a, String b) {
  final left = DateTime.tryParse(a);
  final right = DateTime.tryParse(b);
  if (left == null || right == null) return a.compareTo(b);
  final delta = left.compareTo(right);
  if (delta != 0) return delta;
  String nanos(String stamp) =>
      (RegExp(r'\.(\d+)').firstMatch(stamp)?.group(1) ?? '').padRight(9, '0');
  return nanos(a).compareTo(nanos(b));
}
