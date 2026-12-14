/// Removes personal data and secrets from text before it reaches traces or
/// logs. Redaction applies only to what is *recorded*; tools and the model
/// still receive the original values.
///
/// This is a best-effort safety net, not a guarantee: patterns cannot catch
/// every kind of personal data. Add [RedactionRule]s for your own domain, or
/// turn argument recording off.
abstract class Redactor {
  const Redactor();

  /// Returns [text] with sensitive substrings replaced.
  String redact(String text);

  /// Whether a map key marks its value as sensitive regardless of content.
  bool isSensitiveKey(String key) => false;

  /// Redacts a JSON-like value: strings are scanned, values under sensitive
  /// keys are replaced entirely, and maps and lists are walked recursively.
  /// The input is never modified.
  Object? redactValue(Object? value) {
    if (value is String) return redact(value);
    if (value is Map<Object?, Object?>) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': isSensitiveKey('${entry.key}')
              ? kRedactedValue
              : redactValue(entry.value),
      };
    }
    if (value is List<Object?>) {
      return <Object?>[for (final item in value) redactValue(item)];
    }
    return value;
  }
}

/// What replaces a value stored under a sensitive key.
const String kRedactedValue = '[REDACTED]';

/// Records everything as-is. Only for local debugging.
class NoRedactor extends Redactor {
  const NoRedactor();

  @override
  String redact(String text) => text;

  @override
  Object? redactValue(Object? value) => value;
}

/// One pattern-based redaction.
class RedactionRule {
  RedactionRule({
    required this.name,
    required this.pattern,
    this.accept,
    this.replace,
  });

  /// Used in the default replacement: `[REDACTED:name]`.
  final String name;

  final RegExp pattern;

  /// Optional second check on a match (a checksum, say). Matches it rejects
  /// are left untouched.
  final bool Function(String match)? accept;

  /// Builds the replacement; defaults to `[REDACTED:name]`.
  final String Function(Match match)? replace;

  String apply(String input) {
    final accept = this.accept;
    final replace = this.replace;
    return input.replaceAllMapped(pattern, (match) {
      final text = match[0]!;
      if (accept != null && !accept(text)) return text;
      return replace != null ? replace(match) : '[REDACTED:$name]';
    });
  }
}

/// Redacts the common cases: bearer tokens, API keys, `password=...` style
/// pairs, emails, payment card numbers (checksum-validated) and international
/// style phone numbers.
class DefaultRedactor extends Redactor {
  DefaultRedactor({
    Iterable<RedactionRule> extraRules = const <RedactionRule>[],
    Iterable<String> extraSensitiveKeys = const <String>[],
  })  : _rules = <RedactionRule>[..._builtInRules, ...extraRules],
        _extraKeys = <String>{
          for (final key in extraSensitiveKeys) _normalizeKey(key),
        };

  final List<RedactionRule> _rules;
  final Set<String> _extraKeys;

  @override
  String redact(String text) {
    var result = text;
    for (final rule in _rules) {
      result = rule.apply(result);
    }
    return result;
  }

  @override
  bool isSensitiveKey(String key) {
    final normalized = _normalizeKey(key);
    if (normalized == 'pin') return true;
    if (_extraKeys.contains(normalized)) return true;
    for (final fragment in _sensitiveKeyFragments) {
      if (normalized.contains(fragment)) return true;
    }
    return false;
  }

  static String _normalizeKey(String key) =>
      key.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');

  static const List<String> _sensitiveKeyFragments = <String>[
    'password',
    'passwd',
    'secret',
    'token',
    'apikey',
    'authorization',
    'cookie',
    'cvv',
    'cvc',
    'cardnumber',
    'creditcard',
    'ssn',
  ];

  static final List<RedactionRule> _builtInRules = <RedactionRule>[
    RedactionRule(
      name: 'token',
      pattern: RegExp(
        r'\bbearer\s+[A-Za-z0-9._~+/=\-]{8,}',
        caseSensitive: false,
      ),
      replace: (_) => 'Bearer [REDACTED:token]',
    ),
    RedactionRule(
      name: 'api_key',
      pattern: RegExp(r'\b(?:sk-[A-Za-z0-9_\-]{16,}|AIza[0-9A-Za-z_\-]{30,})'),
    ),
    RedactionRule(
      name: 'secret',
      pattern: RegExp(
        r'''\b(\w*(?:password|passwd|secret|token|api[_-]?key))(["']?\s*[:=]\s*["']?)([^\s"',;&]+)''',
        caseSensitive: false,
      ),
      replace: (match) => '${match[1]}${match[2]}$kRedactedValue',
    ),
    RedactionRule(
      name: 'email',
      pattern: RegExp(
        r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}',
      ),
    ),
    RedactionRule(
      name: 'card',
      pattern: RegExp(r'\b(?:\d[ \-]?){12,18}\d\b'),
      accept: _isPaymentCard,
    ),
    RedactionRule(
      name: 'phone',
      pattern: RegExp(r'(?<![\w.])(?:\+\d|0\d)[\d ()\-.]{7,17}\d'),
      accept: _isPhoneNumber,
    ),
  ];
}

bool _isPaymentCard(String match) {
  final digits = match.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.length < 13 || digits.length > 19) return false;
  var sum = 0;
  var doubleIt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var digit = digits.codeUnitAt(i) - 0x30;
    if (doubleIt) {
      digit *= 2;
      if (digit > 9) digit -= 9;
    }
    sum += digit;
    doubleIt = !doubleIt;
  }
  return sum % 10 == 0;
}

bool _isPhoneNumber(String match) {
  final digits = match.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.length >= 9 && digits.length <= 15;
}
