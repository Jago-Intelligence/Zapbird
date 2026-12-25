/// Hides credentials in text that is about to leave the place it was made, such
/// as a project's output or an error on its way to a terminal or a report.
///
/// It works on the look of a value, so it can miss a secret in an unusual form.
/// It is the second line of defence: the first is that a project holding
/// server-side keys is refused before it is sent to a phone.
abstract final class SecretRedactor {
  static const hidden = '[hidden';

  static final _known = <(String, RegExp)>[
    (
      'private key',
      RegExp(
        r'-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|$)',
      ),
    ),
    ('stripe key', RegExp(r'\b[sr]k_(?:live|test)_[0-9A-Za-z]{16,}')),
    ('aws key', RegExp(r'\b(?:AKIA|ASIA)[0-9A-Z]{16}\b')),
    ('github token', RegExp(r'\bgh[pousr]_[A-Za-z0-9]{30,}')),
    ('slack token', RegExp(r'\bxox[abprs]-[0-9A-Za-z-]{10,}')),
    ('sendgrid key', RegExp(r'\bSG\.[A-Za-z0-9_-]{16,}\.[A-Za-z0-9_-]{16,}')),
    ('sentry token', RegExp(r'\bsntry[su]_[A-Za-z0-9+/=_-]{30,}')),
    ('api key', RegExp(r'\bsk-(?:ant-|proj-)?[A-Za-z0-9_-]{20,}')),
    ('twilio key', RegExp(r'\bSK[0-9a-f]{32}\b')),
    ('google api key', RegExp(r'\bAIza[0-9A-Za-z_-]{30,}')),
    (
      'token',
      RegExp(r'\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}'),
    ),
  ];

  static final _bearer = RegExp(
    r'(\b(?:Bearer|Basic)\s+)[A-Za-z0-9._~+/=-]{12,}',
    caseSensitive: false,
  );

  static final _assigned = RegExp(
    r'''(["']?\b[A-Za-z0-9_.-]*(?:api[_-]?key|apikey|secret|password|passwd|token|authorization|credential|private[_-]?key)[A-Za-z0-9_.-]*\b["']?\s*[:=]\s*["']?)([^\s"',;&)}\]]{6,})''',
    caseSensitive: false,
  );

  static String redact(String text) {
    var result = text;
    for (final (kind, pattern) in _known) {
      result = result.replaceAll(pattern, '$hidden $kind]');
    }
    result = result.replaceAllMapped(_bearer, (m) => '${m[1]}$hidden token]');
    result = result.replaceAllMapped(_assigned, (m) {
      final value = m[2]!;
      return value.startsWith(hidden) ? m[0]! : '${m[1]}$hidden]';
    });
    return result;
  }
}
