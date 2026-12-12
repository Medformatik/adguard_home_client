import 'dart:math';

import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/interface/blocked_services.dart';
import 'package:adguard_home_client/interface/querylog.dart';
import 'package:adguard_home_client/interface/stats.dart';
import 'package:adguard_home_client/generated_api/export.dart'
    hide BlockedService;

/// State for toggles. [mixed] is only produced by [UnifiedDataSource]
/// when underlying instances disagree. [loading] is the initial state.
enum ToggleState { loading, on, off, mixed, unavailable }

extension ToggleStateX on ToggleState {
  bool get isOn => this == ToggleState.on;
  bool get isOff => this == ToggleState.off;
  bool get isMixed => this == ToggleState.mixed;
  bool get isLoading => this == ToggleState.loading;
  bool get isReady => isOn || isOff;
  bool? get asBool => isOn ? true : (isOff ? false : null);
}

ToggleState toggleStateFromBools(Iterable<bool> values) {
  final list = values.toList();
  if (list.isEmpty) return ToggleState.off;
  if (list.every((v) => v)) return ToggleState.on;
  if (list.every((v) => !v)) return ToggleState.off;
  return ToggleState.mixed;
}

class UnavailableServers implements Exception {
  const UnavailableServers(this.names);
  final List<String> names;
  @override
  String toString() => 'Unavailable: ${names.join(", ")}';
}

class ProtectionSummary {
  const ProtectionSummary({required this.state, this.remaining});

  final ToggleState state;
  final Duration? remaining;
}

abstract class DataSource {
  /// True when this datasource fans out to multiple instances.
  bool get isUnified;

  /// Underlying live clients. Single → 1, unified → N (may be empty if no instances).
  List<AdGuardHome> get clients;

  /// Display names available for query-log source filtering in unified mode.
  Map<String, String> get sources;
  SingleDataSource rulesFor(QueryLogEntry entry);

  Future<StatsSnapshot> snapshot();
  Future<QueryLogBatch> queryLog({
    int limit = 100,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
    QueryLogCursor? cursor,
    String? source,
  });
  Future<String> version();

  Future<ToggleState> protectionEnabled();
  Future<ProtectionSummary> protectionSummary();
  Future<void> setProtection(bool value, {Duration? pauseFor});

  Future<ToggleState> safeBrowsingEnabled();
  Future<void> setSafeBrowsing(bool value);

  Future<ToggleState> parentalEnabled();
  Future<void> setParental(bool value);

  Future<ToggleState> safeSearchEnabled();
  Future<void> setSafeSearch(bool value);

  Future<List<String>> getUserRules();
  Future<void> setUserRules(List<String> rules);
  Future<void> addUserRule(String rule);
  Future<void> removeUserRule(String rule);

  Future<List<BlockedService>> getAvailableBlockedServices();
  Future<List<String>> getBlockedServices();
  Future<void> updateBlockedServices(List<String> serviceIds);
  Future<BlockedServicesSchedule> getBlockedServicesSchedule();
  Future<void> updateBlockedServicesSchedule(Schedule schedule);

  // --- DNS Rewrites ---
  Future<List<RewriteEntry>> getRewrites();
  Future<void> addRewrite(String domain, String answer);
  Future<void> deleteRewrite(String domain, String answer);
  Future<void> updateRewrite(RewriteEntry target, RewriteEntry update);

  // --- Filters & Blocklists ---
  Future<FilterStatus> getFilteringStatus();
  Future<void> addFilter(String name, String url, bool whitelist);
  Future<void> removeFilter(String url, bool whitelist);
  Future<void> toggleFilter(
    String url,
    String name,
    bool enabled,
    bool whitelist,
  );
  Future<void> refreshFilters();

  // --- Clients Management ---
  Future<Clients> getClients();
  Future<void> addClient(Client newClient);
  Future<void> updateClient(String originalName, Client updatedClient);
  Future<void> deleteClient(String name);

  // --- Query log and statistics configuration ---
  Future<GetQueryLogConfigResponse> getQueryLogConfig();
  Future<void> updateQueryLogConfig(GetQueryLogConfigResponse config);
  Future<void> clearQueryLog();
  Future<GetStatsConfigResponse> getStatsConfig();
  Future<void> updateStatsConfig(GetStatsConfigResponse config);
  Future<void> resetStats();

