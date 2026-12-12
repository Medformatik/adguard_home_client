import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/utils/managed_list.dart';
import 'package:material_ui/material_ui.dart';

class FiltersPage extends StatefulWidget {
  const FiltersPage({super.key});

  @override
  State<FiltersPage> createState() => _FiltersPageState();
}

class _FiltersPageState extends State<FiltersPage>
    with SingleTickerProviderStateMixin, ManagedList<FiltersPage> {
  late TabController _tabController;
  FilterStatus? _status;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_handleTabChanged);
    load();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (!_tabController.indexIsChanging && mounted) setState(() {});
  }

  @override
  Future<void> readList() async {
    _status = await source.getFilteringStatus();
  }

  Future<void> _toggleFilter(Filter filter, bool whitelist, bool newValue) =>
      change(
        'update filter',
        () => source.toggleFilter(filter.url, filter.name, newValue, whitelist),
      );

  Future<void> _addFilter(String name, String url, bool whitelist) => change(
    'add filter',
    () => source.addFilter(name, url, whitelist),
    success: 'Filter added successfully',
  );

  Future<void> _removeFilter(Filter filter, bool whitelist) =>
      change('remove filter', () => source.removeFilter(filter.url, whitelist));

  Future<void> _refreshFilters() => change(
    'refresh filter lists',
    source.refreshFilters,
    success: 'Filter lists refreshed',
  );

  void _showAddDialog(bool whitelist) {
    late String name;
    late String url;
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            whitelist ? 'Add Whitelist Filter' : 'Add Blocklist Filter',
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    onSaved: (v) => name = v!.trim(),
                    decoration: const InputDecoration(
                      labelText: 'Filter Name',
                      hintText: 'e.g. My Custom Filter',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Name cannot be empty'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    onSaved: (v) => url = v!.trim(),
                    decoration: const InputDecoration(
                      labelText: 'Filter URL / File Path',
                      hintText: 'e.g. https://example.com/filter.txt',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'URL/Path cannot be empty'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  formKey.currentState!.save();
                  Navigator.pop(context);
                  _addFilter(name, url, whitelist);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterList(List<Filter>? list, bool whitelist, ThemeData theme) {
    if (list == null || list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.filter_alt_outlined,
              size: 64,
              color: theme.colorScheme.secondary.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              whitelist
                  ? 'No whitelists configured'
                  : 'No blocklists configured',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.secondary,
              ),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final filter = list[index];
        return Card.filled(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            title: Text(
              filter.name,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  filter.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: theme.colorScheme.secondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${filter.rulesCount} rules',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    if (filter.lastUpdated != null) ...[
                      Text(
                        'Updated: ${_formatDate(filter.lastUpdated!)}',
                        style: TextStyle(
                          color: theme.colorScheme.secondary.withValues(
                            alpha: 0.8,
                          ),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Switch(
                  value: filter.enabled,
                  onChanged: !canChange
                      ? null
                      : (val) => _toggleFilter(filter, whitelist, val),
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                  onPressed: !canChange
                      ? null
                      : () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Delete Filter List?'),
                              content: Text(
                                'Are you sure you want to remove "${filter.name}"?',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        theme.colorScheme.errorContainer,
                                    foregroundColor:
                                        theme.colorScheme.onErrorContainer,
                                  ),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    _removeFilter(filter, whitelist);
                                  },
                                  child: const Text('Delete'),
                                ),
                              ],
                            ),
                          );
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => guard(_page(context));

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Filters & Blocklists'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_outlined),
            tooltip: 'Force Reload Rules',
            onPressed: canChange ? _refreshFilters : null,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Reload Status',
            onPressed: busy ? null : load,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Blocklists'),
            Tab(text: 'Whitelists'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: !canChange
            ? null
            : () => _showAddDialog(_tabController.index == 1),
        icon: const Icon(Icons.add),
        label: Text(
          _tabController.index == 1 ? 'Add Whitelist' : 'Add Blocklist',
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 48,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Failed to load filters: $error',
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
          : TabBarView(
              controller: _tabController,
              children: [
                _buildFilterList(_status?.filters, false, theme),
                _buildFilterList(_status?.whitelistFilters, true, theme),
              ],
            ),
    );
  }
}
