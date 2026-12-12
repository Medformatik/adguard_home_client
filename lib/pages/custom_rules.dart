import 'package:adguard_home_client/main.dart';
import 'package:adguard_home_client/utils/messages.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class CustomRulesPage extends StatefulWidget {
  const CustomRulesPage({super.key});

  @override
  State<CustomRulesPage> createState() => _CustomRulesPageState();
}

class _CustomRulesPageState extends State<CustomRulesPage> {
  final _rulesController = TextEditingController();
  late final _source = dataSource!;
  List<String>? _original;
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rulesController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rules = await _source.getUserRules();
      _original = List.unmodifiable(rules);
      if (!mounted) return;
      setState(() {
        _rulesController.text = rules.join('\n');
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _save() async {
    final original = _original;
    if (_saving || _loading || original == null) return;
    final rules = _rulesController.text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    setState(() => _saving = true);
    try {
      if (rules.isEmpty && original.isNotEmpty) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete all custom rules?'),
            content: const Text(
              'This removes every custom rule on this server.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete all'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      final current = await _source.getUserRules();
      if (!mounted) return;
      if (!listEquals(original, current)) {
        showMessage(
          context,
          'Rules changed on the server. Reopen this page before saving.',
          error: true,
        );
        return;
      }
      await _source.setUserRules(rules);
      if (!mounted) return;
      showMessage(context, 'Custom rules saved successfully');
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      showMessage(context, 'Failed to save rules: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _insertTemplate(String template) {
    final text = _rulesController.text;
    final selection = _rulesController.selection;

    String newText;
    int newCursorPosition;

    if (selection.start >= 0 && selection.end >= 0) {
      newText = text.replaceRange(selection.start, selection.end, template);
      newCursorPosition = selection.start + template.length;
    } else {
      // Append at the end if no active selection
      newText = text.isEmpty ? template : '$text\n$template';
      newCursorPosition = newText.length;
    }

    _rulesController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursorPosition),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Custom Rules'),
        actions: [
          if (!_loading && _original != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 12.0,
                vertical: 8.0,
              ),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save'),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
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
                        'Failed to load rules: $_error',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.tonal(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  // Template insert chips
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 8.0,
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: 8.0,
                        children: [
                          ActionChip(
                            label: const Text('+ Block Domain'),
                            onPressed: _saving
                                ? null
                                : () => _insertTemplate('||domain.com^'),
                          ),
                          ActionChip(
                            label: const Text('+ Whitelist'),
                            onPressed: _saving
                                ? null
                                : () => _insertTemplate('@@||domain.com^'),
                          ),
                          ActionChip(
                            label: const Text('+ Comment'),
                            onPressed: _saving
                                ? null
                                : () => _insertTemplate('! Comment here'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Code area
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.1,
                          ),
                          width: 1,
                        ),
                      ),
                      child: TextFormField(
                        controller: _rulesController,
                        readOnly: _saving,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        autocorrect: false,
                        enableSuggestions: false,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13,
                          height: 1.4,
                        ),
                        decoration: const InputDecoration(
                          contentPadding: EdgeInsets.all(16),
                          hintText:
                              '# Write your custom rules here\n||badsite.com^\n@@||goodsite.com^',
                          border: InputBorder.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
