import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
// import 'database.dart'; // Removing this to avoid circular dependencies if possible, or keep if needed for shared types. Actually Client type comes from clients_database.dart usually or we define DTOs.
import 'clients_database.dart'; // Import Clients Table Definition for Client type in DTO

part 'sales_database.g.dart';

late SalesDatabase salesDatabase;

// Sales Table
class Sales extends Table {
  IntColumn get id => integer().autoIncrement()();
  // Client Info
  IntColumn get clientId => integer().nullable()(); // Can be null for "Comptoir" logic
  TextColumn get clientName => text().withDefault(const Constant('Client Comptoir'))();
  
  // Amounts
  RealColumn get totalAmount => real().withDefault(const Constant(0.0))();
  RealColumn get paidAmount => real().withDefault(const Constant(0.0))();
  RealColumn get remainingAmount => real().withDefault(const Constant(0.0))();
  RealColumn get discount => real().withDefault(const Constant(0.0))();
  
  // Status
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  TextColumn get status => text().withDefault(const Constant('Final'))(); // New: Final, Pending, Cancelled
  DateTimeColumn get date => dateTime().withDefault(currentDate)();
  
  // Invoice Prefix for unique identification
  TextColumn get invoicePrefix => text().nullable()();
  // Original ID from sync - preserves the original invoice number from other users
  IntColumn get originalId => integer().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
}

// Sale Items Table
class SaleItems extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get saleId => integer().references(Sales, #id, onDelete: KeyAction.cascade)();
  
  // Product Snapshot
  IntColumn get productId => integer()();
  TextColumn get productName => text()();
  RealColumn get price => real()(); // Sale price
  RealColumn get purchasePrice => real().withDefault(const Constant(0.0))(); // Cost price for profit calc
  RealColumn get quantity => real()();
  RealColumn get colis => real().withDefault(const Constant(0.0))();
  RealColumn get total => real()();
}

// Stats DTO
class ClientStats {
  final double totalSales;
  final double totalPaid;
  final double totalDebt;
  final int saleCount;

  ClientStats({required this.totalSales, required this.totalPaid, required this.totalDebt, required this.saleCount});
}

// Client with Stats DTO for List Screen
class ClientWithStats {
  final Client client;
  final ClientStats stats;
  ClientWithStats({required this.client, required this.stats});
}

@DriftDatabase(tables: [Sales, SaleItems])
class SalesDatabase extends _$SalesDatabase {
  SalesDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 8; // Bump Version for originalId

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await customStatement('PRAGMA foreign_keys = ON');
      // Indexes for Performance
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_date_id ON sales(date, id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client ON sales(client_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items(product_id)');
      // New Index for Stats
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client_status ON sales(client_id, status)'); 
    },
    onUpgrade: (Migrator m, int from, int to) async {
       if (from < 2) {
          // Add indices on upgrade
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items(product_id)');
          // Ensure others exist too
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_date_id ON sales(date, id)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client ON sales(client_id)');
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id)');
       }
       if (from < 3) {
          await m.addColumn(sales, sales.status);
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client_status ON sales(client_id, status)');
       }
       if (from < 4) {
          await m.addColumn(saleItems, saleItems.purchasePrice);
       }
       if (from < 5) {
          // Version 5 adds new indexes (handled in beforeOpen)
          await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client_name ON sales(client_name)');
       }
       if (from < 6) {
          // Version 6: Add invoice prefix column
          await m.addColumn(sales, sales.invoicePrefix);
       }
       if (from < 7) {
          // Version 7: Add updatedAt column
          try { await m.addColumn(sales, sales.updatedAt); } catch (_) {}
       }
       if (from < 8) {
          // Version 8: Add originalId for sync invoice numbers
          try { await m.addColumn(sales, sales.originalId); } catch (_) {}
       }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
      // Ensure indexes exist (safe due to IF NOT EXISTS)
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_date_id ON sales(date, id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client ON sales(client_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sale_items_product ON sale_items(product_id)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client_status ON sales(client_id, status)');
      // Caisse optimization indexes
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_client_name ON sales(client_name)');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_sales_date_status ON sales(date, status)');
    },
  );

  // CRUD Operations
  
  // Create Sale with Items Transaction
  Future<int> createSaleWithItems(SalesCompanion sale, List<SaleItemsCompanion> items) {
    return transaction(() async {
      final saleId = await into(sales).insert(sale);
      
      for (var item in items) {
        await into(saleItems).insert(item.copyWith(saleId: Value(saleId)));
      }
      
      return saleId;
    });
  }

