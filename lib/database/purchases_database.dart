import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;


part 'purchases_database.g.dart';

late PurchasesDatabase purchasesDatabase;

// Purchases Table
class Purchases extends Table {
  IntColumn get id => integer().autoIncrement()();
  // Supplier Info
  IntColumn get supplierId => integer().nullable()(); 
  TextColumn get supplierName => text().withDefault(const Constant('Fournisseur Inconnu'))();
  
  // Amounts
  RealColumn get totalAmount => real().withDefault(const Constant(0.0))();
  RealColumn get paidAmount => real().withDefault(const Constant(0.0))();
  RealColumn get remainingAmount => real().withDefault(const Constant(0.0))();
  RealColumn get discount => real().withDefault(const Constant(0.0))(); // Discount received
  
  // Status
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(const Constant('Final'))(); 
  DateTimeColumn get date => dateTime().withDefault(currentDate)();
  
  // Invoice Prefix for unique identification
  TextColumn get invoicePrefix => text().nullable()();
  // Original ID from sync - preserves the original invoice number from other users
  IntColumn get originalId => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
}

// Purchase Items Table
class PurchaseItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get purchaseId => integer().references(Purchases, #id, onDelete: KeyAction.cascade)();
  
  // Product Snapshot
  IntColumn get productId => integer()();
  TextColumn get productName => text()();
  RealColumn get price => real()(); // Purchase Price
  RealColumn get quantity => real()();
  RealColumn get colis => real().withDefault(const Constant(0.0))();
  RealColumn get total => real()();
}

// Stats DTO (Reused logic)
class SupplierStats {
  final double totalPurchases;
  final double totalPaid;
  final double totalDebt;
  final int purchaseCount;

  SupplierStats({required this.totalPurchases, required this.totalPaid, required this.totalDebt, required this.purchaseCount});
}

@DriftDatabase(tables: [Purchases, PurchaseItems])
class PurchasesDatabase extends _$PurchasesDatabase {
  PurchasesDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 5; // Bump for originalId

