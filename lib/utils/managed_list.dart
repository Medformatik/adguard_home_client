import 'package:adguard_home_client/main.dart';
import 'package:adguard_home_client/utils/messages.dart';
import 'package:material_ui/material_ui.dart';

/// One server document per page. Keep the current rows in place while a
/// mutation settles, then reconcile with the server even on a lost response.
mixin ManagedList<T extends StatefulWidget> on State<T> {
  late final source = dataSource!;
  bool loading = false;
  bool saving = false;
  String? error;

  bool get busy => loading || saving;
  bool get canChange => !busy && error == null;

  Future<void> readList();

  Future<void> load() async {
    if (!mounted || busy) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await readList();
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> change(
    String action,
    Future<void> Function() write, {
    String? success,
  }) async {
    if (!mounted || !canChange) return;
    setState(() => saving = true);
    try {
      await write();
      if (mounted && success != null) showMessage(context, success);
    } catch (e) {
      if (mounted) showMessage(context, 'Failed to $action: $e', error: true);
    } finally {
      if (mounted) {
        try {
          await readList();
        } catch (e) {
          error = e.toString();
        } finally {
          if (mounted) setState(() => saving = false);
        }
      }
    }
  }

  Widget guard(Widget child) => PopScope(
    canPop: !saving,
    child: Stack(
      children: [
        child,
        if (saving) const SafeArea(child: LinearProgressIndicator()),
      ],
    ),
  );
}
