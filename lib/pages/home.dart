import 'dart:async';

import 'package:adguard_home_client/interface/stats.dart';
import 'package:adguard_home_client/main.dart';
import 'package:adguard_home_client/pages/settings.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:adguard_home_client/utils/init.dart';
import 'package:adguard_home_client/utils/instances.dart';
import 'package:adguard_home_client/utils/messages.dart';
import 'package:adguard_home_client/widgets/statistics_card.dart';
import 'package:adguard_home_client/widgets/statistics_table_card.dart';
import 'package:material_ui/material_ui.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DataSource?>(
    valueListenable: activeSource,
    builder: (context, source, _) => source == null
        ? const SettingsPage()
        : ValueListenableBuilder<bool>(
            valueListenable: connectionBusy,
            builder: (context, busy, child) =>
                AbsorbPointer(absorbing: busy, child: child),
            child: _Dashboard(key: ObjectKey(source), source: source),
          ),
  );
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({super.key, required this.source});
  final DataSource source;
  @override
  State<_Dashboard> createState() => _HomePageState();
}

class _SwitcherResult {
  final bool manage;
  final String? switchToId;
  const _SwitcherResult._(this.manage, this.switchToId);
  factory _SwitcherResult.manage() => const _SwitcherResult._(true, null);
  factory _SwitcherResult.switchTo(String id) => _SwitcherResult._(false, id);
}

