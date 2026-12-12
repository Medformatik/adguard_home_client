import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';

const String _instancesBoxName = 'instances';
const String _settingsBoxName = 'settings';
const String _activeIdKey = 'activeInstanceId';
const String _migratedKey = 'migratedToMultiInstance';
const FlutterSecureStorage _secure = FlutterSecureStorage();

class Instance {
  final String id;
  String name;
  String host;
  int port;
  bool tls;
  bool verifySsl;
  String username;

  Instance({
    required this.id,
    required this.name,
    required this.host,
    required this.port,
    this.tls = false,
    this.verifySsl = true,
    required this.username,
  });

  String get address {
    final displayHost = host.contains(':') && !host.startsWith('[')
        ? '[$host]'
        : host;
    return "${tls ? 'https' : 'http'}://$displayHost:$port";
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'host': host,
    'port': port,
    'tls': tls,
    'verifySsl': verifySsl,
    'username': username,
  };

  factory Instance.fromMap(String id, Map data) {
    return Instance(
      id: id,
      name: (data['name'] ?? '').toString(),
      host: (data['host'] ?? '').toString(),
      port: int.tryParse('${data['port'] ?? 3000}') ?? 0,
      tls: data['tls'] == true,
      verifySsl: data['verifySsl'] != false,
      username: (data['username'] ?? '').toString(),
    );
  }
}

class Instances {
  /// Sentinel id meaning "all configured instances merged".
  static const String unifiedId = '__unified__';

  static Box get _box => Hive.box(_instancesBoxName);
  static Box get _settings => Hive.box(_settingsBoxName);

  static String generateId() {
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final salt = Random().nextInt(0xffff).toRadixString(16).padLeft(4, '0');
    return '$ts-$salt';
  }

  static List<Instance> list() {
    final keys = _box.keys.whereType<String>().toList()..sort();
    return [
      for (final key in keys)
        if (_box.get(key) is Map) Instance.fromMap(key, _box.get(key) as Map),
    ];
  }

  static Instance? get(String id) {
    final raw = _box.get(id);
    if (raw is! Map) return null;
    return Instance.fromMap(id, raw);
  }

  static Future<void> save(Instance instance) async {
    await _box.put(instance.id, instance.toMap());
  }

  static Future<void> delete(String id) async {
    await _secure.delete(key: _passwordKey(id));
    await _box.delete(id);
    await normalizeActiveId();
  }

  static Future<String?> normalizeActiveId() async {
    final id = getActiveId();
    if (id == null) return null;
    final remaining = list();
    if (id == unifiedId ? remaining.length >= 2 : get(id) != null) return id;
    final next = remaining.firstOrNull?.id;
    await setActiveId(next);
    return next;
  }

  static Future<void> saveWithPassword(
    Instance instance,
    String password,
  ) async {
    final old = await getPassword(instance.id);
    await setPassword(instance.id, password);
    try {
      await save(instance);
    } catch (_) {
      await _secure.write(key: _passwordKey(instance.id), value: old);
      rethrow;
    }
  }

  static String? getActiveId() {
    final id = _settings.get(_activeIdKey);
    return id is String ? id : null;
  }

  static Future<void> setActiveId(String? id) async {
    if (id == null) {
      await _settings.delete(_activeIdKey);
    } else {
      await _settings.put(_activeIdKey, id);
    }
  }

  static String _passwordKey(String id) => 'instance:$id:password';
  static Future<String?> getPassword(String id) =>
      _secure.read(key: _passwordKey(id));
  static Future<void> setPassword(String id, String value) =>
      _secure.write(key: _passwordKey(id), value: value);

  /// Migrate single-instance settings (host/port/username/password + tls/verifySsl
  /// stored under flat keys in `settings` + secure key `password`) into the new
  /// instances repository. Idempotent.
  static Future<void> migrateLegacy() async {
    const keys = ['host', 'port', 'username', 'tls', 'verifySsl'];
    if (_settings.get(_migratedKey) != true) {
      final host = _settings.get('host');
      final port = _settings.get('port');
      final user = _settings.get('username');
      if (host is String && port is int && user is String) {
        // Resume an interrupted copy without creating another instance.
        final matches = list().where(
          (i) =>
              i.name == 'Default' &&
              i.host == host &&
              i.port == port &&
              i.username == user,
        );
        if (_box.isEmpty || matches.length == 1) {
          final instance =
              matches.firstOrNull ??
              Instance(
                id: 'legacy',
                name: 'Default',
                host: host,
                port: port,
                username: user,
                tls: _settings.get('tls') == true,
                verifySsl: _settings.get('verifySsl') != false,
              );
          final pass = await _secure.read(key: 'password');
          if (pass != null && await getPassword(instance.id) == null) {
            await setPassword(instance.id, pass);
            if (await getPassword(instance.id) != pass) {
              throw StateError('Could not migrate password');
            }
          }
          await save(instance);
          if (getActiveId() == null) await setActiveId(instance.id);
        }
      }
      await _settings.put(_migratedKey, true);
    }
    // Older versions kept a second secure key even after instance deletion.
    // Mark cleanup complete only after both storage operations succeeded.
    const cleared = 'legacyCredentialsCleared';
    if (_settings.get(cleared) != true || keys.any(_settings.containsKey)) {
      await _secure.delete(key: 'password');
      await _settings.deleteAll(keys);
      await _settings.put(cleared, true);
    }
  }
}
