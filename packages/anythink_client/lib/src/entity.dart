import 'auth.dart';
import 'filter.dart';
import 'models.dart';
import 'transport.dart';

/// Reads and writes the records of one entity.
///
/// What the user can see and change is decided on the server, by their role and
/// the entity's row-level security.
final class AnythinkEntity<T> {
  /// Made by `AnythinkClient.entity`.
  AnythinkEntity.internal(this._auth, this.name, this._fromJson);

  final AnythinkAuth _auth;
  final String name;
  final T Function(Map<String, Object?> json) _fromJson;

  List<String> get _path => ['entities', name, 'items'];

  /// Fetches one page. [pageSize] can be 1 to 1000.
  Future<AnythinkPage<T>> list({
    Iterable<Filter> where = const [],
    int page = 1,
    int pageSize = 25,
    String? sortBy,
    bool descending = false,
    List<String>? fields,
  }) async {
    RangeError.checkValueInInterval(pageSize, 1, 1000, 'pageSize');
    final response = await _auth.sendAuthorized(
      'GET',
      _path,
      query: {
        ...Filter.toQuery(where),
        'page': '$page',
        'pageSize': '$pageSize',
        'sortBy': ?sortBy,
        'sortDirection': descending ? 'desc' : 'asc',
        'fields': ?fields?.join(','),
      },
    );
    return AnythinkPage.fromJson(decodeObject(response), _fromJson);
  }

  /// Every matching record, fetching further pages only as they are needed.
  Stream<T> all({
    Iterable<Filter> where = const [],
    int pageSize = 100,
    String? sortBy,
    bool descending = false,
  }) async* {
    for (var page = 1; ; page++) {
      final result = await list(
        where: where,
        page: page,
        pageSize: pageSize,
        sortBy: sortBy,
        descending: descending,
      );
      yield* Stream.fromIterable(result.items);
      if (!result.hasNextPage) return;
    }
  }

  Future<T> get(int id) async => _fromJson(
    decodeObject(await _auth.sendAuthorized('GET', [..._path, '$id'])),
  );

  Future<T> create(Map<String, Object?> values) async => _fromJson(
    decodeObject(await _auth.sendAuthorized('POST', _path, body: values)),
  );

  /// Changes only the fields in [values]. The API sends no record back, so call
  /// [get] if you need the stored result.
  Future<void> update(int id, Map<String, Object?> values) =>
      _auth.sendAuthorized('PUT', [..._path, '$id'], body: values);

  /// Deletes a record permanently.
  ///
  /// The API also reports success for a record that does not exist or that the
  /// user cannot see. Nothing is deleted then.
  Future<void> delete(int id) =>
      _auth.sendAuthorized('DELETE', [..._path, '$id']);
}
