import 'package:meta/meta.dart';

/// One condition in a record list request.
///
/// Conditions on different fields are joined with AND. Two comparisons on the
/// same field make a range:
///
/// ```dart
/// where: [Filter.gte('total', 6), Filter.lt('total', 30)]
/// ```
///
/// Other operators can be used once per field. The docs say that two conditions
/// on one field must both hold, but against the live API a second `contains` did
/// not narrow the result, so that throws an [ArgumentError].
///
/// The API separates conditions with a comma and has no documented way to
/// escape one, so a text value that contains a comma throws an [ArgumentError]
/// here instead of quietly matching the wrong records.
@immutable
final class Filter {
  Filter.equals(this.field, Object value) : expression = _encode(value);
  Filter.notEquals(this.field, Object value)
    : expression = '!${_encode(value)}';
  Filter.gt(this.field, Object value) : expression = 'GT:${_encode(value)}';
  Filter.gte(this.field, Object value) : expression = 'GTE:${_encode(value)}';
  Filter.lt(this.field, Object value) : expression = 'LT:${_encode(value)}';
  Filter.lte(this.field, Object value) : expression = 'LTE:${_encode(value)}';
  Filter.contains(this.field, String value)
    : expression = 'C:${_encode(value)}';
  Filter.notContains(this.field, String value)
    : expression = 'NC:${_encode(value)}';
  Filter.startsWith(this.field, String value)
    : expression = 'SW:${_encode(value)}';
  Filter.endsWith(this.field, String value)
    : expression = 'EW:${_encode(value)}';
  Filter.isIn(this.field, Iterable<Object> values)
    : expression = 'IN:${values.map(_encode).join(',')}';

  final String field;

  /// The value as it goes in the query string, before URL encoding.
  final String expression;

  static String _encode(Object value) {
    if (value is DateTime) {
      // The API takes whole seconds in UTC.
      return '${value.toUtc().toIso8601String().split('.').first}Z';
    }
    final text = '$value';
    if (text.contains(',')) {
      throw ArgumentError.value(
        value,
        'value',
        'Anythink list filters cannot hold a comma',
      );
    }
    return text;
  }

  static bool _isComparison(String expression) =>
      expression.startsWith(RegExp('(GT|GTE|LT|LTE):'));

  /// Joins [filters] into query parameters, one per field.
  static Map<String, String> toQuery(Iterable<Filter> filters) {
    final query = <String, String>{};
    for (final filter in filters) {
      final existing = query[filter.field];
      if (existing == null) {
        query[filter.field] = filter.expression;
      } else if (_isComparison(existing) && _isComparison(filter.expression)) {
        query[filter.field] = '$existing,${filter.expression}';
      } else {
        throw ArgumentError(
          'Only comparisons can be combined on one field: ${filter.field}',
        );
      }
    }
    return query;
  }
}
