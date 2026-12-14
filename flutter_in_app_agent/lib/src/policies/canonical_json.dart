import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Serialises [value] to JSON with sorted object keys and whole-number
/// doubles written as integers, so equal data always yields equal text.
String canonicalJson(Object? value) {
  final buffer = StringBuffer();
  _write(value, buffer);
  return buffer.toString();
}

void _write(Object? value, StringBuffer out) {
  if (value is Map) {
    final entries = value.entries.toList()
      ..sort((a, b) => '${a.key}'.compareTo('${b.key}'));
    out.write('{');
    for (var i = 0; i < entries.length; i++) {
      if (i > 0) out.write(',');
      out
        ..write(jsonEncode('${entries[i].key}'))
        ..write(':');
      _write(entries[i].value, out);
    }
    out.write('}');
  } else if (value is List) {
    out.write('[');
    for (var i = 0; i < value.length; i++) {
      if (i > 0) out.write(',');
      _write(value[i], out);
    }
    out.write(']');
  } else if (value is double &&
      value.isFinite &&
      value == value.truncateToDouble()) {
    out.write(value.toInt().toString());
  } else if (value == null ||
      value is String ||
      value is bool ||
      (value is num && (value is! double || value.isFinite))) {
    out.write(jsonEncode(value));
  } else {
    out.write(jsonEncode('$value'));
  }
}

String _sha256(String text) => sha256.convert(utf8.encode(text)).toString();

/// A stable fingerprint of one tool call: the tool name plus its arguments.
/// Approvals are bound to it, so changing any argument invalidates them.
String argumentsHash(String toolName, Map<String, dynamic> arguments) =>
    _sha256(canonicalJson({'tool': toolName, 'arguments': arguments}));

/// The key handed to tools for backend de-duplication. The same call (same
/// tool, same arguments) within one request always gets the same key, so a
/// backend that honours it executes the operation at most once.
String idempotencyKeyFor(String executionId, String callHash) =>
    'iaa_${_sha256('$executionId:$callHash').substring(0, 32)}';
