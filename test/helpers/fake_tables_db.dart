import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;

/// An in-memory stand-in for Appwrite [TablesDB] covering the subset of
/// operations used by farmer sync. Queries are parsed from the SDK's JSON
/// query strings so tests exercise the same filters/ordering the app sends.
class FakeTablesDB implements TablesDB {
  final Map<String, Map<String, Map<String, dynamic>>> _tables = {};
  final List<CreateRowCall> createCalls = [];
  final List<UpdateRowCall> updateCalls = [];
  final List<DeleteRowCall> deleteCalls = [];
  final List<ListRowsCall> listCalls = [];

  /// Unique indexes per table, e.g. `{'farmer_observations': [['userId', 'localKey']]}`.
  final Map<String, List<List<String>>> uniqueIndexes = {};

  /// Optional hook to throw a simulated Appwrite error before a create.
  AppwriteException? Function(String tableId, String rowId, Map data)?
  onCreateRow;

  /// Optional hook to throw a simulated Appwrite error before a list.
  AppwriteException? Function(String tableId, List<String>? queries)?
  onListRows;

  void seedRow(
    String tableId,
    String rowId,
    Map<String, dynamic> data, {
    List<String> permissions = const [],
  }) {
    final table = _tables.putIfAbsent(tableId, () => {});
    table[rowId] = Map<String, dynamic>.from(data);
  }

  List<Map<String, dynamic>> rowsOf(String tableId) =>
      (_tables[tableId] ?? const {}).values
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);

  models.Row _toRow(String tableId, String rowId, Map<String, dynamic> data) {
    final now = DateTime.now().toUtc().toIso8601String();
    return models.Row.fromMap({
      r'$id': rowId,
      r'$sequence': rowId,
      r'$tableId': tableId,
      r'$databaseId': 'agrilink',
      r'$createdAt': now,
      r'$updatedAt': now,
      r'$permissions': const <String>[],
      'data': Map<String, dynamic>.from(data),
    });
  }

  @override
  Future<models.Row> createRow({
    required String databaseId,
    required String tableId,
    required String rowId,
    required Map data,
    List<String>? permissions,
    String? transactionId,
  }) async {
    final copy = Map<String, dynamic>.from(data);
    createCalls.add(
      CreateRowCall(
        tableId: tableId,
        rowId: rowId,
        data: copy,
        permissions: permissions,
      ),
    );
    final injected = onCreateRow?.call(tableId, rowId, copy);
    if (injected != null) throw injected;

    final table = _tables.putIfAbsent(tableId, () => {});
    if (table.containsKey(rowId)) {
      throw AppwriteException(
        'Row with the requested ID already exists.',
        409,
        'row_already_exists',
      );
    }
    for (final fields in uniqueIndexes[tableId] ?? const <List<String>>[]) {
      final candidate = fields.map((f) => copy[f]).toList();
      if (candidate.any((v) => v == null || (v is String && v.isEmpty))) {
        continue;
      }
      final collision = table.values.any((existing) {
        final values = fields.map((f) => existing[f]).toList();
        for (var i = 0; i < fields.length; i++) {
          if (values[i] != candidate[i]) return false;
        }
        return true;
      });
      if (collision) {
        throw AppwriteException(
          'Unique index conflict on ${fields.join(', ')}.',
          409,
          'row_unique_index_conflict',
        );
      }
    }
    table[rowId] = copy;
    return _toRow(tableId, rowId, copy);
  }

  @override
  Future<models.Row> updateRow({
    required String databaseId,
    required String tableId,
    required String rowId,
    Map? data,
    List<String>? permissions,
    String? transactionId,
  }) async {
    final copy = data == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(data);
    updateCalls.add(UpdateRowCall(tableId: tableId, rowId: rowId, data: copy));
    final table = _tables[tableId];
    if (table == null || !table.containsKey(rowId)) {
      throw AppwriteException('Row not found.', 404, 'row_not_found');
    }
    table[rowId]!.addAll(copy);
    return _toRow(tableId, rowId, table[rowId]!);
  }

  @override
  Future<dynamic> deleteRow({
    required String databaseId,
    required String tableId,
    required String rowId,
    String? transactionId,
  }) async {
    deleteCalls.add(DeleteRowCall(tableId: tableId, rowId: rowId));
    _tables[tableId]?.remove(rowId);
    return null;
  }

  @override
  Future<models.RowList> listRows({
    required String databaseId,
    required String tableId,
    List<String>? queries,
    String? transactionId,
    bool? total,
    int? ttl,
  }) async {
    listCalls.add(ListRowsCall(tableId: tableId, queries: queries ?? const []));
    final injected = onListRows?.call(tableId, queries);
    if (injected != null) throw injected;
    var rows = (_tables[tableId] ?? const {}).entries
        .map(
          (entry) => _toRow(
            tableId,
            entry.key,
            Map<String, dynamic>.from(entry.value),
          ),
        )
        .toList();

    final parsed = (queries ?? const <String>[])
        .map((q) => jsonDecode(q) as Map<String, dynamic>)
        .toList();

    for (final query in parsed) {
      final method = query['method'];
      final attribute = query['attribute'] as String?;
      final values = query['values'] as List? ?? const [];
      switch (method) {
        case 'equal':
          if (attribute == null) break;
          rows = rows.where((row) {
            final value = row.data[attribute];
            return values.any((v) => v == value);
          }).toList();
        case 'orderDesc':
          if (attribute == null) break;
          rows.sort((a, b) => _compare(b.data[attribute], a.data[attribute]));
        case 'orderAsc':
          if (attribute == null) break;
          rows.sort((a, b) => _compare(a.data[attribute], b.data[attribute]));
        case 'limit':
          final limit = values.isEmpty ? null : (values.first as num).toInt();
          if (limit != null && limit < rows.length) {
            rows = rows.take(limit).toList();
          }
        case 'cursorAfter':
          final cursor = values.isEmpty ? null : values.first;
          final index = rows.indexWhere((row) => row.$id == cursor);
          if (index >= 0) {
            rows = rows.sublist(index + 1);
          }
      }
    }

    return models.RowList(total: rows.length, rows: rows);
  }

  int _compare(Object? a, Object? b) {
    if (a == null && b == null) return 0;
    if (a == null) return -1;
    if (b == null) return 1;
    if (a is num && b is num) return a.compareTo(b);
    return a.toString().compareTo(b.toString());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class CreateRowCall {
  CreateRowCall({
    required this.tableId,
    required this.rowId,
    required this.data,
    required this.permissions,
  });

  final String tableId;
  final String rowId;
  final Map<String, dynamic> data;
  final List<String>? permissions;
}

class UpdateRowCall {
  UpdateRowCall({
    required this.tableId,
    required this.rowId,
    required this.data,
  });

  final String tableId;
  final String rowId;
  final Map<String, dynamic> data;
}

class DeleteRowCall {
  DeleteRowCall({required this.tableId, required this.rowId});

  final String tableId;
  final String rowId;
}

class ListRowsCall {
  ListRowsCall({required this.tableId, required this.queries});

  final String tableId;
  final List<String> queries;

  List<Map<String, dynamic>> get parsedQueries =>
      queries.map((q) => jsonDecode(q) as Map<String, dynamic>).toList();
}