  // --- DNS diagnostics ---
  Future<GetDnsInfoResponse> getDnsInfo();
  Future<Map<String, String>> testUpstreams(GetDnsInfoResponse config);
  Future<void> clearDnsCache();
}

class SingleDataSource implements DataSource {
  final AdGuardHome client;
  SingleDataSource(this.client);

  @override
  bool get isUnified => false;

  @override
  List<AdGuardHome> get clients => [client];

  @override
  Map<String, String> get sources => const {};

  @override
  SingleDataSource rulesFor(QueryLogEntry entry) => this;

  @override
  Future<StatsSnapshot> snapshot() => client.stats.snapshot();

  @override
  Future<QueryLogBatch> queryLog({
    int limit = 100,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
    QueryLogCursor? cursor,
    String? source,
  }) async {
    final batch = await client.queryLog.recent(
      limit: limit,
      search: search,
      reasonFilter: reasonFilter,
      olderThan: cursor?.bySource['0'],
    );
    return QueryLogBatch(
      entries: batch.entries,
      nextCursor: batch.nextCursor == null
          ? null
          : QueryLogCursor({'0': batch.nextCursor!.bySource['']}),
    );
  }

  @override
  Future<String> version() => client.version();

  @override
  Future<ToggleState> protectionEnabled() async =>
      (await client.protectionEnabled()) ? ToggleState.on : ToggleState.off;

  @override
  Future<ProtectionSummary> protectionSummary() async {
    final info = await client.protectionInfo();
    return ProtectionSummary(
      state: info.enabled ? ToggleState.on : ToggleState.off,
      remaining: info.remaining,
    );
  }

  @override
  Future<void> setProtection(bool value, {Duration? pauseFor}) =>
      client.setProtection(value, pauseFor: pauseFor);

  @override
  Future<ToggleState> safeBrowsingEnabled() async =>
      (await client.safeBrowsing.enabled()) ? ToggleState.on : ToggleState.off;

  @override
  Future<void> setSafeBrowsing(bool value) =>
      value ? client.safeBrowsing.enable() : client.safeBrowsing.disable();

  @override
  Future<ToggleState> parentalEnabled() async =>
      (await client.parental.enabled()) ? ToggleState.on : ToggleState.off;

  @override
  Future<void> setParental(bool value) =>
      value ? client.parental.enable() : client.parental.disable();

  @override
  Future<ToggleState> safeSearchEnabled() async =>
      (await client.safeSearch.enabled()) ? ToggleState.on : ToggleState.off;

  @override
  Future<void> setSafeSearch(bool value) => client.safeSearch.setEnabled(value);

  @override
  Future<List<String>> getUserRules() => client.filtering.getUserRules();

  @override
  Future<void> setUserRules(List<String> rules) =>
      client.filtering.setUserRules(rules);

  @override
  Future<void> addUserRule(String rule) async {
    final rules = List.of(await getUserRules());
    if (!rules.contains(rule)) {
      rules.add(rule);
      await client.filtering.setUserRules(rules);
    }
  }

  @override
  Future<void> removeUserRule(String rule) async {
    final rules = List.of(await getUserRules());
    if (rules.contains(rule)) {
      rules.remove(rule);
      await client.filtering.setUserRules(rules);
    }
  }

  @override
  Future<List<BlockedService>> getAvailableBlockedServices() =>
      client.blockedServices.getAvailableServices();

  @override
  Future<List<String>> getBlockedServices() =>
      client.blockedServices.getBlockedServices();

  @override
  Future<void> updateBlockedServices(List<String> serviceIds) =>
      client.blockedServices.updateBlockedServices(serviceIds);

  @override
  Future<BlockedServicesSchedule> getBlockedServicesSchedule() =>
      client.blockedServices.getSchedule();

  @override
  Future<void> updateBlockedServicesSchedule(Schedule schedule) =>
      client.blockedServices.updateSchedule(schedule);

  @override
  Future<List<RewriteEntry>> getRewrites() => client.rewrite.getRewrites();

  @override
  Future<void> addRewrite(String domain, String answer) =>
      client.rewrite.addRewrite(domain, answer);

  @override
  Future<void> deleteRewrite(String domain, String answer) =>
      client.rewrite.deleteRewrite(domain, answer);

  @override
  Future<void> updateRewrite(RewriteEntry target, RewriteEntry update) =>
      client.rewrite.updateRewrite(target, update);

  @override
  Future<FilterStatus> getFilteringStatus() => client.filtering.getStatus();

