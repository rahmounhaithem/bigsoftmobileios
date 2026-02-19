import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../services/deleted_records_service.dart';
import '../services/settings_service.dart';

part 'supplier_payments_database.g.dart';

late SupplierPaymentsDatabase supplierPaymentsDatabase;

// ============ ENUMS ============
enum PaymentStatus { draft, pending, confirmed, cancelled, reversed }
enum SyncState { pending, synced, failed }
enum PaymentType { standard, avance, remboursement }
enum LedgerTransactionType { payment, sale, purchase, adjustment }
enum LedgerEntityType { client, supplier }

// ============ SUPPLIER PAYMENTS TABLE ============
class SupplierPayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  
  // Supplier Info
  IntColumn get supplierId => integer()();
  TextColumn get supplierName => text()();
  
  // Purchase Link (optional)
  IntColumn get purchaseId => integer().nullable()();
  
  // Payment Info
  RealColumn get amount => real()();
  DateTimeColumn get date => dateTime().withDefault(currentDate)();
  IntColumn get type => intEnum<PaymentType>().withDefault(Constant(PaymentType.standard.index))();
  TextColumn get note => text().nullable()();
  
  // Status
  IntColumn get status => intEnum<PaymentStatus>().withDefault(Constant(PaymentStatus.confirmed.index))();
  
  DateTimeColumn get dueDate => dateTime().nullable()();
  
  // Smart POS: Reference & Snapshot
  TextColumn get referenceCode => text().unique()();
  RealColumn get supplierBalanceBefore => real().withDefault(const Constant(0.0))();
  RealColumn get supplierBalanceAfter => real().withDefault(const Constant(0.0))();
  
  // Sync & Audit
  IntColumn get serverId => integer().nullable()();
  IntColumn get syncStatus => intEnum<SyncState>().withDefault(Constant(SyncState.pending.index))();
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();
  // Sync Fields
  TextColumn get syncId => text().nullable().named('sync_id')();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  
  // Invoice Prefix (for unique identification across users)
  // Invoice Prefix (for unique identification across users)
  TextColumn get invoicePrefix => text().nullable()();
  // Original ID from sync - preserves the original invoice number from other users
  IntColumn get originalId => integer().nullable()();
}

// ============ LEDGER TABLE (Supplier Specific) ============
class Ledger extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get transactionType => intEnum<LedgerTransactionType>()();
  IntColumn get referenceId => integer()();
  TextColumn get referenceTable => text()(); // supplier_payments, purchases
  IntColumn get entityId => integer().nullable()();
  IntColumn get entityType => intEnum<LedgerEntityType>().nullable()();
  TextColumn get partyName => text().nullable()();
  RealColumn get debit => real().withDefault(const Constant(0.0))();
  RealColumn get credit => real().withDefault(const Constant(0.0))();
  RealColumn get balanceAfter => real().withDefault(const Constant(0.0))();
  TextColumn get description => text().nullable()();
  DateTimeColumn get transactionDate => dateTime().withDefault(currentDateAndTime)();
  TextColumn get createdBy => text().nullable()();
}

// ============ AUDIT LOG TABLE ============
class AuditLog extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get targetTable => text()();
  IntColumn get recordId => integer()();
  TextColumn get action => text()();
  TextColumn get oldValues => text().nullable()();
  TextColumn get newValues => text().nullable()();
  TextColumn get changedFields => text().nullable()();
  TextColumn get changedBy => text().nullable()();
  DateTimeColumn get changedAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get deviceId => text().nullable()();
}

// ============ DATABASE CLASS ============
@DriftDatabase(tables: [SupplierPayments, Ledger, AuditLog])
class SupplierPaymentsDatabase extends _$SupplierPaymentsDatabase {
  SupplierPaymentsDatabase() : super(_openConnection());

  @override
  @override
  int get schemaVersion => 5; // v5: Added syncId column

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      
      // Indexing Strategy
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_supplier_id ON supplier_payments (supplier_id);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_date ON supplier_payments (date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_supplier_date ON supplier_payments (supplier_id, date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_status ON supplier_payments (status);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_purchase ON supplier_payments (purchase_id);');
      
      await customStatement('CREATE INDEX IF NOT EXISTS idx_ledger_entity ON ledger (entity_id, entity_type);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_ledger_date ON ledger (transaction_date);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_audit_table ON audit_log (target_table, record_id);');
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        // Handle migration to v2 (just indexes added in beforeOpen, but need to acknowledge bump)
        await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_supplier_name ON supplier_payments (supplier_name);');
      }
      if (from < 3) {
        // Migration from v2 to v3: Add invoicePrefix column
        await m.addColumn(supplierPayments, supplierPayments.invoicePrefix);
      }
      if (from < 4) {
        // Migration from v3 to v4: Add originalId column
        await m.addColumn(supplierPayments, supplierPayments.originalId);
      }
      if (from < 5) {
        // Migration from v4 to v5: Add syncId column
        try { await m.addColumn(supplierPayments, supplierPayments.syncId); } catch (_) {}
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Ensure Caisse optimization indexes exist
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_supplier_name ON supplier_payments (supplier_name);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sp_date_status ON supplier_payments (date, status);');
    },
  );

