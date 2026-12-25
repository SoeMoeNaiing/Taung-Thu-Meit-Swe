import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;

class _FakeTransaction {
  _FakeTransaction({
    required this.id,
    required this.tables,
    required this.createdAt,
    required this.updatedAt,
    required this.expiresAt,
  });

  final String id;
  Map<String, Map<String, Map<String, dynamic>>> tables;
  int operations = 0;
  String status = 'pending';
  final String createdAt;
  String updatedAt;
  final String expiresAt;

  models.Transaction toModel() => models.Transaction.fromMap({
    r'$id': id,
    r'$createdAt': createdAt,
    r'$updatedAt': updatedAt,
    'status': status,
    'operations': operations,
    'expiresAt': expiresAt,
  });
}

/// An in-memory stand-in for Appwrite [TablesDB] covering the subset of
/// operations used by farmer sync. Queries are parsed from the SDK's JSON
/// query strings so tests exercise the same filters/ordering the app sends.
class FakeTablesDB implements TablesDB {
  Map<String, Map<String, Map<String, dynamic>>> _tables = {};
  final Map<String, _FakeTransaction> _transactions = {};
  int _txCounter = 0;

  final List<CreateRowCall> createCalls = [];
  final List<UpdateRowCall> updateCalls = [];
  final List<DeleteRowCall> deleteCalls = [];
  final List<ListRowsCall> listCalls = [];
  final List<GetRowCall> getRowCalls = [];
  final List<CreateTransactionCall> createTransactionCalls = [];
  final List<UpdateTransactionCall> updateTransactionCalls = [];

  /// Unique indexes per table, e.g. `{'farmer_observations': [['userId', 'localKey']]}`.
  final Map<String, List<List<String>>> uniqueIndexes = {};

  /// Optional hook to throw a simulated Appwrite error before a create.
  AppwriteException? Function(String tableId, String rowId, Map data)?
  onCreateRow;

  /// Optional hook to throw a simulated Appwrite error before a list.
  AppwriteException? Function(String tableId, List<String>? queries)?
  onListRows;

  /// Optional hooks to simulate network/server failures on other operations.
  Object? Function(String tableId, String rowId)? onGetRow;
  Object? Function(String tableId, String rowId, Map data)? onUpdateRow;
  Object? Function(String tableId, String rowId)? onDeleteRow;
  Object? Function()? onCreateTransaction;
  Object? Function(String transactionId, bool? commit, bool? rollback)?
  onUpdateTransaction;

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

  Map<String, Map<String, Map<String, dynamic>>> _tablesFor(
    String? transactionId,
  ) {
    if (transactionId == null) return _tables;
    final tx = _transactions[transactionId];
    if (tx == null) {
      throw AppwriteException('Transaction not found.', 404, 'tx_not_found');
    }
    return tx.tables;
  }