  @override
  Future<void> addFilter(String name, String url, bool whitelist) =>
      client.filtering.addFilter(name, url, whitelist);

  @override
  Future<void> removeFilter(String url, bool whitelist) =>
      client.filtering.removeFilter(url, whitelist);

  @override
  Future<void> toggleFilter(
    String url,
    String name,
    bool enabled,
    bool whitelist,
  ) => client.filtering.toggleFilter(url, name, enabled, whitelist);

  @override
  Future<void> refreshFilters() => client.filtering.refreshFilters();

  @override
  Future<Clients> getClients() => client.clientsHandler.getClients();

  @override
  Future<void> addClient(Client newClient) =>
      client.clientsHandler.addClient(newClient);

  @override
  Future<void> updateClient(String originalName, Client updatedClient) =>
      client.clientsHandler.updateClient(originalName, updatedClient);

  @override
  Future<void> deleteClient(String name) =>
      client.clientsHandler.deleteClient(name);

  @override
  Future<GetQueryLogConfigResponse> getQueryLogConfig() =>
      client.queryLog.config();

  @override
  Future<void> updateQueryLogConfig(GetQueryLogConfigResponse config) =>
      client.queryLog.updateConfig(config);

  @override
  Future<void> clearQueryLog() => client.queryLog.clear();

  @override
  Future<GetStatsConfigResponse> getStatsConfig() => client.stats.config();

  @override
  Future<void> updateStatsConfig(GetStatsConfigResponse config) =>
      client.stats.updateConfig(config);

  @override
  Future<void> resetStats() => client.stats.reset();

  @override
  Future<GetDnsInfoResponse> getDnsInfo() => client.dns.info();

  @override
  Future<Map<String, String>> testUpstreams(GetDnsInfoResponse config) =>
      client.dns.testUpstreams(config);

  @override
  Future<void> clearDnsCache() => client.dns.clearCache();
}

class UnifiedDataSource implements DataSource {
  @override
  final List<AdGuardHome> clients;

  /// Per-instance display names, parallel to [clients]. Used to tag query log entries.
  final List<String> names;

  final List<String> ids;

  UnifiedDataSource(
    this.clients,
    List<String> labels, {
    List<String>? instanceIds,
  }) : names = [
         for (var i = 0; i < labels.length; i++)
           labels.where((label) => label == labels[i]).length == 1
               ? labels[i]
               : '${labels[i]} (${i + 1})',
       ],
       ids =
           instanceIds ??
           [for (var i = 0; i < clients.length; i++) 'server-$i'] {
    if (clients.length != names.length ||
        clients.length != ids.length ||
        ids.toSet().length != ids.length) {
      throw ArgumentError('Every server needs a unique ID and a label.');
    }
  }

  @override
  bool get isUnified => true;

  @override
  Map<String, String> get sources => Map.fromIterables(ids, names);

  @override
  SingleDataSource rulesFor(QueryLogEntry entry) {
    final i = ids.indexOf(entry.sourceId ?? '');
    if (i < 0) throw StateError('Unknown query source');
    return SingleDataSource(clients[i]);
  }

  Future<({Map<int, T> values, List<String> unavailable})> _read<T>(
    Iterable<int> indexes,
    Future<T> Function(int) fetch,
  ) async {
    final values = <int, T>{};
    final unavailable = <String>[];
    await Future.wait(
      indexes.map((i) async {
        try {
          values[i] = await fetch(i);
        } catch (_) {
          unavailable.add(names[i]);
        }
      }),
    );
    if (values.isEmpty && unavailable.isNotEmpty) {
      throw UnavailableServers(unavailable);
    }
    return (values: values, unavailable: unavailable);
  }

  @override
  Future<StatsSnapshot> snapshot() async {
    if (clients.isEmpty) return _emptySnapshot;
    final configs = await _read(
      clients.asMap().keys,
      (i) => clients[i].stats.config(),
    );
    const hour = Duration.millisecondsPerHour;
    final recent =
        configs.values.values.map((c) => c.interval.toInt()).reduce(min) ~/
        hour *
        hour;
    if (recent <= 0) throw StateError('Invalid statistics interval');
    final results = await _read(
      configs.values.keys,
      (i) => clients[i].stats.snapshot(recent: recent),
    );
    final snapshots = results.values.values.toList();
    if (snapshots.any((s) => s.bucket != snapshots.first.bucket)) {
      throw StateError('Incompatible statistics time units');
    }
    return _mergeSnapshots(snapshots, [
      ...configs.unavailable,
      ...results.unavailable,
    ]);
  }