class _HomePageState extends State<_Dashboard> {
  Future<StatsSnapshot>? _snapshot;
  Future<String?>? _version;
  ToggleState _protection = ToggleState.loading;
  ToggleState _safeBrowsing = ToggleState.loading;
  ToggleState _parental = ToggleState.loading;
  ToggleState _safeSearch = ToggleState.loading;
  bool _busy = false;
  bool _writing = false;
  String? _error;
  DateTime? _pauseUntil;
  Timer? _pauseTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _syncProtection();
  }

  void _load() {
    final ds = widget.source;
    _snapshot = ds.snapshot();
    _version = ds.version();
  }

  Future<void> _showInstanceSwitcher(BuildContext context) async {
    final result = await showModalBottomSheet<_SwitcherResult>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        final instances = Instances.list();
        final activeId = Instances.getActiveId();
        final theme = Theme.of(context);

        final showUnified = instances.length >= 2;

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, bottom: 12),
                  child: Text(
                    'Switch instance',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Card.filled(
                  margin: EdgeInsets.zero,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Column(
                      children: [
                        if (showUnified)
                          _switcherTile(
                            context,
                            isActive: activeId == Instances.unifiedId,
                            icon: Icons.merge_type,
                            title: 'Unified',
                            subtitle: 'Aggregated across all instances',
                            onTap: () {
                              Navigator.pop(
                                context,
                                _SwitcherResult.switchTo(Instances.unifiedId),
                              );
                            },
                          ),
                        ...instances.map((i) {
                          final isActive = i.id == activeId;
                          return _switcherTile(
                            context,
                            isActive: isActive,
                            icon: null,
                            title: i.name.isEmpty ? '(unnamed)' : i.name,
                            subtitle: i.address,
                            onTap: () {
                              Navigator.pop(
                                context,
                                _SwitcherResult.switchTo(i.id),
                              );
                            },
                          );
                        }),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text(
                    'Manage instances',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  onTap: () => Navigator.pop(context, _SwitcherResult.manage()),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted || result == null) return;
    if (result.manage) {
      await _settings();
      return;
    }
    if (result.switchToId != null) {
      final ok = await initAdGuardHome(switchTo: result.switchToId);
      if (!mounted) return;
      if (!ok) {
        showMessage(
          this.context,
          'Could not connect to "${activeLabelFor(result.switchToId) ?? "instance"}"',
          error: true,
        );
      }
    }
  }

  Widget _switcherTile(
    BuildContext context, {
    required bool isActive,
    required IconData? icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: Icon(
        isActive
            ? Icons.radio_button_checked
            : (icon ?? Icons.radio_button_unchecked),
        color: isActive ? Theme.of(context).colorScheme.primary : null,
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(subtitle),
      onTap: isActive ? () => Navigator.pop(context) : onTap,
    );
  }

  Future<void> _settings() async {
    await Navigator.pushNamed(context, '/settings');
    if (mounted && widget.source == dataSource) await _refresh();
  }

  Future<void> _refresh() async {
    if (widget.source != dataSource) return;
    setState(_load);
    await Future.wait([
      _snapshot!.then<void>((_) {}, onError: (_) {}),
      _syncProtection(),
    ]);
  }

  @override
  void dispose() {
    _pauseTimer?.cancel();
    super.dispose();
  }

  // Both master controls, pauses, and refreshes share this single operation.
  // Read back even after a failure because some servers may have applied it.
  Future<void> _syncProtection([Future<void> Function()? write]) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _writing = write != null;
    });
    _pauseTimer?.cancel();
    final errors = <String>{};
    if (write != null) {
      try {
        await write();
      } catch (e) {
        errors.add(
          e is UnavailableServers
              ? 'Update failed on ${e.names.join(", ")}.'
              : 'Update failed.',
        );
      }
    }
    if (!mounted) return;
    final ds = widget.source;
    Future<ToggleState> read(Future<ToggleState> Function() load) async {
      try {
        return await load();
      } catch (e) {
        errors.add(
          e is UnavailableServers
              ? e.toString()
              : 'Could not load protection settings.',
        );
        return ToggleState.unavailable;
      }
    }

    Duration? remaining;
    final states = await Future.wait([
      read(() async {
        final summary = await ds.protectionSummary();
        remaining = summary.remaining;
        return summary.state;
      }),
      read(ds.safeBrowsingEnabled),
      read(ds.parentalEnabled),
      read(ds.safeSearchEnabled),
    ]);
    if (!mounted) return;
    setState(() {
      _protection = states[0];
      _safeBrowsing = states[1];
      _parental = states[2];
      _safeSearch = states[3];
      _busy = false;
      _writing = false;
      _error = errors.isEmpty ? null : errors.join(' ');
      _setPauseRemaining(remaining);
    });
  }

  Future<void> _toggle(
    String title,
    ToggleState state,
    Future<void> Function(bool) apply,
  ) async {
    if (_busy || (!state.isReady && !state.isMixed)) return;
    bool? next = !state.isOn;
    if (state.isMixed) {
      next = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('$title differs across instances'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Disable all'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enable all'),
            ),
          ],
        ),
      );
    }
    if (!mounted || next == null) return;
    await _syncProtection(() => apply(next!));
  }

  void _setPauseRemaining(Duration? remaining) {
    _pauseTimer?.cancel();
    _pauseTimer = null;
    _pauseUntil = remaining == null || remaining <= Duration.zero
        ? null
        : DateTime.now().add(remaining);
    if (_pauseUntil == null) return;
    _pauseTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_pauseUntil!.isAfter(DateTime.now())) {
        setState(() {});
      } else {
        _pauseTimer?.cancel();
        _pauseTimer = null;
        _pauseUntil = null;
        _syncProtection();
      }
    });
  }

  Future<void> _showPauseOptions() async {
    final result = await showModalBottomSheet<_PauseChoice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _PauseProtectionSheet(),
    );
    if (result != null && mounted) {
      await _syncProtection(
        () => widget.source.setProtection(false, pauseFor: result.duration),
      );
    }
  }

  String? get _pauseSubtitle {
    final until = _pauseUntil;
    if (until == null) return null;
    final remaining = until.difference(DateTime.now());
    if (remaining <= Duration.zero) return null;
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds.remainder(60);
    return 'Paused · ${minutes > 0 ? '${minutes}m ' : ''}${seconds}s remaining';
  }

  void _toggleProtection() =>
      _toggle('Protection', _protection, widget.source.setProtection);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: InkWell(
          onTap: _writing ? null : () => _showInstanceSwitcher(context),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ValueListenableBuilder<String?>(
                        valueListenable: activeInstanceName,
                        builder: (context, name, _) => Text(
                          name?.isNotEmpty == true ? name! : 'AdGuard Home',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      FutureBuilder<String?>(
                        future: _version,
                        builder: (context, snapshot) {
                          return Text(
                            snapshot.hasData ? snapshot.data! : 'Loading...',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                            overflow: TextOverflow.ellipsis,
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_drop_down, size: 20),
              ],
            ),
          ),
        ),
        actions: [
          const _QueryLogButton(),
          IconButton.filledTonal(
            style: _primaryContainerIconButtonStyle(context),
            icon: const Icon(Icons.settings),
            tooltip: 'Settings',
            onPressed: _writing ? null : _settings,
          ),
          _masterButton(context),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<StatsSnapshot>(
            future: _snapshot,
            builder: (context, asyncSnap) {
              final data = asyncSnap.data;
              if (data != null) {
                return _scrollable(_StatsBody(snapshot: data));
              }
              if (asyncSnap.hasError) {
                return _scrollable(
                  _ErrorBlock(
                    message: 'Could not load statistics.',
                    onRetry: _refresh,
                  ),
                );
              }
              return _scrollable(
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 96),
                  child: Center(child: CircularProgressIndicator()),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _scrollable(Widget child) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [_controls(), child],
        ),
      ),
    );
  }

  Widget _masterButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_busy || _protection.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (!_protection.isReady) {
      return IconButton.filledTonal(
        icon: Icon(
          _protection.isMixed ? Icons.shield_moon_outlined : Icons.refresh,
        ),
        tooltip: _protection.isMixed
            ? 'Protection differs across instances'
            : 'Retry protection status',
        onPressed: _protection.isMixed ? _toggleProtection : _syncProtection,
      );
    }
    final on = _protection.isOn;
    return IconButton.filled(
      style: IconButton.styleFrom(
        backgroundColor: on ? scheme.error : scheme.primary,
        foregroundColor: on ? scheme.onError : scheme.onPrimary,
      ),
      icon: Icon(on ? Icons.shield_outlined : Icons.shield),
      tooltip: on ? 'Disable protection' : 'Enable protection',
      onPressed: _toggleProtection,
    );
  }

  Widget _controls() {
    final ds = widget.source;
    if (_protection.isLoading) {
      return const Card.filled(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    return Card.filled(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            ListTile(
              title: Text(_error!),
              trailing: TextButton(
                onPressed: _busy ? null : _syncProtection,
                child: const Text('Retry'),
              ),
            ),
          _CompactToggle(
            label: 'Protection',
            icon: Icons.shield,
            state: _protection,
            onTap: _busy ? null : _toggleProtection,
            subtitle: _protection.isOff ? _pauseSubtitle : null,
            extraAction: IconButton.filledTonal(
              style: _primaryContainerIconButtonStyle(context),
              tooltip: 'Pause protection',
              onPressed: !_busy && _protection.isReady
                  ? _showPauseOptions
                  : null,
              icon: const Icon(Icons.timer_outlined),
            ),
          ),
          for (final (label, icon, state, apply) in [
            (
              'Safe Browsing',
              Icons.coronavirus,
              _safeBrowsing,
              ds.setSafeBrowsing,
            ),
            ('Parental Control', Icons.person, _parental, ds.setParental),
            ('Safe Search', Icons.search, _safeSearch, ds.setSafeSearch),
          ])
            _CompactToggle(
              label: label,
              icon: icon,
              state: state,
              onTap: _busy ? null : () => _toggle(label, state, apply),
            ),
        ],
      ),
    );
  }
}

