import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../services/deleted_records_service.dart';
import '../services/settings_service.dart';

part 'client_payments_database.g.dart';

late ClientPaymentsDatabase clientPaymentsDatabase;

// ============ ENUMS FOR CONSTRAINTS ============
// Payment Status (replaces isPaid boolean)
enum PaymentStatus { draft, pending, confirmed, cancelled, reversed }

// Sync Status
enum SyncState { pending, synced, failed }

// Payment Type
enum PaymentType { standard, avance, remboursement }

// Ledger Transaction Type (Schema v4)
enum LedgerTransactionType { payment, sale, purchase, adjustment }

// Ledger Entity Type (Schema v4)
enum LedgerEntityType { client, supplier }

// ============ CLIENT PAYMENTS TABLE ============
class ClientPayments extends Table {
  // Primary Key
  IntColumn get id => integer().autoIncrement()();
  
  // Client Info (will add FK later when user confirms)
  IntColumn get clientId => integer()();  // NOT NULL - required
  TextColumn get clientName => text()();  // NOT NULL - required for display
  
  // Invoice Link (optional - for linking payment to specific invoice)
  IntColumn get invoiceId => integer().nullable()();
  
  // Payment Info
  RealColumn get amount => real()();  // NOT NULL - will validate > 0 in code
  DateTimeColumn get date => dateTime().withDefault(currentDate)();
  IntColumn get type => intEnum<PaymentType>().withDefault(Constant(PaymentType.standard.index))();
  TextColumn get note => text().nullable()();
  
  // Status (multi-value instead of boolean isPaid)
  IntColumn get status => intEnum<PaymentStatus>().withDefault(Constant(PaymentStatus.draft.index))();
  
  DateTimeColumn get dueDate => dateTime().nullable()();
  
  // Smart POS: Unique Reference Code
  TextColumn get referenceCode => text().unique()();  // UNIQUE constraint
  
  // Smart POS: Snapshot Fields
  RealColumn get clientBalanceBefore => real().withDefault(const Constant(0.0))();
  RealColumn get clientBalanceAfter => real().withDefault(const Constant(0.0))();
  
  // Smart POS: Sync Metadata (for future)
  IntColumn get serverId => integer().nullable()();
  IntColumn get syncStatus => intEnum<SyncState>().withDefault(Constant(SyncState.pending.index))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  // Sync Fields
  TextColumn get syncId => text().nullable().named('sync_id')();
  
  // Audit Fields
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  
  // Invoice Prefix (for unique identification across users)
  // Invoice Prefix (for unique identification across users)
  TextColumn get invoicePrefix => text().nullable()();
  // Original ID from sync - preserves the original invoice number from other users
  IntColumn get originalId => integer().nullable()();
}

// ============ LEDGER TABLE (Central Financial Log) ============
class Ledger extends Table {
  IntColumn get id => integer().autoIncrement()();
  
  // Transaction Type
  IntColumn get transactionType => intEnum<LedgerTransactionType>()();  // Changed to intEnum in v4
  IntColumn get referenceId => integer()();    // ID of the related record
  TextColumn get referenceTable => text()();   // Table name (client_payments, sales, etc.)
  
  // Client/Supplier
  IntColumn get entityId => integer().nullable()();
  IntColumn get entityType => intEnum<LedgerEntityType>().nullable()();  // Changed to intEnum in v4
  TextColumn get partyName => text().nullable()();  // Renamed from entityName (reserved)
  
  // Amounts
  RealColumn get debit => real().withDefault(const Constant(0.0))();
  RealColumn get credit => real().withDefault(const Constant(0.0))();
  RealColumn get balanceAfter => real().withDefault(const Constant(0.0))();
  
  // Metadata
  TextColumn get description => text().nullable()();
  DateTimeColumn get transactionDate => dateTime().withDefault(currentDateAndTime)();
  TextColumn get createdBy => text().nullable()();  // User who made the transaction
}