  @override
  Future<QueryLogBatch> queryLog({
    int limit = 100,
    String? search,
    QueryLogReasonFilter reasonFilter = QueryLogReasonFilter.all,
    QueryLogCursor? cursor,
    String? source,
  }) async {
    final previous = cursor?.bySource ?? const <String, String?>{};
    // Only the ID is used by the UI. Accept a unique display name for
    // callers of the legacy, name-based filter.
    final selected = source == null || ids.contains(source)
        ? source
        : names.where((name) => name == source).length == 1
        ? ids[names.indexOf(source)]
        : null;
    if (source != null && selected == null) {
      throw ArgumentError('Unknown query source');
    }
    final indexes = [
      for (int i = 0; i < clients.length; i++)
        if ((selected == null || ids[i] == selected) &&
            (!previous.containsKey(ids[i]) || previous[ids[i]] != null))
          i,
    ];
    final result = await _read(
      indexes,
      (i) => clients[i].queryLog.recent(
        limit: limit,
        search: search,
        reasonFilter: reasonFilter,
        olderThan: previous[ids[i]],
      ),
    );
    final merged = [
      for (final i in indexes)
        for (final entry
            in result.values[i]?.entries ?? const <QueryLogEntry>[])
          entry.fromSource(ids[i], names[i]),
    ]..sort((a, b) => compareQueryTimes(b.timestamp, a.timestamp));
    if (merged.length > limit) merged.removeRange(limit, merged.length);
    final next = {...previous};
    for (final item in result.values.entries) {
      final id = ids[item.key];
      final batch = item.value;
      final consumed = merged.where((entry) => entry.sourceId == id);
      if (consumed.length == batch.entries.length) {
        next[id] = batch.nextCursor?.bySource[''];
      } else if (consumed.isNotEmpty) {
        next[id] = consumed.last.timestamp;
      }
      // A completely clipped page keeps its prior cursor (including absent).
    }
    final hasMore = indexes.any(
      (i) => !next.containsKey(ids[i]) || next[ids[i]] != null,
    );
    return QueryLogBatch(
      entries: merged,
      nextCursor: hasMore ? QueryLogCursor(next) : null,
      unavailable: result.unavailable,
    );
  }

  @override
  Future<String> version() async {
    if (clients.isEmpty) return 'No instances';
    return 'Unified (${clients.length} instance${clients.length == 1 ? '' : 's'})';
  }

  Future<ToggleState> _aggregate(
    Future<bool> Function(AdGuardHome) read,
  ) async {
    if (clients.isEmpty) return ToggleState.off;
    final result = await _read(clients.asMap().keys, (i) => read(clients[i]));
    if (result.unavailable.isNotEmpty) {
      throw UnavailableServers(result.unavailable);
    }
    return toggleStateFromBools(result.values.values);
  }

  Future<void> _fanOut(Future<void> Function(AdGuardHome) write) async {
    final failed = <String>[];
    await Future.wait(
      clients.asMap().entries.map((item) async {
        try {
          await write(item.value);
        } catch (_) {
          failed.add(names[item.key]);
        }
      }),
    );
    if (failed.isNotEmpty) throw UnavailableServers(failed);
  }

  @override
  Future<ToggleState> protectionEnabled() =>
      _aggregate((c) => c.protectionEnabled());

  @override
  Future<ProtectionSummary> protectionSummary() async {
    if (clients.isEmpty) {
      return const ProtectionSummary(state: ToggleState.off);
    }
    final result = await _read(
      clients.asMap().keys,
      (i) => clients[i].protectionInfo(),
    );
    if (result.unavailable.isNotEmpty) {
      throw UnavailableServers(result.unavailable);
    }
    final infos = result.values.values;
    final state = toggleStateFromBools(infos.map((info) => info.enabled));
    final durations = infos
        .map((info) => info.remaining)
        .whereType<Duration>()
        .toList();
    final remaining = durations.isNotEmpty
        ? durations.reduce((a, b) => a < b ? a : b)
        : null;
    return ProtectionSummary(state: state, remaining: remaining);
  }

  @override
  Future<void> setProtection(bool value, {Duration? pauseFor}) =>
      _fanOut((c) => c.setProtection(value, pauseFor: pauseFor));