  void _countOperation(String? transactionId) {
    if (transactionId == null) return;
    final tx = _transactions[transactionId];
    if (tx != null) tx.operations++;
  }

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
        transactionId: transactionId,
      ),
    );
    final injected = onCreateRow?.call(tableId, rowId, copy);
    if (injected != null) throw injected;

    final tables = _tablesFor(transactionId);
    final table = tables.putIfAbsent(tableId, () => {});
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
    _countOperation(transactionId);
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
    updateCalls.add(
      UpdateRowCall(
        tableId: tableId,
        rowId: rowId,
        data: copy,
        transactionId: transactionId,
      ),
    );
    final injected = onUpdateRow?.call(tableId, rowId, copy);
    if (injected != null) throw injected;
    final tables = _tablesFor(transactionId);
    final table = tables[tableId];
    if (table == null || !table.containsKey(rowId)) {
      throw AppwriteException('Row not found.', 404, 'row_not_found');
    }
    table[rowId]!.addAll(copy);
    _countOperation(transactionId);
    return _toRow(tableId, rowId, table[rowId]!);
  }

  @override
  Future<models.Row> getRow({
    required String databaseId,
    required String tableId,
    required String rowId,
    List<String>? queries,
    String? transactionId,
  }) async {
    getRowCalls.add(
      GetRowCall(
        tableId: tableId,
        rowId: rowId,
        transactionId: transactionId,
      ),
    );
    final injected = onGetRow?.call(tableId, rowId);
    if (injected != null) throw injected;
    final tables = _tablesFor(transactionId);
    final row = tables[tableId]?[rowId];
    if (row == null) {
      throw AppwriteException('Row not found.', 404, 'row_not_found');
    }
    return _toRow(tableId, rowId, row);
  }

  @override
  Future<dynamic> deleteRow({
    required String databaseId,
    required String tableId,
    required String rowId,
    String? transactionId,
  }) async {
    deleteCalls.add(
      DeleteRowCall(
        tableId: tableId,
        rowId: rowId,
        transactionId: transactionId,
      ),
    );
    final injected = onDeleteRow?.call(tableId, rowId);
    if (injected != null) throw injected;
    final tables = _tablesFor(transactionId);
    tables[tableId]?.remove(rowId);
    _countOperation(transactionId);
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
    listCalls.add(
      ListRowsCall(
        tableId: tableId,
        queries: queries ?? const [],
        transactionId: transactionId,
      ),
    );
    final injected = onListRows?.call(tableId, queries);
    if (injected != null) throw injected;
    final tables = _tablesFor(transactionId);
    var rows = (tables[tableId] ?? const {}).entries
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

  @override
  Future<models.Transaction> createTransaction({int? ttl}) async {
    createTransactionCalls.add(CreateTransactionCall(ttl: ttl));
    final injected = onCreateTransaction?.call();
    if (injected != null) throw injected;
    final id = 'tx-${++_txCounter}';
    final now = DateTime.now().toUtc();
    final tx = _FakeTransaction(
      id: id,
      tables: _cloneTables(),
      createdAt: now.toIso8601String(),
      updatedAt: now.toIso8601String(),
      expiresAt: now.add(Duration(seconds: ttl ?? 60)).toIso8601String(),
    );
    _transactions[id] = tx;
    return tx.toModel();
  }

  @override
  Future<models.Transaction> updateTransaction({
    required String transactionId,
    bool? commit,
    bool? rollback,
  }) async {
    updateTransactionCalls.add(
      UpdateTransactionCall(
        transactionId: transactionId,
        commit: commit,
        rollback: rollback,
      ),
    );
    final injected = onUpdateTransaction?.call(transactionId, commit, rollback);
    if (injected != null) throw injected;
    final tx = _transactions[transactionId];
    if (tx == null) {
      throw AppwriteException('Transaction not found.', 404, 'tx_not_found');
    }
    tx.updatedAt = DateTime.now().toUtc().toIso8601String();
    if (commit == true) {
      _tables = tx.tables;
      tx.status = 'committed';
      _transactions.remove(transactionId);
    } else if (rollback == true) {
      tx.status = 'rolled_back';
      _transactions.remove(transactionId);
    }
    return tx.toModel();
  }

  Map<String, Map<String, Map<String, dynamic>>> _cloneTables() => {
    for (final tableEntry in _tables.entries)
      tableEntry.key: {
        for (final rowEntry in tableEntry.value.entries)
          rowEntry.key: Map<String, dynamic>.from(rowEntry.value),
      },
  };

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
    this.transactionId,
  });

  final String tableId;
  final String rowId;
  final Map<String, dynamic> data;
  final List<String>? permissions;
  final String? transactionId;
}

class UpdateRowCall {
  UpdateRowCall({
    required this.tableId,
    required this.rowId,
    required this.data,
    this.transactionId,
  });

  final String tableId;
  final String rowId;
  final Map<String, dynamic> data;
  final String? transactionId;
}

class DeleteRowCall {
  DeleteRowCall({
    required this.tableId,
    required this.rowId,
    this.transactionId,
  });

  final String tableId;
  final String rowId;
  final String? transactionId;
}

class ListRowsCall {
  ListRowsCall({
    required this.tableId,
    required this.queries,
    this.transactionId,
  });

  final String tableId;
  final List<String> queries;
  final String? transactionId;

  List<Map<String, dynamic>> get parsedQueries =>
      queries.map((q) => jsonDecode(q) as Map<String, dynamic>).toList();
}

class GetRowCall {
  GetRowCall({
    required this.tableId,
    required this.rowId,
    this.transactionId,
  });

  final String tableId;
  final String rowId;
  final String? transactionId;
}

class CreateTransactionCall {
  CreateTransactionCall({this.ttl});

  final int? ttl;
}

class UpdateTransactionCall {
  UpdateTransactionCall({
    required this.transactionId,
    this.commit,
    this.rollback,
  });

  final String transactionId;
  final bool? commit;
  final bool? rollback;
}