// ============ AUDIT LOG TABLE ============
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  
  // What was changed
  TextColumn get targetTable => text()();  // Renamed from tableName (reserved)
  IntColumn get recordId => integer()();
  TextColumn get action => text()();  // INSERT, UPDATE, DELETE
  
  // Change Details
  TextColumn get oldValues => text().nullable()();  // JSON of old values
  TextColumn get newValues => text().nullable()();  // JSON of new values
  TextColumn get changedFields => text().nullable()();  // Comma-separated field names
  
  // Who and When
  TextColumn get changedBy => text().nullable()();
  DateTimeColumn get changedAt => dateTime().withDefault(currentDateAndTime)();
  
  // Device Info (for sync conflicts)
  TextColumn get deviceId => text().nullable()();
}

// ============ DATABASE CLASS ============
@DriftDatabase(tables: [ClientPayments, Ledger, AuditLog])
class ClientPaymentsDatabase extends _$ClientPaymentsDatabase {
  ClientPaymentsDatabase() : super(_openConnection());

  @override
  @override
  int get schemaVersion => 8;  // v8: Added syncId column

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      
      // ============ INDEXES ============
      // Client Payments Indexes
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_client_id ON client_payments (client_id);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_date ON client_payments (date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_client_date ON client_payments (client_id, date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_status ON client_payments (status);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_invoice ON client_payments (invoice_id);');
      // Removed redundant idx_cp_created - covered by idx_cp_date for most queries or unused
      
      // Ledger Indexes
      await customStatement('CREATE INDEX IF NOT EXISTS idx_ledger_entity ON ledger (entity_id, entity_type);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_ledger_date ON ledger (transaction_date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_ledger_ref ON ledger (reference_table, reference_id);');
      
      // Audit Log Indexes
      await customStatement('CREATE INDEX IF NOT EXISTS idx_audit_table ON audit_log (target_table, record_id);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_audit_date ON audit_log (changed_at);');
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        // Migration from v1 to v2
        await m.createTable(ledger);
        await m.createTable(auditLog);
        // Add new columns to client_payments
        await m.addColumn(clientPayments, clientPayments.invoiceId);
        await m.addColumn(clientPayments, clientPayments.clientBalanceBefore);
        await m.addColumn(clientPayments, clientPayments.createdAt);
        await m.addColumn(clientPayments, clientPayments.updatedAt);
      }
      if (from < 3) {
        // Migration from v2 to v3: Renamed columns (tableName -> targetTable, entityName -> partyName)
        // Need to drop and recreate tables because SQLite doesn't support column renaming easily
        await customStatement('DROP TABLE IF EXISTS ledger');
        await customStatement('DROP TABLE IF EXISTS audit_log');
        await m.createTable(ledger);
        await m.createTable(auditLog);
      }
      if (from < 3) {
        // Migration from v2 to v3: Renamed columns (tableName -> targetTable, entityName -> partyName)
        await customStatement('DROP TABLE IF EXISTS ledger');
        await customStatement('DROP TABLE IF EXISTS audit_log');
        await m.createTable(ledger);
        await m.createTable(auditLog);
      }
      if (from < 4) {
        // Migration from v3 to v4: Ledger Text -> Enum
        // We drop and recreate Ledger to apply new Int columns. 
        // Note: This CLEARS the ledger. Ideally we would migrate data, but since this is dev phase/early, recreation is safer/faster.
        await customStatement('DROP TABLE IF EXISTS ledger');
        await m.createTable(ledger);
        
        // Remove redundant index if it exists
        await customStatement('DROP INDEX IF EXISTS idx_cp_created');
      }
      if (from < 6) {
        // Migration from v5 to v6: Add invoicePrefix column
        await m.addColumn(clientPayments, clientPayments.invoicePrefix);
      }
      if (from < 7) {
        // Migration from v6 to v7: Add originalId column
        await m.addColumn(clientPayments, clientPayments.originalId);
      }
      if (from < 8) {
        // Migration from v7 to v8: Add syncId column
        try { await m.addColumn(clientPayments, clientPayments.syncId); } catch (_) {}
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Ensure Caisse optimization indexes exist
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_client_name ON client_payments (client_name);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_cp_date_status ON client_payments (date, status);');
    },
  );

