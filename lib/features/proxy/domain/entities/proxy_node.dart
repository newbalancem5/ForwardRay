import 'package:equatable/equatable.dart';

/// Supported proxy protocols.
enum ProxyProtocol { vless, vmess, trojan, shadowsocks }

extension ProxyProtocolX on ProxyProtocol {
  String get label => switch (this) {
        ProxyProtocol.vless => 'VLESS',
        ProxyProtocol.vmess => 'VMess',
        ProxyProtocol.trojan => 'Trojan',
        ProxyProtocol.shadowsocks => 'Shadowsocks',
      };

  /// sing-box outbound `type` value.
  String get singBoxType => switch (this) {
        ProxyProtocol.vless => 'vless',
        ProxyProtocol.vmess => 'vmess',
        ProxyProtocol.trojan => 'trojan',
        ProxyProtocol.shadowsocks => 'shadowsocks',
      };

  static ProxyProtocol fromString(String s) => switch (s.toLowerCase()) {
        'vless' => ProxyProtocol.vless,
        'vmess' => ProxyProtocol.vmess,
        'trojan' => ProxyProtocol.trojan,
        'shadowsocks' || 'ss' => ProxyProtocol.shadowsocks,
        _ => throw ArgumentError('Unknown protocol: $s'),
      };
}

/// Immutable proxy server description (pure domain entity, no I/O concerns).
class ProxyNode extends Equatable {
  const ProxyNode({
    required this.id,
    required this.name,
    required this.protocol,
    required this.server,
    required this.port,
    this.uuid = '',
    this.password = '',
    this.method = '',
    this.alterId = 0,
    this.encryption = 'auto',
    this.flow = '',
    this.security = 'none', // none | tls | reality
    this.sni = '',
    this.alpn = const [],
    this.fingerprint = '',
    this.allowInsecure = false,
    this.realityPublicKey = '',
    this.realityShortId = '',
    this.network = 'tcp', // tcp | ws | grpc | http | httpupgrade
    this.wsPath = '/',
    this.wsHost = '',
    this.grpcServiceName = '',
    this.subscriptionId,
    this.rawLink = '',
    this.isFavorite = false,
    this.country = '',
  });

  final String id;
  final String name;
  final ProxyProtocol protocol;
  final String server;
  final int port;

  final String uuid;
  final String password;
  final String method;
  final int alterId;
  final String encryption;
  final String flow;

  final String security;
  final String sni;
  final List<String> alpn;
  final String fingerprint;
  final bool allowInsecure;
  final String realityPublicKey;
  final String realityShortId;

  final String network;
  final String wsPath;
  final String wsHost;
  final String grpcServiceName;

  /// Subscription this node came from, or null if added manually.
  final String? subscriptionId;
  final String rawLink;
  final bool isFavorite;
  final String country;

  bool get isTls => security == 'tls' || security == 'reality';
  String get displayServer => '$server:$port';

  /// Canonical fingerprint used to detect duplicate servers on import (5.11).
  String get dedupeKey => [
        protocol.name,
        server.trim().toLowerCase(),
        '$port',
        uuid.trim(),
        password,
        method.toLowerCase(),
        security.toLowerCase(),
        sni.trim().toLowerCase(),
        network.toLowerCase(),
        wsPath,
        grpcServiceName,
        realityPublicKey,
      ].join('|');

  /// Best-effort 2-letter country code or country label extracted from
  /// [country], flag emojis (e.g. `🇳🇱`), or common tags in [name].
  String get effectiveCountry {
    if (country.trim().isNotEmpty) return country.trim().toUpperCase();
    // Regional indicator pair (e.g. 🇳🇱 -> NL).
    final runes = name.runes.toList();
    for (var i = 0; i + 1 < runes.length; i++) {
      final a = runes[i];
      final b = runes[i + 1];
      if (a >= 0x1F1E6 && a <= 0x1F1FF && b >= 0x1F1E6 && b <= 0x1F1FF) {
        return String.fromCharCodes([
          0x41 + (a - 0x1F1E6),
          0x41 + (b - 0x1F1E6),
        ]);
      }
    }
    // Common bracketed or prefix ISO code, e.g. "[DE]", "(US)", "NL-01".
    final m = RegExp(r'(?:^|[\[\(\s\-_])([A-Z]{2})(?:[\]\)\s\-_0-9]|$)')
        .firstMatch(name);
    if (m != null) return m.group(1)!;
    return '';
  }

  ProxyNode copyWith({
    String? name,
    String? subscriptionId,
    bool? isFavorite,
    String? country,
    String? uuid,
    String? password,
    String? realityPublicKey,
    String? realityShortId,
    String? rawLink,
  }) =>
      ProxyNode(
        id: id,
        name: name ?? this.name,
        protocol: protocol,
        server: server,
        port: port,
        uuid: uuid ?? this.uuid,
        password: password ?? this.password,
        method: method,
        alterId: alterId,
        encryption: encryption,
        flow: flow,
        security: security,
        sni: sni,
        alpn: alpn,
        fingerprint: fingerprint,
        allowInsecure: allowInsecure,
        realityPublicKey: realityPublicKey ?? this.realityPublicKey,
        realityShortId: realityShortId ?? this.realityShortId,
        network: network,
        wsPath: wsPath,
        wsHost: wsHost,
        grpcServiceName: grpcServiceName,
        subscriptionId: subscriptionId ?? this.subscriptionId,
        rawLink: rawLink ?? this.rawLink,
        isFavorite: isFavorite ?? this.isFavorite,
        country: country ?? this.country,
      );

  @override
  List<Object?> get props => [
        id,
        name,
        protocol,
        server,
        port,
        uuid,
        password,
        method,
        alterId,
        encryption,
        flow,
        security,
        sni,
        alpn,
        fingerprint,
        allowInsecure,
        realityPublicKey,
        realityShortId,
        network,
        wsPath,
        wsHost,
        grpcServiceName,
        subscriptionId,
        rawLink,
        isFavorite,
        country,
      ];
}