class _StatsBody extends StatelessWidget {
  final StatsSnapshot snapshot;
  const _StatsBody({required this.snapshot});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 16.0,
      children: [
        if (snapshot.unavailable.isNotEmpty)
          Text(
            'Partial statistics. Unavailable: ${snapshot.unavailable.join(", ")}',
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(8.0, 12.0, 0.0, 0),
          child: Text(
            'Statistics for the last ${snapshot.periodLabel}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              color: scheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
        ),
        StatisticsCard(
          primary: snapshot.dnsQueries,
          secondary: snapshot.avgProcessingTime,
          secondaryPrefix: '~',
          secondarySuffix: 'ms',
          bucket: snapshot.bucket,
          capturedAt: snapshot.capturedAt,
          graph: snapshot.dnsQueriesSeries,
          title: 'DNS Queries',
          textColor: scheme.primary,
          icon: Icons.dns,
        ),
        StatisticsCard(
          primary: snapshot.blockedFiltering,
          secondary: snapshot.blockedPercentage,
          secondarySuffix: '%',
          bucket: snapshot.bucket,
          capturedAt: snapshot.capturedAt,
          graph: snapshot.blockedFilteringSeries,
          title: 'Blocked by Filters',
          textColor: scheme.error,
          icon: Icons.security,
        ),
        StatisticsCard(
          primary: snapshot.replacedSafebrowsing,
          bucket: snapshot.bucket,
          capturedAt: snapshot.capturedAt,
          graph: snapshot.replacedSafebrowsingSeries,
          title: 'Blocked malware/phishing',
          textColor: scheme.tertiary,
          icon: Icons.coronavirus,
        ),
        StatisticsCard(
          primary: snapshot.replacedParental,
          bucket: snapshot.bucket,
          capturedAt: snapshot.capturedAt,
          graph: snapshot.replacedParentalSeries,
          title: 'Blocked adult websites',
          textColor: scheme.secondary,
          icon: Icons.person,
        ),
        StatisticsCard(
          primary: snapshot.replacedSafesearch,
          title: 'Enforced safe search',
          textColor: scheme.primary,
          icon: Icons.search,
        ),
        StatisticsTableCard(
          data: snapshot.topQueriedDomains,
          total: snapshot.dnsQueries,
          title: 'Top queried domains',
          keyColumn: 'Domain',
          valueColumn: 'Count',
          textColor: scheme.primary,
          icon: Icons.dns,
        ),
        StatisticsTableCard(
          data: snapshot.topBlockedDomains,
          total: snapshot.blockedFiltering,
          title: 'Top blocked domains',
          keyColumn: 'Domain',
          valueColumn: 'Count',
          textColor: scheme.error,
          icon: Icons.security,
        ),
        StatisticsTableCard(
          data: snapshot.topClients,
          total: snapshot.dnsQueries,
          title: 'Top clients',
          keyColumn: 'Client',
          valueColumn: 'Count',
          textColor: scheme.onSurface,
          icon: Icons.people,
        ),
        StatisticsTableCard(
          data: snapshot.topUpstreamsResponses,
          total: snapshot.topUpstreamsResponses.values.fold<int>(
            0,
            (a, b) => a + b,
          ),
          title: 'Upstream responses',
          keyColumn: 'Upstream',
          valueColumn: 'Responses',
          textColor: scheme.tertiary,
          icon: Icons.swap_vert_circle_outlined,
        ),
        StatisticsTableCard(
          data: snapshot.topUpstreamsAvgTime,
          title: 'Upstream response time',
          keyColumn: 'Upstream',
          valueColumn: 'Average',
          valueSuffix: ' ms',
          fractionDigits: 2,
          textColor: scheme.secondary,
          icon: Icons.speed_outlined,
        ),
      ],
    );
  }
}