  // ============ VALIDATION HELPERS ============
  void _validatePayment(double amount, String referenceCode, int clientId) {
    if (amount <= 0) {
      throw ArgumentError('Amount must be greater than 0');
    }
    if (referenceCode.isEmpty) {
      throw ArgumentError('Reference code is required');
    }
    if (clientId <= 0) {
      throw ArgumentError('Valid client ID is required');
    }
  }

  // ============ TRANSACTIONS (Atomic Operations) ============
  
  /// Create Payment with full transaction support
  Future<int> createPaymentWithTransaction({
    required int clientId,
    required String clientName,
    required double amount,
    required String referenceCode,
    PaymentType type = PaymentType.standard,
    PaymentStatus status = PaymentStatus.confirmed,
    String? note,
    int? invoiceId,
    DateTime? dueDate,
    double currentClientBalance = 0.0,
    String? invoicePrefix,
  }) async {
    // Validate
    _validatePayment(amount, referenceCode, clientId);
    
    return transaction(() async {
      final now = DateTime.now();
      final newBalance = currentClientBalance - amount;  // Payment reduces debt
      
      // 1. Insert Payment
      final paymentId = await into(clientPayments).insert(
        ClientPaymentsCompanion.insert(
          clientId: clientId,
          clientName: clientName,
          amount: amount,
          referenceCode: referenceCode,
          type: Value(type),
          status: Value(status),
          note: Value(note),
          invoiceId: Value(invoiceId),
          dueDate: Value(dueDate),
          clientBalanceBefore: Value(currentClientBalance),
          clientBalanceAfter: Value(newBalance),
          invoicePrefix: Value(invoicePrefix),
        ),
      );
      
      // 2. Record in Ledger
      await into(ledger).insert(
          LedgerCompanion.insert(
          transactionType: LedgerTransactionType.payment,
          referenceId: paymentId,
          referenceTable: 'client_payments',
          entityId: Value(clientId),
          entityType: Value(LedgerEntityType.client),
          partyName: Value(clientName),
          credit: Value(amount),
          balanceAfter: Value(newBalance),
          description: Value('Payment received: $referenceCode'),
        ),
      );
      
      // 3. Record in Audit Log
      await into(auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'client_payments',
          recordId: paymentId,
          action: 'INSERT',
          newValues: Value('{"amount": $amount, "clientId": $clientId, "status": "${status.name}"}'),
        ),
      );
      
      return paymentId;
    });
  }

  /// Update Payment Status with audit
  Future<void> updatePaymentStatus(int paymentId, PaymentStatus newStatus) async {
    return transaction(() async {
      // Get current payment
      final payment = await (select(clientPayments)..where((t) => t.id.equals(paymentId))).getSingleOrNull();
      if (payment == null) throw Exception('Payment not found');
      
      final oldStatus = payment.status;
      
      // Update
      await (update(clientPayments)..where((t) => t.id.equals(paymentId))).write(
        ClientPaymentsCompanion(
          status: Value(newStatus),
          updatedAt: Value(DateTime.now()),
        ),
      );
      
      // Audit Log
      await into(auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'client_payments',
          recordId: paymentId,
          action: 'UPDATE',
          oldValues: Value('{"status": "${oldStatus.name}"}'),
          newValues: Value('{"status": "${newStatus.name}"}'),
          changedFields: const Value('status'),
        ),
      );
    });
  }

  // ============ QUERIES ============

  // Get Payments Paginated (Smart Loading - 30 per page)
  Future<List<ClientPayment>> getPaymentsPaginated({
    int limit = 30,
    int offset = 0,
    DateTime? startDate,
    DateTime? endDate,
    int? clientId,
    PaymentStatus? status,
  }) {
    return (select(clientPayments)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        
        if (clientId != null) {
          predicate = predicate & t.clientId.equals(clientId);
        }
        if (status != null) {
          predicate = predicate & t.status.equals(status.index);
        }
        if (startDate != null) {
          predicate = predicate & t.date.isBiggerOrEqualValue(startDate);
        }
        if (endDate != null) {
          final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
          predicate = predicate & t.date.isSmallerOrEqualValue(endOfDay);
        }
        
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc),
                 (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc)])
      ..limit(limit, offset: offset)
    ).get();
  }

  // Get Total Count
  Future<int> getPaymentsCount({
    DateTime? startDate,
    DateTime? endDate,
    int? clientId,
    PaymentStatus? status,
  }) async {
    final countExp = clientPayments.id.count();
    final query = selectOnly(clientPayments)..addColumns([countExp]);
    
    Expression<bool> predicate = const Constant(true);
    
    if (clientId != null) {
      predicate = predicate & clientPayments.clientId.equals(clientId);
    }
    if (status != null) {
      predicate = predicate & clientPayments.status.equals(status.index);
    }
    if (startDate != null) {
      predicate = predicate & clientPayments.date.isBiggerOrEqualValue(startDate);
    }
    if (endDate != null) {
      final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
      predicate = predicate & clientPayments.date.isSmallerOrEqualValue(endOfDay);
    }
    
    query.where(predicate);
    
    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // Get Totals for Footer
  Future<Map<String, double>> getPaymentsTotals({
    DateTime? startDate,
    DateTime? endDate,
    int? clientId,
  }) async {
    final sumAmount = clientPayments.amount.sum();
    final query = selectOnly(clientPayments)..addColumns([sumAmount]);
    
    Expression<bool> predicate = clientPayments.status.equals(PaymentStatus.confirmed.index);
    
    if (clientId != null) {
      predicate = predicate & clientPayments.clientId.equals(clientId);
    }
    if (startDate != null) {
      predicate = predicate & clientPayments.date.isBiggerOrEqualValue(startDate);
    }
    if (endDate != null) {
      final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
      predicate = predicate & clientPayments.date.isSmallerOrEqualValue(endOfDay);
    }
    
    query.where(predicate);
    
    final result = await query.map((row) => row.read(sumAmount)).getSingle();
    
    return {
      'totalVersement': result ?? 0.0,
    };
  }

  // ============ DELETION ============
  Future<void> deletePaymentWithTransaction(int paymentId) {
    return transaction(() async {
      // 1. Get Payment Info
      final payment = await (select(clientPayments)..where((t) => t.id.equals(paymentId))).getSingleOrNull();
      if (payment == null) return;
      
      // 2. Delete Ledger Entry
      await (delete(ledger)..where((t) => t.referenceTable.equals('client_payments') & t.referenceId.equals(paymentId))).go();
      
      // 3. Audit
      await into(auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'client_payments',
          recordId: paymentId,
          action: 'DELETE',
          oldValues: Value('{"amount": ${payment.amount}, "ref": "${payment.referenceCode}"}'),
        ),
      );
      
      // 4. Delete Payment
      await (delete(clientPayments)..where((t) => t.id.equals(paymentId))).go();
      
      // 5. Track Deletion for Sync
      final prefix = payment.invoicePrefix ?? await SettingsService.getInvoicePrefix();
      await DeletedRecordsService.trackDeletion(
        tableName: 'client_payments',
        localId: paymentId,
        invoicePrefix: prefix,
      );
    });
  }

  // Generate Unique Reference Code (Enhanced)
  String generateReferenceCode() {
    final now = DateTime.now();
    final random = (now.microsecond % 1000).toString().padLeft(3, '0'); // Add randomness
    return 'PAY-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.millisecondsSinceEpoch.toString().substring(8)}$random';
  }

  // ============ DYNAMIC CLIENT BALANCE (Read from payments, not stored) ============
  
  /// Get total payments for a client (for dynamic balance calculation)
  Future<double> getClientTotalPayments(int clientId) async {
    final sumAmount = clientPayments.amount.sum();
    final query = selectOnly(clientPayments)..addColumns([sumAmount]);
    
    query.where(
      clientPayments.clientId.equals(clientId) & 
      clientPayments.status.equals(PaymentStatus.confirmed.index)
    );
    
    final result = await query.map((row) => row.read(sumAmount)).getSingle();
    return result ?? 0.0;
  }

  /// Get payments for multiple clients at once (batch - for list screens)
  Future<Map<int, double>> getBatchClientPayments(List<int> clientIds) async {
    if (clientIds.isEmpty) return {};
    
    final query = customSelect(
      'SELECT client_id, SUM(amount) as total_paid '
      'FROM client_payments '
      'WHERE client_id IN (${clientIds.join(',')}) AND status = ${PaymentStatus.confirmed.index} '
      'GROUP BY client_id',
      readsFrom: {clientPayments},
    );
    
    final rows = await query.get();
    final Map<int, double> result = {};
    
    for (var row in rows) {
      final cid = row.read<int>('client_id');
      result[cid] = row.read<double?>('total_paid') ?? 0.0;
    }
    
    return result;
  }

  // ============ CAISSE (Cash Drawer) QUERIES ============
  
  /// Get client payments for Caisse display (READ ONLY)
  Future<List<Map<String, dynamic>>> getCaisseTransactions({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
    int limit = 30,
  }) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    String whereClause = 'date >= ? AND date <= ? AND status = ?';
    List<Variable> variables = [
      Variable.withDateTime(startDate),
      Variable.withDateTime(endOfDay),
      Variable.withInt(PaymentStatus.confirmed.index),
    ];
    
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClause += ' AND client_name LIKE ?';
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final query = customSelect(
      'SELECT id, date, client_name, amount '
      'FROM client_payments '
      'WHERE $whereClause '
      'ORDER BY date DESC, id DESC '
      'LIMIT ?',
      variables: [...variables, Variable.withInt(limit)],
      readsFrom: {clientPayments},
    );
    
    final rows = await query.get();
    return rows.map((row) {
      final dateValue = row.read<DateTime?>('date');
      return {
        'id': row.read<int>('id'),
        'date': dateValue ?? DateTime.now(),
        'client_name': row.read<String?>('client_name') ?? 'Client',
        'amount': row.read<double?>('amount') ?? 0.0,
      };
    }).toList();
  }

  /// Get total amount for Caisse summary
  Future<double> getCaisseTotals(DateTime startDate, DateTime endDate) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    final result = await customSelect(
      'SELECT COALESCE(SUM(amount), 0.0) as total '
      'FROM client_payments '
      'WHERE date >= ? AND date <= ? AND status = ?',
      variables: [
        Variable.withDateTime(startDate),
        Variable.withDateTime(endOfDay),
        Variable.withInt(PaymentStatus.confirmed.index),
      ],
      readsFrom: {clientPayments},
    ).getSingle();
    
    return result.read<double?>('total') ?? 0.0;
  }

  /// Get count of client payments for Caisse pagination
  Future<int> getCaisseCount({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
  }) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    String whereClause = 'date >= ? AND date <= ? AND status = ?';
    List<Variable> variables = [
      Variable.withDateTime(startDate),
      Variable.withDateTime(endOfDay),
      Variable.withInt(PaymentStatus.confirmed.index),
    ];
    
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClause += ' AND client_name LIKE ?';
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final result = await customSelect(
      'SELECT COUNT(*) as cnt FROM client_payments WHERE $whereClause',
      variables: variables,
      readsFrom: {clientPayments},
    ).getSingle();
    
    return result.read<int>('cnt');
  }
  
  // Get all payments for sync
  Future<List<ClientPayment>> getAllPaymentsForSync() => select(clientPayments).get();
  
  // Gets all payments (alias for getAllPaymentsForSync to match SyncService expectation)
  Future<List<ClientPayment>> getAllPayments() => select(clientPayments).get();

  // Delete payment by id (simple - for sync deletion log)
  Future<int> deletePayment(int id) {
    return (delete(clientPayments)..where((t) => t.id.equals(id))).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'client_payments.db'));
    return NativeDatabase(file);
  });
}
