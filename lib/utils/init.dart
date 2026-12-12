import 'package:adguard_home_client/interface/adguardhome.dart';
import 'package:adguard_home_client/main.dart';
import 'package:adguard_home_client/utils/datasource.dart';
import 'package:adguard_home_client/utils/instances.dart';
import 'package:flutter/foundation.dart';

final connectionBusy = ValueNotifier(false);

AdGuardHome _client(Instance instance, String password) => AdGuardHome(
  host: instance.host,
  port: instance.port,
  tls: instance.tls,
  verifySsl: instance.verifySsl,
  username: instance.username,
  password: password,
);

Future<void> _close(Iterable<AdGuardHome> clients) =>
    Future.wait(clients.map((client) => client.close()));

Future<void> _install(String? id, DataSource? next) async {
  final old = dataSource;
  adGuardHome = next?.clients.first;
  activeInstanceName.value = activeLabelFor(id);
  protectionStatus.value = ToggleState.loading;
  dataSource = next;
  if (old != null) await _close(old.clients);
}

Future<DataSource> _prepare(
  String id, {
  Instance? edit,
  AdGuardHome? replacement,
}) async {
  final instances = id == Instances.unifiedId
      ? Instances.list()
      : [edit ?? Instances.get(id) ?? (throw StateError('Unknown instance'))];
  final clients = <AdGuardHome>[];
  final names = <String>[];
  try {
    for (final instance in instances) {
      if (instance.id == edit?.id) {
        clients.add(replacement!);
        names.add(edit!.name);
      } else {
        final password = await Instances.getPassword(instance.id);
        if (password == null) throw StateError('Missing password');
        clients.add(_client(instance, password));
        names.add(instance.name);
      }
    }
    if (clients.isEmpty) throw StateError('No servers configured');
    return id == Instances.unifiedId
        ? UnifiedDataSource(
            clients,
            names,
            instanceIds: [for (final instance in instances) instance.id],
          )
        : SingleDataSource(clients.single);
  } catch (_) {
    await _close(clients.where((c) => c != replacement));
    rethrow;
  }
}

/// Explicit switches probe a candidate before publishing any change. Local
/// startup and post-delete recovery never wait for the network.
Future<bool> initAdGuardHome({String? switchTo}) => _exclusive(() async {
  final id = switchTo ?? await Instances.normalizeActiveId();
  DataSource? next;
  try {
    if (id == null) return false;
    next = await _prepare(id);
    if (switchTo != null) {
      final connected = await Future.wait(
        next.clients.map((c) => c.successfullyConnected()),
      );
      if (!connected.contains(true)) return false;
      await Instances.setActiveId(id);
    }
    await _install(id, next);
    return true;
  } finally {
    if (next != null && next != dataSource) await _close(next.clients);
    if (switchTo == null && next == null) await _install(null, null);
  }
});

Future<bool> saveInstance(
  Instance instance,
  String password, {
  required bool isNew,
}) => _exclusive(() async {
  final candidate = _client(instance, password);
  DataSource? next;
  try {
    if (!await candidate.successfullyConnected()) return false;
    final current = Instances.getActiveId();
    final id = isNew || current == null ? instance.id : current;
    if (id == instance.id || id == Instances.unifiedId) {
      next = await _prepare(id, edit: instance, replacement: candidate);
    }
    await Instances.saveWithPassword(instance, password);
    if (next != null) {
      if (id != current) await Instances.setActiveId(id);
      await _install(id, next);
    }
    return true;
  } finally {
    if (next == null || next != dataSource)
      await _close(next?.clients ?? [candidate]);
  }
});

Future<bool> deleteInstance(String id) => _exclusive(() async {
  final current = Instances.getActiveId();
  await Instances.delete(id);
  if (current == id || current == Instances.unifiedId) {
    final next = Instances.getActiveId();
    try {
      await _install(next, next == null ? null : await _prepare(next));
    } catch (_) {
      await _install(null, null);
    }
  }
  return true;
});

Future<bool> _exclusive(Future<bool> Function() action) async {
  if (connectionBusy.value) return false;
  connectionBusy.value = true;
  try {
    return await action();
  } catch (_) {
    return false;
  } finally {
    connectionBusy.value = false;
  }
}
