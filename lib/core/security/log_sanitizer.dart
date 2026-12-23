/// Redacts credentials, proxy share links, UUIDs, API tokens and subscription
/// URLs before log messages are persisted to disk.
class LogSanitizer {
  LogSanitizer._();

  static final _proxyUriRe = RegExp(
    r'\b(?:vless|vmess|trojan|ss|shadowsocks)://[^\s"<>]+',
    caseSensitive: false,
  );
  static final _bearerRe = RegExp(
    r'(Authorization\s*:\s*Bearer\s+)[^\s,;"]+',
    caseSensitive: false,
  );
  static final _querySecretRe = RegExp(
    r'([?&](?:token|secret|password|pass|pwd|key|pbk|sid|auth|api_key)=)[^&\s"<>]+',
    caseSensitive: false,
  );
  static final _kvSecretRe = RegExp(
    r'((?:password|secret|uuid|public_key|short_id|clashApiSecret)\s*[:=]\s*"?)[^\s",;}\]]+',
    caseSensitive: false,
  );
  static final _uuidRe = RegExp(
    r'\b[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\b',
  );
  static final _subUrlRe = RegExp(
    r'https?://[^\s"<>]*(?:/sub/|/subscribe|/link/|/profile/|token=|key=)[^\s"<>]*',
    caseSensitive: false,
  );

  static String sanitize(String input) {
    var out = input;
    out = out.replaceAllMapped(
      _proxyUriRe,
      (m) {
        final scheme = m.group(0)!.split('://').first;
        return '$scheme://[REDACTED]';
      },
    );
    out = out.replaceAll(_subUrlRe, 'https://[REDACTED_SUBSCRIPTION_URL]');
    out = out.replaceAllMapped(_bearerRe, (m) => '${m.group(1)}[REDACTED]');
    out = out.replaceAllMapped(_querySecretRe, (m) => '${m.group(1)}[REDACTED]');
    out = out.replaceAllMapped(_kvSecretRe, (m) => '${m.group(1)}[REDACTED]');
    out = out.replaceAll(_uuidRe, '[REDACTED_UUID]');
    return out;
  }
}