  // Basic Indices
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await customStatement('PRAGMA foreign_keys = ON');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_date_id ON purchases(date, id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON purchases(supplier_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchase_items_purchase ON purchase_items(purchase_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchase_items_product ON purchase_items(product_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_supplier_status ON purchases(supplier_id, status)');
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
         // Indexes are normally created in onCreate/beforeOpen, 
         // but we strictly need to handle the version bump here to avoid Drift error.
         await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_date_id ON purchases(date, id)');
      }
      if (from < 3) {
         // Version 3: Add invoice prefix column
         await m.addColumn(purchases, purchases.invoicePrefix);
      }
      if (from < 4) {
         // Version 4: Add updatedAt column
         try { await m.addColumn(purchases, purchases.updatedAt); } catch (_) {}
      }
      if (from < 5) {
         // Version 5: Add originalId for sync invoice numbers
         try { await m.addColumn(purchases, purchases.originalId); } catch (_) {}
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Ensure indexes exist
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_date_id ON purchases(date, id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_supplier ON purchases(supplier_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchase_items_purchase ON purchase_items(purchase_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchase_items_product ON purchase_items(product_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_supplier_status ON purchases(supplier_id, status)');
      // Caisse optimization indexes
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_supplier_name ON purchases(supplier_name)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_purchases_date_status ON purchases(date, status)');
    },
  );

  // CRUD Operations
  
  // Create Purchase with Items Transaction
  Future<int> createPurchaseWithItems(PurchasesCompanion purchase, List<PurchaseItemsCompanion> items) {
    return transaction(() async {
      final purchaseId = await into(purchases).insert(purchase);
      
      for (var item in items) {
        await into(purchaseItems).insert(item.copyWith(purchaseId: Value(purchaseId)));
      }
      
      return purchaseId;
    });
  }

  // Get Purchases List (Paginated)
  Future<List<Purchase>> getPurchasesCursor(int pageSize, {int? lastPurchaseId, DateTime? lastDate, String? searchQuery}) {
    return (select(purchases)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        
        // Search Logic
        if (searchQuery != null && searchQuery.isNotEmpty) {
           final id = int.tryParse(searchQuery);
           if (id != null) {
              predicate = predicate & (t.supplierName.contains(searchQuery) | t.id.equals(id));
           } else {
              predicate = predicate & t.supplierName.contains(searchQuery);
           }
        }

        if (lastPurchaseId != null && lastDate != null) {
          return predicate & (t.date.isSmallerThanValue(lastDate) | 
                 (t.date.equals(lastDate) & t.id.isSmallerThanValue(lastPurchaseId)));
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc), 
                 (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc)])
      ..limit(pageSize)
    ).get();
  }
  
  // Get Purchases Count
  Future<int> getPurchasesCount({String? searchQuery, DateTime? startDate, DateTime? endDate}) async {
    final countExp = purchases.id.count();
    var query = selectOnly(purchases)..addColumns([countExp]);
    
    Expression<bool> predicate = const Constant(true);

    if (startDate != null) {
      predicate = predicate & purchases.date.isBiggerOrEqualValue(startDate);
    }
    if (endDate != null) {
      final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
      predicate = predicate & purchases.date.isSmallerOrEqualValue(endOfDay);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
       final cleanQuery = searchQuery.trim();
       final id = int.tryParse(cleanQuery);
       if (id != null) {
          predicate = predicate & (purchases.id.equals(id) | purchases.supplierName.contains(cleanQuery));
       } else {
          predicate = predicate & purchases.supplierName.contains(cleanQuery);
       }
    }
    
    query.where(predicate);
    
    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // Get Purchases Paged (Offset-based)
  Future<List<Purchase>> getPurchasesPaged(int pageSize, int offset, {String? searchQuery, DateTime? startDate, DateTime? endDate}) {
    return (select(purchases)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        
        if (startDate != null) {
          predicate = predicate & t.date.isBiggerOrEqualValue(startDate);
        }
        if (endDate != null) {
          final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
          predicate = predicate & t.date.isSmallerOrEqualValue(endOfDay);
        }

        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
           final cleanQuery = searchQuery.trim();
           final id = int.tryParse(cleanQuery);
           if (id != null) {
              predicate = predicate & (t.id.equals(id) | t.supplierName.contains(cleanQuery));
           } else {
              predicate = predicate & t.supplierName.contains(cleanQuery);
           }
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc), 
                 (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc)])
      ..limit(pageSize, offset: offset)
    ).get();
  }
  
  // Delete Purchase
  Future<void> deletePurchase(int id) {
    return (delete(purchases)..where((t) => t.id.equals(id))).go();
  }

  // Get Items for a Purchase
  Future<List<PurchaseItem>> getItemsForPurchase(int purchaseId) {
    return (select(purchaseItems)..where((t) => t.purchaseId.equals(purchaseId))).get();
  }

  // Update Purchase with Items
  Future<void> updatePurchaseWithItems(int purchaseId, PurchasesCompanion purchase, List<PurchaseItemsCompanion> items) {
    return transaction(() async {
      final updatedPurchase = purchase.copyWith(updatedAt: Value(DateTime.now()));
      await (update(purchases)..where((t) => t.id.equals(purchaseId))).write(updatedPurchase);
      await (delete(purchaseItems)..where((t) => t.purchaseId.equals(purchaseId))).go();
      for (var item in items) {
        await into(purchaseItems).insert(item.copyWith(purchaseId: Value(purchaseId)));
      }
    });
  }
  // Aggregation: Calc Stats locally in DB
  Future<SupplierStats> getSupplierStats(int supplierId) async {
    final query = customSelect(
      'SELECT SUM(total_amount) as total, SUM(paid_amount) as paid, SUM(remaining_amount) as debt, COUNT(*) as count '
      'FROM purchases WHERE supplier_id = ? AND status = \'Final\'',
      variables: [Variable.withInt(supplierId)],
      readsFrom: {purchases},
    );

    final result = await query.getSingle();
    
    return SupplierStats(
      totalPurchases: result.read<double?>('total') ?? 0.0,
      totalPaid: result.read<double?>('paid') ?? 0.0,
      totalDebt: result.read<double?>('debt') ?? 0.0,
      purchaseCount: result.read<int>('count'),
    );
  }

  Future<Map<int, SupplierStats>> getBatchSupplierStats(List<int> supplierIds) async {
    if (supplierIds.isEmpty) return {};
    
    final query = customSelect(
      'SELECT supplier_id, '
      'SUM(total_amount) as total, '
      'SUM(paid_amount) as paid, '
      'SUM(remaining_amount) as debt, '
      'COUNT(*) as count '
      'FROM purchases '
      'WHERE supplier_id IN (${supplierIds.join(',')}) AND status = \'Final\' '
      'GROUP BY supplier_id',
      readsFrom: {purchases},
    );
    
    final rows = await query.get();
    final Map<int, SupplierStats> result = {};
    
    for (var row in rows) {
       final cid = row.read<int>('supplier_id');
       result[cid] = SupplierStats(
         totalPurchases: row.read<double?>('total') ?? 0.0,
         totalPaid: row.read<double?>('paid') ?? 0.0,
         totalDebt: row.read<double?>('debt') ?? 0.0,
         purchaseCount: row.read<int>('count'),
       );
    }
    
    return result;
  }

  // ============ CAISSE (Cash Drawer) QUERIES ============
  
  /// Get purchases for Caisse display (READ ONLY)
  Future<List<Map<String, dynamic>>> getCaisseTransactions({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
    int limit = 30,
  }) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    String whereClause = "date >= ? AND date <= ? AND status = 'Final'";
    List<Variable> variables = [
      Variable.withDateTime(startDate),
      Variable.withDateTime(endOfDay),
    ];
    
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClause += " AND supplier_name LIKE ?";
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final query = customSelect(
      'SELECT id, date, supplier_name, paid_amount as amount '
      'FROM purchases '
      'WHERE $whereClause '
      'ORDER BY date DESC, id DESC '
      'LIMIT ?',
      variables: [...variables, Variable.withInt(limit)],
      readsFrom: {purchases},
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

  /// Get total paid amount for Caisse summary
  Future<double> getCaisseTotals(DateTime startDate, DateTime endDate) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    final result = await customSelect(
      'SELECT COALESCE(SUM(paid_amount), 0.0) as total '
      'FROM purchases '
      "WHERE date >= ? AND date <= ? AND status = 'Final'",
      variables: [
        Variable.withDateTime(startDate),
        Variable.withDateTime(endOfDay),
      ],
      readsFrom: {purchases},
    ).getSingle();
    
    return result.read<double?>('total') ?? 0.0;
  }

  /// Get count of purchases for Caisse pagination
  Future<int> getCaisseCount({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
  }) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    String whereClause = "date >= ? AND date <= ? AND status = 'Final'";
    List<Variable> variables = [
      Variable.withDateTime(startDate),
      Variable.withDateTime(endOfDay),
    ];
    
    if (searchQuery != null && searchQuery.isNotEmpty) {
      whereClause += " AND supplier_name LIKE ?";
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final result = await customSelect(
      'SELECT COUNT(*) as cnt FROM purchases WHERE $whereClause',
      variables: variables,
      readsFrom: {purchases},
    ).getSingle();
    
    return result.read<int>('cnt');
  }
  
  // Get all purchases for sync
  Future<List<Purchase>> getAllPurchasesForSync() {
    return select(purchases).get();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'purchases.db'));
    return NativeDatabase(file);
  });
}
