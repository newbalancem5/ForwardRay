import 'dart:convert';

import '../../../../core/security/file_permissions.dart';
import '../../../../core/security/secret_storage.dart';
import '../../../../core/storage/app_paths.dart';
import '../../domain/entities/proxy_node.dart';
import '../models/proxy_node_model.dart';

/// Reads/writes the persisted node list (`nodes.json`), storing server
/// credentials (UUID, passwords, Reality keys, raw links) in the OS credential
/// vault (macOS Keychain / Windows DPAPI) rather than plaintext JSON.
class NodeLocalDataSource {
  NodeLocalDataSource(this._paths, [this._secrets]);

  final AppPaths _paths;
  final SecretStorage? _secrets;

  static const _vaultKey = 'proxy_node_secrets_v1';

  Future<List<ProxyNode>> read() async {
    final file = _paths.file('nodes.json');
    if (!file.existsSync()) return [];
    try {
      final list = jsonDecode(await file.readAsString()) as List;
      final vault = await _secrets?.readJson(_vaultKey) ?? const {};
      var needsMigration = false;
      final nodes = <ProxyNode>[];

      for (final raw in list) {
        if (raw is! Map<String, dynamic>) continue;
        var node = proxyNodeFromJson(raw);
        final storedInVault = raw['secretsInVault'] == true;
        final secretEntry = vault[node.id];
        if (secretEntry is Map) {
          final s = secretEntry.cast<String, dynamic>();
          node = node.copyWith(
            uuid: (s['uuid'] as String?) ?? node.uuid,
            password: (s['password'] as String?) ?? node.password,
            realityPublicKey:
                (s['realityPublicKey'] as String?) ?? node.realityPublicKey,
            realityShortId:
                (s['realityShortId'] as String?) ?? node.realityShortId,
            rawLink: (s['rawLink'] as String?) ?? node.rawLink,
          );
        } else if (!storedInVault && _secrets != null) {
          // Legacy plaintext file — migrate secrets to Keychain/DPAPI.
          needsMigration = true;
        }
        nodes.add(node);
      }

      if (needsMigration) {
        await write(nodes);
      }
      return nodes;
    } catch (_) {
      return [];
    }
  }

  Future<void> write(List<ProxyNode> nodes) async {
    final useVault = _secrets != null;
    if (useVault) {
      final vaultMap = <String, dynamic>{
        for (final n in nodes) n.id: n.secretsToJson(),
      };
      await _secrets.writeJson(_vaultKey, vaultMap);
    }

    final file = _paths.file('nodes.json');
    await file.writeAsString(
      jsonEncode(
        nodes.map((n) => n.toJson(includeSecrets: !useVault)).toList(),
      ),
    );
    await FilePermissions.restrictToOwner(file.path);
  }
}
