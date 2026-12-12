/// A strict validator for the subset of JSON Schema used for tool arguments.
///
/// Supported keywords: type, enum, properties, required, additionalProperties,
/// items, minimum, maximum, minLength, maxLength, minItems, maxItems.
///
/// It fails closed: an object schema rejects properties it does not declare
/// (unless `additionalProperties` says otherwise) and an unrecognised `type`
/// never matches.
abstract final class SchemaValidator {
  /// Returns one message per violation; an empty list means [value] is valid.
  static List<String> validate(Map<String, dynamic> schema, Object? value) {
    final errors = <String>[];
    _check(schema, value, r'$', errors);
    return errors;
  }

  static void _check(
    Map<String, dynamic> schema,
    Object? value,
    String path,
    List<String> errors,
  ) {
    final type = schema['type'];
    if (type is String && !_matchesType(type, value)) {
      errors.add('$path: expected $type, got ${_typeName(value)}');
      return;
    }

    final allowed = schema['enum'];
    if (allowed is List && !allowed.contains(value)) {
      errors.add('$path: must be one of $allowed');
    }

    if (value is num) {
      final min = schema['minimum'];
      final max = schema['maximum'];
      if (min is num && value < min) errors.add('$path: must be >= $min');
      if (max is num && value > max) errors.add('$path: must be <= $max');
    }

    if (value is String) {
      final min = schema['minLength'];
      final max = schema['maxLength'];
      if (min is int && value.length < min) {
        errors.add('$path: must be at least $min characters');
      }
      if (max is int && value.length > max) {
        errors.add('$path: must be at most $max characters');
      }
    }

    if (value is Map &&
        (type == 'object' || schema.containsKey('properties'))) {
      _checkObject(schema, value, path, errors);
    }

    if (value is List) {
      _checkArray(schema, value, path, errors);
    }
  }

  static void _checkObject(
    Map<String, dynamic> schema,
    Map<dynamic, dynamic> value,
    String path,
    List<String> errors,
  ) {
    final declared = schema['properties'];
    final properties = declared is Map ? declared : const <String, dynamic>{};

    final required = schema['required'];
    if (required is List) {
      for (final name in required.whereType<String>()) {
        if (!value.containsKey(name)) {
          errors.add('$path.$name: required property is missing');
        }
      }
    }

    final additional = schema['additionalProperties'];
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        errors.add('$path: property names must be strings');
        continue;
      }
      final propertySchema = properties[key];
      if (propertySchema is Map) {
        _check(
          Map<String, dynamic>.from(propertySchema),
          entry.value,
          '$path.$key',
          errors,
        );
      } else if (additional == true) {
        continue;
      } else if (additional is Map) {
        _check(
          Map<String, dynamic>.from(additional),
          entry.value,
          '$path.$key',
          errors,
        );
      } else {
        errors.add('$path.$key: unknown property');
      }
    }
  }

  static void _checkArray(
    Map<String, dynamic> schema,
    List<dynamic> value,
    String path,
    List<String> errors,
  ) {
    final min = schema['minItems'];
    final max = schema['maxItems'];
    if (min is int && value.length < min) {
      errors.add('$path: must contain at least $min items');
    }
    if (max is int && value.length > max) {
      errors.add('$path: must contain at most $max items');
    }
    final items = schema['items'];
    if (items is Map) {
      final itemSchema = Map<String, dynamic>.from(items);
      for (var i = 0; i < value.length; i++) {
        _check(itemSchema, value[i], '$path[$i]', errors);
      }
    }
  }

  static bool _matchesType(String type, Object? value) => switch (type) {
        'string' => value is String,
        'integer' => value is int ||
            (value is double &&
                value.isFinite &&
                value == value.truncateToDouble()),
        'number' => value is num && (value is! double || value.isFinite),
        'boolean' => value is bool,
        'object' => value is Map,
        'array' => value is List,
        'null' => value == null,
        _ => false,
      };

  static String _typeName(Object? value) => switch (value) {
        null => 'null',
        String() => 'string',
        int() => 'integer',
        num() => 'number',
        bool() => 'boolean',
        Map() => 'object',
        List() => 'array',
        _ => value.runtimeType.toString(),
      };
}