  @override
  Future<ToggleState> safeBrowsingEnabled() =>
      _aggregate((c) => c.safeBrowsing.enabled());

  @override
  Future<void> setSafeBrowsing(bool value) => _fanOut(
    (c) => value ? c.safeBrowsing.enable() : c.safeBrowsing.disable(),
  );

  @override
  Future<ToggleState> parentalEnabled() =>
      _aggregate((c) => c.parental.enabled());

  @override
  Future<void> setParental(bool value) =>
      _fanOut((c) => value ? c.parental.enable() : c.parental.disable());

  @override
  Future<ToggleState> safeSearchEnabled() =>
      _aggregate((c) => c.safeSearch.enabled());

  @override
  Future<void> setSafeSearch(bool value) =>
      _fanOut((c) => c.safeSearch.setEnabled(value));

  @override
  Future<List<String>> getUserRules() async => _configurationUnsupported();
  @override
  Future<void> setUserRules(List<String> rules) async =>
      _configurationUnsupported();
  @override
  Future<void> addUserRule(String rule) async => _configurationUnsupported();
  @override
  Future<void> removeUserRule(String rule) async => _configurationUnsupported();

  @override
  Future<List<BlockedService>> getAvailableBlockedServices() async =>
      _configurationUnsupported();
  @override
  Future<List<String>> getBlockedServices() async =>
      _configurationUnsupported();
  @override
  Future<void> updateBlockedServices(List<String> serviceIds) async =>
      _configurationUnsupported();
  @override
  Future<BlockedServicesSchedule> getBlockedServicesSchedule() async =>
      _configurationUnsupported();
  @override
  Future<void> updateBlockedServicesSchedule(Schedule schedule) async =>
      _configurationUnsupported();

  // --- DNS Rewrites ---
  @override
  Future<List<RewriteEntry>> getRewrites() async => _configurationUnsupported();
  @override
  Future<void> addRewrite(String domain, String answer) async =>
      _configurationUnsupported();
  @override
  Future<void> deleteRewrite(String domain, String answer) async =>
      _configurationUnsupported();
  @override
  Future<void> updateRewrite(RewriteEntry target, RewriteEntry update) async =>
      _configurationUnsupported();

  // --- Filters & Blocklists ---
  @override
  Future<FilterStatus> getFilteringStatus() async =>
      _configurationUnsupported();
  @override
  Future<void> addFilter(String name, String url, bool whitelist) async =>
      _configurationUnsupported();
  @override
  Future<void> removeFilter(String url, bool whitelist) async =>
      _configurationUnsupported();
  @override
  Future<void> toggleFilter(
    String url,
    String name,
    bool enabled,
    bool whitelist,
  ) async => _configurationUnsupported();
  @override
  Future<void> refreshFilters() async => _configurationUnsupported();

  // --- Clients Management ---
  @override
  Future<Clients> getClients() async => _configurationUnsupported();
  @override
  Future<void> addClient(Client newClient) async => _configurationUnsupported();
  @override
  Future<void> updateClient(String originalName, Client updatedClient) async =>
      _configurationUnsupported();
  @override
  Future<void> deleteClient(String name) async => _configurationUnsupported();

  Never _configurationUnsupported() => throw UnsupportedError(
    'Select a single instance to edit server configuration.',
  );

  @override
  Future<GetQueryLogConfigResponse> getQueryLogConfig() async =>
      _configurationUnsupported();

  @override
  Future<void> updateQueryLogConfig(GetQueryLogConfigResponse config) async =>
      _configurationUnsupported();

  @override
  Future<void> clearQueryLog() async => _configurationUnsupported();

  @override
  Future<GetStatsConfigResponse> getStatsConfig() async =>
      _configurationUnsupported();

  @override
  Future<void> updateStatsConfig(GetStatsConfigResponse config) async =>
      _configurationUnsupported();

  @override
  Future<void> resetStats() async => _configurationUnsupported();

  @override
  Future<GetDnsInfoResponse> getDnsInfo() async => _configurationUnsupported();

  @override
  Future<Map<String, String>> testUpstreams(GetDnsInfoResponse config) async =>
      _configurationUnsupported();

  @override
  Future<void> clearDnsCache() async => _configurationUnsupported();
}