  // Aggregation: Calc Stats locally in DB
  Future<ClientStats> getClientFinancialStats(int clientId) async {
    final query = customSelect(
      'SELECT SUM(total_amount) as total, SUM(paid_amount) as paid, SUM(remaining_amount) as debt, COUNT(*) as count '
      'FROM sales WHERE client_id = ? AND status = \'Final\'',
      variables: [Variable.withInt(clientId)],
      readsFrom: {sales},
    );

    final result = await query.getSingle();
    
    return ClientStats(
      totalSales: result.read<double?>('total') ?? 0.0,
      totalPaid: result.read<double?>('paid') ?? 0.0,
      totalDebt: result.read<double?>('debt') ?? 0.0,
      saleCount: result.read<int>('count'),
    );
  }

  // Get Sales List (Paginated)
  Future<List<Sale>> getSalesCursor(int pageSize, {int? lastSaleId, DateTime? lastDate, String? searchQuery}) {
    return (select(sales)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        
        // Search Logic
        if (searchQuery != null && searchQuery.trim().isNotEmpty) {
           final cleanQuery = searchQuery.trim();
           final id = int.tryParse(cleanQuery);
           if (id != null) {
              // Exact ID match or Name contains
              predicate = predicate & (t.id.equals(id) | t.clientName.contains(cleanQuery));
           } else {
              predicate = predicate & t.clientName.contains(cleanQuery);
           }
        }

        if (lastSaleId != null && lastDate != null) {
          // Pagination: Older dates come after (descending logic usually for sales)
          // Sort by Date Desc, ID Desc
          return predicate & (t.date.isSmallerThanValue(lastDate) | 
                 (t.date.equals(lastDate) & t.id.isSmallerThanValue(lastSaleId)));
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc), 
                 (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc)])
      ..limit(pageSize)
    ).get();
  }
  
  // Get Sales Count
  Future<int> getSalesCount({String? searchQuery, DateTime? startDate, DateTime? endDate}) async {
    final countExp = sales.id.count();
    var query = selectOnly(sales)..addColumns([countExp]);
    
    Expression<bool> predicate = const Constant(true);

    if (startDate != null) {
      predicate = predicate & sales.date.isBiggerOrEqualValue(startDate);
    }
    if (endDate != null) {
      final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
      predicate = predicate & sales.date.isSmallerOrEqualValue(endOfDay);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
       final cleanQuery = searchQuery.trim();
       final id = int.tryParse(cleanQuery);
       if (id != null) {
          predicate = predicate & (sales.id.equals(id) | sales.clientName.contains(cleanQuery));
       } else {
          predicate = predicate & sales.clientName.contains(cleanQuery);
       }
    }
    
    query.where(predicate);
    
    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // Get Sales Paged (Offset-based)
  Future<List<Sale>> getSalesPaged(int pageSize, int offset, {String? searchQuery, DateTime? startDate, DateTime? endDate}) {
    return (select(sales)
      ..where((t) {
        Expression<bool> predicate = const Constant(true);
        
        if (startDate != null) {
          predicate = predicate & t.date.isBiggerOrEqualValue(startDate);
        }
        if (endDate != null) {
          final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
          predicate = predicate & t.date.isSmallerOrEqualValue(endOfDay);
        }

        if (searchQuery != null && searchQuery.isNotEmpty) {
           final id = int.tryParse(searchQuery);
           if (id != null) {
              predicate = predicate & (t.clientName.contains(searchQuery) | t.id.equals(id));
           } else {
              predicate = predicate & t.clientName.contains(searchQuery);
           }
        }
        return predicate;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc), 
                 (t) => OrderingTerm(expression: t.id, mode: OrderingMode.desc)])
      ..limit(pageSize, offset: offset)
    ).get();
  }
  
  // Join Query for Client List
  Future<List<ClientWithStats>> getClientsWithStats(
    int pageSize, {
    String? lastClientName, 
    int? lastClientId, 
    String searchQuery = ''
  }) async {
    // Placeholder - Logic implemented in ClientListScreen using Batch Fetch
    return []; 
  }

  Future<Map<int, ClientStats>> getBatchClientStats(List<int> clientIds) async {
    if (clientIds.isEmpty) return {};
    
    final query = customSelect(
      'SELECT client_id, '
      'SUM(total_amount) as total, '
      'SUM(paid_amount) as paid, '
      'SUM(remaining_amount) as debt, '
      'COUNT(*) as count '
      'FROM sales '
      'WHERE client_id IN (${clientIds.join(',')}) AND status = \'Final\' '
      'GROUP BY client_id',
      readsFrom: {sales},
    );
    
    final rows = await query.get();
    final Map<int, ClientStats> result = {};
    
    for (var row in rows) {
       final cid = row.read<int>('client_id');
       result[cid] = ClientStats(
         totalSales: row.read<double?>('total') ?? 0.0,
         totalPaid: row.read<double?>('paid') ?? 0.0,
         totalDebt: row.read<double?>('debt') ?? 0.0,
         saleCount: row.read<int>('count'),
       );
    }
    
    return result;
  }

  
  // Delete Sale (Cascade handles items)
  Future<void> deleteSale(int id) {
    return (delete(sales)..where((t) => t.id.equals(id))).go();
  }

  // Get Items for a Sale
  Future<List<SaleItem>> getItemsForSale(int saleId) {
    return (select(saleItems)..where((t) => t.saleId.equals(saleId))).get();
  }

  // Update Sale with Items (Transaction: Delete old items, insert new)
  Future<void> updateSaleWithItems(int saleId, SalesCompanion sale, List<SaleItemsCompanion> items) {
    return transaction(() async {
      // 1. Update Sale Header
      final updatedSale = sale.copyWith(updatedAt: Value(DateTime.now()));
      await (update(sales)..where((t) => t.id.equals(saleId))).write(updatedSale);
      
      // 2. Delete Old Items
      await (delete(saleItems)..where((t) => t.saleId.equals(saleId))).go();
      
      // 3. Insert New Items
      for (var item in items) {
        await into(saleItems).insert(item.copyWith(saleId: Value(saleId)));
      }
    });
  }

  // ============ STATISTICS SUMMARY (Optimized for Statistics Screen) ============
  /// Returns total sales amount, total paid, and total profit for a date range.
  /// Uses indexed date column for fast lookup.
  Future<Map<String, double>> getStatsSummary(DateTime startDate, DateTime endDate) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    // Query 1: Total Sales Amount + Total Paid (versements)
    final salesQuery = customSelect(
      'SELECT COALESCE(SUM(total_amount), 0.0) as total_sales, '
      'COALESCE(SUM(paid_amount), 0.0) as total_paid '
      'FROM sales '
      'WHERE date >= ? AND date <= ? AND status = \'Final\'',
      variables: [Variable.withDateTime(startDate), Variable.withDateTime(endOfDay)],
      readsFrom: {sales},
    );
    
    // Query 2: Total Profit = SUM((price - purchase_price) * quantity)
    final profitQuery = customSelect(
      'SELECT COALESCE(SUM((si.price - si.purchase_price) * si.quantity), 0.0) as total_profit '
      'FROM sale_items si '
      'INNER JOIN sales s ON si.sale_id = s.id '
      'WHERE s.date >= ? AND s.date <= ? AND s.status = \'Final\'',
      variables: [Variable.withDateTime(startDate), Variable.withDateTime(endOfDay)],
      readsFrom: {sales, saleItems},
    );
    
    // Run both queries in parallel
    final results = await Future.wait([
      salesQuery.getSingle(),
      profitQuery.getSingle(),
    ]);
    
    return {
      'totalSales': results[0].read<double?>('total_sales') ?? 0.0,
      'totalPaid': results[0].read<double?>('total_paid') ?? 0.0,
      'totalProfit': results[1].read<double?>('total_profit') ?? 0.0,
    };
  }

  // ============ CAISSE (Cash Drawer) QUERIES ============
  
  /// Get sales for Caisse display (READ ONLY)
  /// Returns list of maps with: id, date, client_name, amount (paid_amount)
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
      whereClause += " AND client_name LIKE ?";
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final query = customSelect(
      'SELECT id, date, client_name, paid_amount as amount '
      'FROM sales '
      'WHERE $whereClause '
      'ORDER BY date DESC, id DESC '
      'LIMIT ?',
      variables: [...variables, Variable.withInt(limit)],
      readsFrom: {sales},
    );
    
    final rows = await query.get();
    return rows.map((row) {
      // Drift stores DateTime as seconds since epoch, returns as DateTime
      final dateValue = row.read<DateTime?>('date');
      return {
        'id': row.read<int>('id'),
        'date': dateValue ?? DateTime.now(),
        'client_name': row.read<String?>('client_name') ?? 'Client Comptoir',
        'amount': row.read<double?>('amount') ?? 0.0,
      };
    }).toList();
  }

  /// Get total paid amount for Caisse summary
  Future<double> getCaisseTotals(DateTime startDate, DateTime endDate) async {
    final endOfDay = DateTime(endDate.year, endDate.month, endDate.day, 23, 59, 59);
    
    final result = await customSelect(
      'SELECT COALESCE(SUM(paid_amount), 0.0) as total '
      'FROM sales '
      "WHERE date >= ? AND date <= ? AND status = 'Final'",
      variables: [
        Variable.withDateTime(startDate),
        Variable.withDateTime(endOfDay),
      ],
      readsFrom: {sales},
    ).getSingle();
    
    return result.read<double?>('total') ?? 0.0;
  }

  /// Get count of sales for Caisse pagination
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
      whereClause += " AND client_name LIKE ?";
      variables.add(Variable.withString('$searchQuery%'));
    }
    
    final result = await customSelect(
      'SELECT COUNT(*) as cnt FROM sales WHERE $whereClause',
      variables: variables,
      readsFrom: {sales},
    ).getSingle();
    
    return result.read<int>('cnt');
  }

  // Get all sales for sync
  Future<List<Sale>> getAllSalesForSync() {
    return select(sales).get();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'sales.db'));
    return NativeDatabase(file);
  });
}