class _PauseChoice {
  const _PauseChoice(this.duration);

  final Duration? duration;
}

class _PauseProtectionSheet extends StatelessWidget {
  const _PauseProtectionSheet();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(
                'Pause protection',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final option in const [
              ('30 seconds', Duration(seconds: 30)),
              ('5 minutes', Duration(minutes: 5)),
              ('15 minutes', Duration(minutes: 15)),
              ('1 hour', Duration(hours: 1)),
            ])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text(option.$1),
                onTap: () => Navigator.pop(context, _PauseChoice(option.$2)),
              ),
            ListTile(
              leading: const Icon(Icons.pause_circle_outline),
              title: const Text('Until resumed'),
              onTap: () => Navigator.pop(context, const _PauseChoice(null)),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactToggle extends StatelessWidget {
  final String label;
  final IconData icon;
  final ToggleState state;
  final VoidCallback? onTap;
  final String? subtitle;
  final Widget? extraAction;

  const _CompactToggle({
    required this.label,
    required this.icon,
    required this.state,
    required this.onTap,
    this.subtitle,
    this.extraAction,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null || (!state.isReady && !state.isMixed);
    final mixed = state.isMixed;
    final scheme = Theme.of(context).colorScheme;

    final Color iconColor;
    if (state.isOn) {
      if (label == 'Protection') {
        iconColor = scheme.primary;
      } else if (label == 'Safe Browsing') {
        iconColor = scheme.tertiary;
      } else if (label == 'Parental Control') {
        iconColor = scheme.secondary;
      } else {
        iconColor = scheme.primary;
      }
    } else {
      iconColor = scheme.onSurface.withValues(alpha: 0.4);
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: Icon(icon, size: 22, color: iconColor),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: disabled ? scheme.onSurface.withValues(alpha: 0.4) : null,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (extraAction != null) ...[extraAction!, const SizedBox(width: 8)],
          if (mixed)
            const Text('Mixed')
          else if (state == ToggleState.unavailable)
            const Icon(Icons.help_outline, semanticLabel: 'Unavailable')
          else
            Switch(
              value: state.isOn,
              onChanged: disabled ? null : (_) => onTap!(),
            ),
        ],
      ),
      onTap: disabled ? null : onTap,
    );
  }
}

class _ErrorBlock extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;
  const _ErrorBlock({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline,
            size: 48,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: onRetry,
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh, size: 16),
                SizedBox(width: 8),
                Text('Retry'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QueryLogButton extends StatelessWidget {
  const _QueryLogButton();

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      style: _primaryContainerIconButtonStyle(context),
      icon: const Icon(Icons.list_alt),
      tooltip: 'Query log',
      onPressed: () => Navigator.pushNamed(context, '/querylog'),
    );
  }
}

ButtonStyle _primaryContainerIconButtonStyle(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return IconButton.styleFrom(
    backgroundColor: scheme.primaryContainer,
    foregroundColor: scheme.onPrimaryContainer,
    disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.12),
    disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.38),
  );
}
