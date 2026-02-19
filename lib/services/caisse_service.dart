import '../database/sales_database.dart';
import '../database/purchases_database.dart';
import '../database/client_payments_database.dart';
import '../database/supplier_payments_database.dart';
import '../models/caisse_models.dart';

/// Service for Cash Drawer (Caisse) functionality
/// Combines data from 4 databases: Sales, Purchases, Client Payments, Supplier Payments
class CaisseService {
  
  /// Get all transactions from 4 databases, merged and sorted
  /// Uses parallel execution for optimal performance
  Future<List<CaisseTransaction>> getTransactions({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
    int page = 1,
    int limit = 30,
  }) async {
    // Strategy: To ensure correct global sorting across 4 independent DBs,
    // we must fetch (page * limit) items from EACH db, merge them, sort them,
    // and then extract the specific slice for the current page.
    // Example: Page 2 (items 31-60). We fetch 60 from Sales, 60 from Purchases, etc.
    // Merging guarantees we don't miss a recent transaction from one DB that would appear in page 1 of global list.
    
    final fetchLimit = page * limit;

    // Parallel execution for speed - all 4 queries run simultaneously
    final results = await Future.wait([
      salesDatabase.getCaisseTransactions(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
        limit: fetchLimit,
      ),
      purchasesDatabase.getCaisseTransactions(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
        limit: fetchLimit,
      ),
      clientPaymentsDatabase.getCaisseTransactions(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
        limit: fetchLimit,
      ),
      supplierPaymentsDatabase.getCaisseTransactions(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
        limit: fetchLimit,
      ),
    ]);

    final List<CaisseTransaction> allTransactions = [];

    // Sales (Recette - Green)
    for (var row in results[0]) {
      allTransactions.add(CaisseTransaction.fromSale(
        id: row['id'] as int,
        clientName: row['client_name'] as String,
        amount: row['amount'] as double,
        date: row['date'] as DateTime,
      ));
    }

    // Purchases (Dépense - Red)
    for (var row in results[1]) {
      allTransactions.add(CaisseTransaction.fromPurchase(
        id: row['id'] as int,
        supplierName: row['supplier_name'] as String,
        amount: row['amount'] as double,
        date: row['date'] as DateTime,
      ));
    }

    // Client Payments (Recette - Green)
    for (var row in results[2]) {
      allTransactions.add(CaisseTransaction.fromClientPayment(
        id: row['id'] as int,
        clientName: row['client_name'] as String,
        amount: row['amount'] as double,
        date: row['date'] as DateTime,
      ));
    }

    // Supplier Payments (Dépense - Red)
    for (var row in results[3]) {
      allTransactions.add(CaisseTransaction.fromSupplierPayment(
        id: row['id'] as int,
        supplierName: row['supplier_name'] as String,
        amount: row['amount'] as double,
        date: row['date'] as DateTime,
      ));
    }

    // Sort by date DESC, then by ID DESC for consistent ordering
    allTransactions.sort((a, b) {
      final dateCompare = b.date.compareTo(a.date);
      if (dateCompare != 0) return dateCompare;
      return b.id.compareTo(a.id);
    });

    // Pagination: Skip previous pages and take current page's limit
    final startIndex = (page - 1) * limit;
    
    // Safety check just in case
    if (startIndex >= allTransactions.length) {
      return [];
    }
    
    return allTransactions.skip(startIndex).take(limit).toList();
  }

  /// Get totals summary using parallel queries
  /// Returns CaisseTotals with recettes, depenses, and calculated total
  Future<CaisseTotals> getTotals({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    // Parallel execution for all 4 totals
    final results = await Future.wait([
      salesDatabase.getCaisseTotals(startDate, endDate),
      purchasesDatabase.getCaisseTotals(startDate, endDate),
      clientPaymentsDatabase.getCaisseTotals(startDate, endDate),
      supplierPaymentsDatabase.getCaisseTotals(startDate, endDate),
    ]);

    // Recettes = Sales + Client Payments (money coming in)
    final recettes = results[0] + results[2];
    
    // Dépenses = Purchases + Supplier Payments (money going out)
    final depenses = results[1] + results[3];

    return CaisseTotals(recettes: recettes, depenses: depenses);
  }

  /// Get total count of all transactions for pagination
  Future<int> getTotalCount({
    required DateTime startDate,
    required DateTime endDate,
    String? searchQuery,
  }) async {
    final counts = await Future.wait([
      salesDatabase.getCaisseCount(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
      ),
      purchasesDatabase.getCaisseCount(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
      ),
      clientPaymentsDatabase.getCaisseCount(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
      ),
      supplierPaymentsDatabase.getCaisseCount(
        startDate: startDate,
        endDate: endDate,
        searchQuery: searchQuery,
      ),
    ]);

    return counts[0] + counts[1] + counts[2] + counts[3];
  }
}

/// Global singleton instance of CaisseService
final caisseService = CaisseService();