StatsSnapshot _mergeSnapshots(
  List<StatsSnapshot> snaps,
  List<String> unavailable,
) {
  if (snaps.isEmpty) return _emptySnapshot;

  int sumInt(int Function(StatsSnapshot) f) =>
      snaps.fold<int>(0, (a, s) => a + f(s));
  Map<String, int> mergeMap(Map<String, int> Function(StatsSnapshot) f) {
    final merged = <String, int>{};
    for (final s in snaps) {
      f(s).forEach((k, v) => merged[k] = (merged[k] ?? 0) + v);
    }
    final entries = merged.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }

  Map<String, double> mergeUpstreamLatency() {
    final weightedSums = <String, double>{};
    final responseCounts = <String, int>{};
    for (final snapshot in snaps) {
      for (final entry in snapshot.topUpstreamsAvgTime.entries) {
        final count = snapshot.topUpstreamsResponses[entry.key] ?? 0;
        if (count <= 0) continue;
        weightedSums[entry.key] =
            (weightedSums[entry.key] ?? 0) + entry.value * count;
        responseCounts[entry.key] = (responseCounts[entry.key] ?? 0) + count;
      }
    }
    final entries = weightedSums.entries.map((entry) {
      return MapEntry(entry.key, entry.value / responseCounts[entry.key]!);
    }).toList()..sort((a, b) => b.value.compareTo(a.value));
    return Map.fromEntries(entries);
  }

  List<int> zipSum(List<int> Function(StatsSnapshot) f) {
    final all = snaps.map(f).toList();
    if (all.isEmpty) return [];
    final maxLen = all.map((s) => s.length).reduce(max);
    final result = List<int>.filled(maxLen, 0);
    for (final list in all) {
      final offset = maxLen - list.length;
      for (int i = 0; i < list.length; i++) {
        result[offset + i] += list[i];
      }
    }
    return result;
  }

  final totalQueries = sumInt((s) => s.dnsQueries);
  final totalBlocked = sumInt((s) => s.blockedFiltering);
  final blockedPct = totalQueries > 0
      ? double.parse((totalBlocked / totalQueries * 100).toStringAsFixed(2))
      : 0.0;
  final weightedAvg = totalQueries > 0
      ? double.parse(
          (snaps.fold<double>(
                    0,
                    (a, s) => a + s.avgProcessingTime * s.dnsQueries,
                  ) /
                  totalQueries)
              .toStringAsFixed(2),
        )
      : 0.0;

  return StatsSnapshot(
    dnsQueries: totalQueries,
    blockedFiltering: totalBlocked,
    blockedPercentage: blockedPct,
    replacedSafebrowsing: sumInt((s) => s.replacedSafebrowsing),
    replacedParental: sumInt((s) => s.replacedParental),
    replacedSafesearch: sumInt((s) => s.replacedSafesearch),
    avgProcessingTime: weightedAvg,
    lookback: snaps.first.lookback,
    bucket: snaps.first.bucket,
    capturedAt: snaps.first.capturedAt,
    unavailable: unavailable,
    topQueriedDomains: mergeMap((s) => s.topQueriedDomains),
    topBlockedDomains: mergeMap((s) => s.topBlockedDomains),
    topClients: mergeMap((s) => s.topClients),
    topUpstreamsResponses: mergeMap((s) => s.topUpstreamsResponses),
    topUpstreamsAvgTime: mergeUpstreamLatency(),
    dnsQueriesSeries: zipSum((s) => s.dnsQueriesSeries),
    blockedFilteringSeries: zipSum((s) => s.blockedFilteringSeries),
    replacedSafebrowsingSeries: zipSum((s) => s.replacedSafebrowsingSeries),
    replacedParentalSeries: zipSum((s) => s.replacedParentalSeries),
  );
}

final StatsSnapshot _emptySnapshot = StatsSnapshot(
  dnsQueries: 0,
  blockedFiltering: 0,
  blockedPercentage: 0,
  replacedSafebrowsing: 0,
  replacedParental: 0,
  replacedSafesearch: 0,
  avgProcessingTime: 0,
  lookback: Duration.zero,
  bucket: const Duration(days: 1),
  capturedAt: DateTime.fromMillisecondsSinceEpoch(0),
  topQueriedDomains: const {},
  topBlockedDomains: const {},
  topClients: const {},
  topUpstreamsResponses: const {},
  topUpstreamsAvgTime: const {},
  dnsQueriesSeries: const [],
  blockedFilteringSeries: const [],
  replacedSafebrowsingSeries: const [],
  replacedParentalSeries: const [],
);
