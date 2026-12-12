import 'dart:convert';

import 'package:adguard_home_client/interface/blocked_services.dart';
import 'package:adguard_home_client/pages/blocked_services_schedule.dart';
import 'package:adguard_home_client/generated_api/export.dart'
    hide BlockedService;
import 'package:adguard_home_client/utils/managed_list.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

class BlockedServicesPage extends StatefulWidget {
  const BlockedServicesPage({super.key});

  @override
  State<BlockedServicesPage> createState() => _BlockedServicesPageState();
}

class _BlockedServicesPageState extends State<BlockedServicesPage>
    with ManagedList<BlockedServicesPage> {
  List<BlockedService>? _allServices;
  List<String>? _blockedIds;
  Schedule? _schedule;
  final _search = TextEditingController();
  String _searchQuery = '';
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<void> readList() async {
    final results = await Future.wait([
      source.getAvailableBlockedServices(),
      source.getBlockedServicesSchedule(),
    ]);
    _allServices = results[0] as List<BlockedService>;
    final config = results[1] as BlockedServicesSchedule;
    _blockedIds = config.ids ?? const [];
    _schedule = config.schedule ?? const Schedule(timeZone: 'Local');
  }

  Future<void> _editSchedule() async {
    final current = _schedule;
    if (current == null) return;
    final updated = await Navigator.of(context).push<Schedule>(
      MaterialPageRoute(
        builder: (_) => BlockedServicesSchedulePage(schedule: current),
      ),
    );
    if (updated == null || !mounted) return;
    await change(
      'save schedule',
      () => source.updateBlockedServicesSchedule(updated),
      success: 'Service schedule saved',
    );
  }

  Future<void> _toggleService(BlockedService service, bool currentlyBlocked) =>
      change('update ${service.name}', () async {
        final ids = (await source.getBlockedServices()).toSet();
        if (currentlyBlocked) {
          ids.remove(service.id);
        } else {
          ids.add(service.id);
        }
        await source.updateBlockedServices(ids.toList());
      });

  String _formatGroupName(String? groupId) {
    if (groupId == null || groupId.isEmpty) return 'General Services';
    switch (groupId.toLowerCase()) {
      case 'social':
        return 'Social Media';
      case 'gaming':
        return 'Gaming';
      case 'media':
      case 'streaming':
      case 'video':
        return 'Media & Streaming';
      case 'shopping':
        return 'Shopping';
      case 'communication':
      case 'chat':
        return 'Communication';
      case 'entertainment':
        return 'Entertainment';
      default:
        if (groupId.length >= 2 && groupId.length <= 3) {
          return groupId.toUpperCase();
        }
        return groupId[0].toUpperCase() + groupId.substring(1);
    }
  }

  Widget _buildIcon(BlockedService service, ThemeData theme, bool isBlocked) {
    if (service.iconSvg != null && service.iconSvg!.isNotEmpty) {
      try {
        String svgString = service.iconSvg!;

        // Handle Base64 encoded or Data URLs
        if (svgString.startsWith('data:image/svg+xml;base64,')) {
          final base64Content = svgString.substring(
            'data:image/svg+xml;base64,'.length,
          );
          svgString = utf8.decode(base64Decode(base64Content.trim()));
        } else if (!svgString.startsWith('<svg')) {
          svgString = utf8.decode(base64Decode(svgString.trim()));
        }

        if (svgString.startsWith('<svg')) {
          return SvgPicture.string(
            svgString,
            width: 20,
            height: 20,
            colorFilter: ColorFilter.mode(
              isBlocked ? theme.colorScheme.error : theme.colorScheme.primary,
              BlendMode.srcIn,
            ),
          );
        }
      } catch (_) {
        // Fallback on error
      }
    }

    return Icon(
      isBlocked ? Icons.block : Icons.check_circle_outline,
      color: isBlocked ? theme.colorScheme.error : theme.colorScheme.primary,
      size: 20,
    );
  }

  @override
  Widget build(BuildContext context) => guard(_page(context));

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);

    final filteredServices = _allServices?.where((s) {
      final query = _searchQuery.toLowerCase();
      return s.name.toLowerCase().contains(query) ||
          s.id.toLowerCase().contains(query);
    }).toList();

    // Group the filtered services
    final grouped = <String, List<BlockedService>>{};
    if (filteredServices != null) {
      for (final s in filteredServices) {
        final groupName = (s.groupName != null && s.groupName!.isNotEmpty)
            ? s.groupName!
            : _formatGroupName(s.groupId);
        grouped.putIfAbsent(groupName, () => []).add(s);
      }
    }
    final sortedGroupKeys = grouped.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocked Services'),
        actions: [
          IconButton.filledTonal(
            tooltip: 'Allowed periods',
            onPressed: !canChange || _schedule == null ? null : _editSchedule,
            icon: const Icon(Icons.calendar_month_outlined),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(64),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search services',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() {
                            _searchQuery = '';
                          });
                        },
                      ),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value.trim();
                });
              },
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 48,
                        color: theme.colorScheme.error,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Failed to load services: $error',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: busy ? null : load,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            : filteredServices == null || filteredServices.isEmpty
            ? const Center(child: Text('No services found.'))
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16.0, 8.0, 16.0, 24.0),
                itemCount: sortedGroupKeys.length,
                itemBuilder: (context, gIndex) {
                  final groupName = sortedGroupKeys[gIndex];
                  final servicesInGroup = grouped[groupName]!;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                        child: Text(
                          groupName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      Card.filled(
                        margin: EdgeInsets.zero,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Column(
                            children: servicesInGroup.map((service) {
                              final isBlocked =
                                  _blockedIds?.contains(service.id) ?? false;
                              return InkWell(
                                onTap: !canChange
                                    ? null
                                    : () => _toggleService(service, isBlocked),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0,
                                    vertical: 12.0,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: isBlocked
                                              ? theme.colorScheme.error
                                                    .withValues(alpha: 0.1)
                                              : theme.colorScheme.primary
                                                    .withValues(alpha: 0.1),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        padding: const EdgeInsets.all(8.0),
                                        child: _buildIcon(
                                          service,
                                          theme,
                                          isBlocked,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              service.name,
                                              style: theme.textTheme.titleMedium
                                                  ?.copyWith(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              isBlocked ? 'Blocked' : 'Active',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: isBlocked
                                                        ? theme
                                                              .colorScheme
                                                              .error
                                                        : theme
                                                              .colorScheme
                                                              .primary,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Switch(
                                        value: isBlocked,
                                        onChanged: !canChange
                                            ? null
                                            : (_) => _toggleService(
                                                service,
                                                isBlocked,
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
