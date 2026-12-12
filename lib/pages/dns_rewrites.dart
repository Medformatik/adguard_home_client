import 'package:adguard_home_client/generated_api/export.dart';
import 'package:adguard_home_client/utils/managed_list.dart';
import 'package:material_ui/material_ui.dart';

class DnsRewritesPage extends StatefulWidget {
  const DnsRewritesPage({super.key});

  @override
  State<DnsRewritesPage> createState() => _DnsRewritesPageState();
}

class _DnsRewritesPageState extends State<DnsRewritesPage>
    with ManagedList<DnsRewritesPage> {
  List<RewriteEntry>? _rewrites;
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
    _rewrites = await source.getRewrites();
  }

  Future<void> _addRewrite(String domain, String answer) =>
      change('add rewrite', () => source.addRewrite(domain, answer));

  Future<void> _deleteRewrite(RewriteEntry entry) => change(
    'delete rewrite',
    () => source.deleteRewrite(entry.domain!, entry.answer!),
  );

  Future<void> _setEnabled(RewriteEntry entry, bool enabled) => change(
    'update rewrite',
    () => source.updateRewrite(
      entry,
      RewriteEntry(
        domain: entry.domain,
        answer: entry.answer,
        enabled: enabled,
      ),
    ),
  );

  void _showAddDialog() {
    late String domain;
    late String answer;
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add DNS Rewrite'),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    onSaved: (v) => domain = v!.trim(),
                    decoration: const InputDecoration(
                      labelText: 'Domain Name',
                      hintText: 'e.g. router.lan or *.local.dev',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Domain cannot be empty'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    onSaved: (v) => answer = v!.trim(),
                    decoration: const InputDecoration(
                      labelText: 'IP Address / CNAME',
                      hintText: 'e.g. 192.168.1.1 or nas.local',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Answer/Redirect target cannot be empty'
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
                  _addRewrite(domain, answer);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _confirmDelete(RewriteEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Delete DNS rewrite?'),
        content: Text('Remove ${entry.domain} → ${entry.answer}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _deleteRewrite(entry);
  }

  @override
  Widget build(BuildContext context) => guard(_page(context));

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _rewrites?.where((e) {
      final domain = (e.domain ?? '').toLowerCase();
      final answer = (e.answer ?? '').toLowerCase();
      final q = _searchQuery.toLowerCase();
      return domain.contains(q) || answer.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('DNS Rewrites'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: busy ? null : load,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: canChange ? _showAddDialog : null,
        icon: const Icon(Icons.add),
        label: const Text('Add Rule'),
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'Search rules...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _search.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
                contentPadding: EdgeInsets.zero,
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          Expanded(
            child: loading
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
                            'Failed to load: $error',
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
                : filtered == null || filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.dns_outlined,
                          size: 64,
                          color: theme.colorScheme.secondary.withValues(
                            alpha: 0.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _searchQuery.isNotEmpty
                              ? 'No rules match "$_searchQuery"'
                              : 'No DNS rewrite rules configured',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.secondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final entry = filtered[index];
                      return Card.filled(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Icon(
                              Icons.swap_horiz,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                          title: Text(
                            entry.domain ?? '',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Text(
                              entry.answer ?? '',
                              style: TextStyle(
                                color: theme.colorScheme.secondary,
                                fontFamily: 'Courier',
                              ),
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: entry.enabled,
                                onChanged: !canChange
                                    ? null
                                    : (value) => _setEnabled(entry, value),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                tooltip: 'Delete rewrite',
                                onPressed: canChange
                                    ? () => _confirmDelete(entry)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