  // ============ VALIDATION ============
  void _validatePayment(double amount, String referenceCode, int supplierId) {
    if (amount <= 0) throw ArgumentError('Amount must be greater than 0');
    if (referenceCode.isEmpty) throw ArgumentError('Reference code is required');
    if (supplierId <= 0) throw ArgumentError('Valid supplier ID is required');
  }

  // ============ TRANSACTIONS ============
  Future<int> createPaymentWithTransaction({
    required int supplierId,
    required String supplierName,
    required double amount,
    required String referenceCode,
    PaymentType type = PaymentType.standard,
    PaymentStatus status = PaymentStatus.confirmed,
    String? note,
    int? purchaseId,
    DateTime? dueDate,
    double currentSupplierBalance = 0.0,
    String? invoicePrefix,
  }) async {
    _validatePayment(amount, referenceCode, supplierId);
    
    return transaction(() async {
      final newBalance = currentSupplierBalance - amount; // Payment reduces total debt
      
      // 1. Insert Payment
      final paymentId = await into(supplierPayments).insert(
        SupplierPaymentsCompanion.insert(
          supplierId: supplierId,
          supplierName: supplierName,
          amount: amount,
          referenceCode: referenceCode,
          type: Value(type),
          status: Value(status),
          note: Value(note),
          purchaseId: Value(purchaseId),
          dueDate: Value(dueDate),
          supplierBalanceBefore: Value(currentSupplierBalance),
          supplierBalanceAfter: Value(newBalance),
          invoicePrefix: Value(invoicePrefix),
        ),
      );
      
      // 2. Ledger (Debit the supplier account effectively - or Credit depending on perspective. 
      // Usually: You OWE supplier (Credit balance). Payment reduces liability (Debit).
      // But let's keep it simple: "Amount Paid".
      await into(ledger).insert(
        LedgerCompanion.insert(
          transactionType: LedgerTransactionType.payment,
          referenceId: paymentId,
          referenceTable: 'supplier_payments',
          entityId: Value(supplierId),
          entityType: Value(LedgerEntityType.supplier),
          partyName: Value(supplierName),
          debit: Value(amount), // Payment sent
          balanceAfter: Value(newBalance),
          description: Value('Payment sent: $referenceCode'),
        ),
      );
      
      // 3. Audit
      await into(auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'supplier_payments',
          recordId: paymentId,
          action: 'INSERT',
          newValues: Value('{"amount": $amount, "supplierId": $supplierId}'),
        ),
      );
      
      return paymentId;
    });
  }

  // ============ QUERIES ============
  Future<List<SupplierPayment>> getPaymentsPaginated({
    int limit = 30,
    int offset = 0,
    DateTime? startDate,
    DateTime? endDate,
    int? supplierId,
    PaymentStatus? status,
  }) {
    return (select(supplierPayments)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        if (supplierId != null) predicate &= t.supplierId.equals(supplierId);
        if (status != null) predicate &= t.status.equals(status.index);
        if (startDate != null) predicate &= t.date.isBiggerOrEqualValue(startDate);
        if (endDate != null) {
          final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
          predicate &= t.date.isSmallerOrEqualValue(endOfDay);
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)])
      ..limit(limit, offset: offset)
    ).get();
  }

  Future<int> getPaymentsCount({
    DateTime? startDate,
    DateTime? endDate,
    int? supplierId,
    PaymentStatus? status,
  }) async {
    final countExp = supplierPayments.id.count();
    final query = selectOnly(supplierPayments)..addColumns([countExp]);
    Expression<bool> predicate = const Constant(true);
    
    // ... same predicates ...
    if (supplierId != null) predicate &= supplierPayments.supplierId.equals(supplierId);
    if (status != null) predicate &= supplierPayments.status.equals(status.index);
    if (startDate != null) predicate &= supplierPayments.date.isBiggerOrEqualValue(startDate);
    if (endDate != null) {
       final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
       predicate &= supplierPayments.date.isSmallerOrEqualValue(endOfDay);
    }
    query.where(predicate);
    
    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // ============ DYNAMIC BALANCE HELPERS ============
  Future<double> getSupplierTotalPayments(int supplierId) async {
    final sumAmount = supplierPayments.amount.sum();
    final query = selectOnly(supplierPayments)..addColumns([sumAmount]);
    query.where(supplierPayments.supplierId.equals(supplierId) & supplierPayments.status.equals(PaymentStatus.confirmed.index));
    final result = await query.map((row) => row.read(sumAmount)).getSingle();
    return result ?? 0.0;
  }

  Future<Map<int, double>> getBatchSupplierPayments(List<int> supplierIds) async {
    if (supplierIds.isEmpty) return {};
    final query = customSelect(
      'SELECT supplier_id, SUM(amount) as total_paid FROM supplier_payments '
      'WHERE supplier_id IN (${supplierIds.join(',')}) AND status = ${PaymentStatus.confirmed.index} '
      'GROUP BY supplier_id',
      readsFrom: {supplierPayments},
    );
    final rows = await query.get();
    final Map<int, double> result = {};
    for (var row in rows) {
      result[row.read<int>('supplier_id')] = row.read<double?>('total_paid') ?? 0.0;
    }
    return result;
  }
  
  // ============ DELETION ============
  Future<void> deletePaymentWithTransaction(int paymentId) {
    return transaction(() async {
      // 1. Get Payment Info for Audit/Adjustment
      final payment = await (select(supplierPayments)..where((t) => t.id.equals(paymentId))).getSingleOrNull();
      if (payment == null) return;
      
      // 2. Delete Ledger Entry (Reverse effect)
      // Usually we should INSERT a reversal transaction. But for "Delete", users expect it to disappear.
      // If we delete the original Ledger entry, the balance recalculation might be tricky if based on running total.
      // But since we calculate everything dynamically Sum(Purchases) - Sum(Payments), deleting the payment record is enough!
      // The Ledger table is for history. If we delete the payment, we should delete the related ledger entry too to keep it clean,
      // OR mark it as cancelled.
      // User asked for "Delete Button", implying removal.
      // I will delete the payment and the ledger entry.
      
      await (delete(ledger)..where((t) => t.referenceTable.equals('supplier_payments') & t.referenceId.equals(paymentId))).go();
      
      // 3. Audit
      await into(auditLog).insert(
        AuditLogCompanion.insert(
          targetTable: 'supplier_payments',
          recordId: paymentId,
          action: 'DELETE',
          oldValues: Value('{"amount": ${payment.amount}, "ref": "${payment.referenceCode}"}'),
        ),
      );
      
      // 4. Delete Payment
      await (delete(supplierPayments)..where((t) => t.id.equals(paymentId))).go();
      
      // 5. Track Deletion for Sync
      final prefix = payment.invoicePrefix ?? await SettingsService.getInvoicePrefix();
      await DeletedRecordsService.trackDeletion(
        tableName: 'supplier_payments',
        localId: paymentId,
        invoicePrefix: prefix,
      );
    });
  }
  // ============ REF CODE ============
  String generateReferenceCode() {
    final now = DateTime.now();
    final random = (now.microsecond % 1000).toString().padLeft(3, '0');
    return 'SPAY-${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.millisecondsSinceEpoch.toString().substring(8)}$random';
  }

  // ============ CAISSE (Cash Drawer) QUERIES ============
  
  /// Get supplier payments for Caisse display (READ ONLY)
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
      whereClause += ' AND supplier_name LIKE ?';
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final query = customSelect(
      'SELECT id, date, supplier_name, amount '
      'FROM supplier_payments '
      'WHERE $whereClause '
      'ORDER BY date DESC, id DESC '
      'LIMIT ?',
      variables: [...variables, Variable.withInt(limit)],
      readsFrom: {supplierPayments},
    );
    
    final rows = await query.get();
    return rows.map((row) {
      final dateValue = row.read<DateTime?>('date');
      return {
        'id': row.read<int>('id'),
        'date': dateValue ?? DateTime.now(),
        'supplier_name': row.read<String?>('supplier_name') ?? 'Fournisseur',
        'amount': row.read<double?>('amount') ?? 0.0,
      };
    }).toList();
  }

  /// Get total amount for Caisse summary
  Future<double> getCaisseTotals(DateTime startDate, DateTime endDate) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    final result = await customSelect(
      'SELECT COALESCE(SUM(amount), 0.0) as total '
      'FROM supplier_payments '
      'WHERE date >= ? AND date <= ? AND status = ?',
      variables: [
        Variable.withDateTime(startDate),
        Variable.withDateTime(endOfDay),
        Variable.withInt(PaymentStatus.confirmed.index),
      ],
      readsFrom: {supplierPayments},
    ).getSingle();
    
    return result.read<double?>('total') ?? 0.0;
  }

  /// Get count of supplier payments for Caisse pagination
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
      whereClause += ' AND supplier_name LIKE ?';
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final result = await customSelect(
      'SELECT COUNT(*) as cnt FROM supplier_payments WHERE $whereClause',
      variables: variables,
      readsFrom: {supplierPayments},
    ).getSingle();
    
    return result.read<int>('cnt');
  }
  
  // Get all payments for sync
  Future<List<SupplierPayment>> getAllPaymentsForSync() {
    return select(supplierPayments).get();
  }

  // Gets all payments (alias for getAllPaymentsForSync to match SyncService expectation)
  Future<List<SupplierPayment>> getAllPayments() => select(supplierPayments).get();

  // Delete payment by id (simple - for sync deletion log)
  Future<int> deletePayment(int id) {
    return (delete(supplierPayments)..where((t) => t.id.equals(id))).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'supplier_payments.db'));
    return NativeDatabase(file);
  });
}
