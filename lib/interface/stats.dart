import 'dart:math';
import 'dart:core';

import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/generated_api/models/stats.dart';
import 'package:adguard_home_client/generated_api/models/get_stats_config_response.dart';

class AdGuardHomeStats {
  final AdGuardHome _adGuardHome;
  AdGuardHomeStats(this._adGuardHome);

  Future<GetStatsConfigResponse> config() => _adGuardHome.isDemo
      ? Future.value(
          const GetStatsConfigResponse(
            enabled: true,
            interval: 7776000000,
            ignored: [],
            ignoredEnabled: false,
          ),
        )
      : _adGuardHome.restClient.stats.getStatsConfig();

  Future<void> reset() async {
    if (_adGuardHome.isDemo) return;
    await _adGuardHome.restClient.stats.statsReset();
  }

  Future<void> updateConfig(GetStatsConfigResponse config) async {
    if (_adGuardHome.isDemo) return;
    await _adGuardHome.restClient.stats.putStatsConfig(body: config);
  }

  double round(double value, int places) {
    double mod = pow(10.0, places) as double;
    return ((value * mod).round().toDouble() / mod);
  }

  Future<StatsSnapshot> snapshot({int? recent}) async {
    final interval = recent ?? (await config()).interval.toInt();
    final raw = await _adGuardHome.request(
      'stats',
      params: {if (recent != null) 'recent': recent},
    );
    final stats = Stats.fromJson(raw);
    final period = Duration(milliseconds: interval);
    final unit = switch (raw['time_units']) {
      'hours' => const Duration(hours: 1),
      'days' => const Duration(days: 1),
      null =>
        period <= const Duration(days: 7)
            ? const Duration(hours: 1)
            : const Duration(days: 1),
      _ => throw const FormatException('Unknown statistics time unit'),
    };
    if (recent != null &&
        stats.dnsQueries?.isNotEmpty == true &&
        stats.dnsQueries!.length != (interval / unit.inMilliseconds).ceil()) {
      throw const FormatException(
        'Server returned a different statistics window',
      );
    }
    // Entries use the actual domain/IP as a dynamic key.
    Map<String, T> top<T>(String key, T Function(num) convert) => {
      for (final item in raw[key] as List? ?? const [])
        if (item is Map && item.isNotEmpty && item.values.first is num)
          item.keys.first.toString(): convert(item.values.first as num),
    };
    Map<String, int> counts(String key) => top(key, (n) => n.round());
    final queries = stats.numDnsQueries ?? 0;
    final blocked = stats.numBlockedFiltering ?? 0;
    return StatsSnapshot(
      dnsQueries: queries,
      blockedFiltering: blocked,
      blockedPercentage: queries == 0 ? 0 : round(100 * blocked / queries, 2),
      replacedSafebrowsing: stats.numReplacedSafebrowsing ?? 0,
      replacedParental: stats.numReplacedParental ?? 0,
      replacedSafesearch: stats.numReplacedSafesearch ?? 0,
      avgProcessingTime: queries == 0
          ? 0
          : round((stats.avgProcessingTime ?? 0) * 1000, 2),
      lookback: period,
      bucket: unit,
      capturedAt: DateTime.now(),
      topQueriedDomains: counts('top_queried_domains'),
      topBlockedDomains: counts('top_blocked_domains'),
      topClients: counts('top_clients'),
      topUpstreamsResponses: counts('top_upstreams_responses'),
      topUpstreamsAvgTime: top('top_upstreams_avg_time', (n) => n * 1000.0),
      dnsQueriesSeries: stats.dnsQueries ?? const [],
      blockedFilteringSeries: stats.blockedFiltering ?? const [],
      replacedSafebrowsingSeries: stats.replacedSafebrowsing ?? const [],
      replacedParentalSeries: stats.replacedParental ?? const [],
    );
  }
}

class StatsSnapshot {
  final int dnsQueries;
  final int blockedFiltering;
  final double blockedPercentage;
  final int replacedSafebrowsing;
  final int replacedParental;
  final int replacedSafesearch;
  final double avgProcessingTime;
  final Duration lookback;
  final Duration bucket;
  final DateTime capturedAt;
  final List<String> unavailable;
  double get period => lookback.inMilliseconds / Duration.millisecondsPerDay;
  String get periodLabel {
    if (lookback.inHours % 24 != 0) {
      return "${lookback.inHours} ${lookback.inHours == 1 ? 'hour' : 'hours'}";
    }
    return "${lookback.inDays} ${lookback.inDays == 1 ? 'day' : 'days'}";
  }

  final Map<String, int> topQueriedDomains;
  final Map<String, int> topBlockedDomains;
  final Map<String, int> topClients;
  final Map<String, int> topUpstreamsResponses;
  final Map<String, double> topUpstreamsAvgTime;
  final List<int> dnsQueriesSeries;
  final List<int> blockedFilteringSeries;
  final List<int> replacedSafebrowsingSeries;
  final List<int> replacedParentalSeries;

  StatsSnapshot({
    required this.dnsQueries,
    required this.blockedFiltering,
    required this.blockedPercentage,
    required this.replacedSafebrowsing,
    required this.replacedParental,
    required this.replacedSafesearch,
    required this.avgProcessingTime,
    required this.lookback,
    required this.bucket,
    required this.capturedAt,
    this.unavailable = const [],
    required this.topQueriedDomains,
    required this.topBlockedDomains,
    required this.topClients,
    required this.topUpstreamsResponses,
    required this.topUpstreamsAvgTime,
    required this.dnsQueriesSeries,
    required this.blockedFilteringSeries,
    required this.replacedSafebrowsingSeries,
    required this.replacedParentalSeries,
  });
}
