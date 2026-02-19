import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'suppliers_database.g.dart';

late SuppliersDatabase suppliersDatabase;

class Suppliers extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get synchro => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  // Fiscal Info
  TextColumn get rc => text().nullable()();
  TextColumn get nif => text().nullable()();
  TextColumn get ai => text().nullable()();
  TextColumn get rib => text().nullable()();
  
  // Financial Info
  RealColumn get totalAmounts => real().withDefault(const Constant(0.0)).named('total_amounts')();
  RealColumn get debt => real().withDefault(const Constant(0.0))();
  RealColumn get paid => real().withDefault(const Constant(0.0))();

  // Sync Fields
  TextColumn get invoicePrefix => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();
  TextColumn get syncId => text().nullable().named('sync_id')();
}

@DriftDatabase(tables: [Suppliers])
class SuppliersDatabase extends _$SuppliersDatabase {
  SuppliersDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 4; // Bump for SyncId

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await customStatement('CREATE INDEX IF NOT EXISTS idx_suppliers_name_id ON suppliers (name, id);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_suppliers_phone ON suppliers (phone);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_suppliers_nif ON suppliers (nif);');
    },
    onUpgrade: (Migrator m, int from, int to) async {
       if (from < 2) {
        await m.addColumn(suppliers, suppliers.synchro);
        await m.addColumn(suppliers, suppliers.isDeleted);
       }
       if (from < 3) {
         // Version 3: Add sync columns
         try { await m.addColumn(suppliers, suppliers.invoicePrefix); } catch (_) {}
         try { await m.addColumn(suppliers, suppliers.updatedAt); } catch (_) {}
       }
       if (from < 4) {
         // Version 4: Add syncId for unique supplier identification
         try { await m.addColumn(suppliers, suppliers.syncId); } catch (_) {}
       }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // Get all suppliers (for sync)
  Future<List<Supplier>> getAllSuppliers() => select(suppliers).get();

  Future<bool> updateSupplier(Supplier product) {
    return update(suppliers).replace(product);
  }

  Future<int> createSupplier(SuppliersCompanion supplier) {
    return into(suppliers).insert(supplier);
  }
  
  Future<Supplier?> getSupplierById(int id) {
    return (select(suppliers)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  // Full fetch
  Future<List<Supplier>> getSuppliersCursor(int pageSize, {String? lastSupplierName, int? lastSupplierId, String searchQuery = ''}) {
    return (select(suppliers)
      ..where((t) {
        final query = searchQuery.toLowerCase();
        final searchFilter = (t.name.lower().contains(query) | 
                             t.phone.contains(query) |
                             t.nif.contains(query)) &
                             t.isDeleted.equals(false);
         
        if (lastSupplierName != null && lastSupplierId != null) {
           return searchFilter & (t.name.isBiggerThanValue(lastSupplierName) | 
                                 (t.name.equals(lastSupplierName) & t.id.isBiggerThanValue(lastSupplierId)));
        }
        return searchFilter;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.name), (t) => OrderingTerm(expression: t.id)])
      ..limit(pageSize)
    ).get();
  }

  // Optimized fetch for List View (Name, Phone, Debt only)
  Future<List<TypedResult>> getSuppliersSummaryCursor(int pageSize, {String? lastSupplierName, int? lastSupplierId, String searchQuery = ''}) {
    final queryStr = searchQuery.toLowerCase();
    
    final query = selectOnly(suppliers)
      ..addColumns([suppliers.id, suppliers.name, suppliers.phone, suppliers.debt]);

    // Build Where Clause
    Expression<bool> predicate = suppliers.isDeleted.equals(false);
    if (searchQuery.isNotEmpty) {
      predicate = predicate & (suppliers.name.lower().contains(queryStr) | 
                  suppliers.phone.contains(queryStr) |
                  suppliers.nif.contains(queryStr));
    }
    
    // Pagination
    if (lastSupplierName != null && lastSupplierId != null) {
      final pagination = suppliers.name.isBiggerThanValue(lastSupplierName) | 
                         (suppliers.name.equals(lastSupplierName) & suppliers.id.isBiggerThanValue(lastSupplierId));
      predicate = predicate & pagination;
    }

    query.where(predicate);
    
    query.orderBy([
      OrderingTerm(expression: suppliers.name),
      OrderingTerm(expression: suppliers.id)
    ]);
    
    query.limit(pageSize);

    return query.get();
  }

  Future<int> getSuppliersCount({String searchQuery = ''}) async {
    final countExp = suppliers.id.count();
    final query = selectOnly(suppliers)..addColumns([countExp]);
    
    Expression<bool> predicate = suppliers.isDeleted.equals(false);
    if (searchQuery.isNotEmpty) {
      predicate = predicate & (suppliers.name.lower().contains(searchQuery.toLowerCase()) | 
                  suppliers.phone.contains(searchQuery) |
                  suppliers.nif.contains(searchQuery));
    }
    query.where(predicate);

    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // Delete supplier (for sync)
  Future<int> deleteSupplier(int id) {
    return (delete(suppliers)..where((t) => t.id.equals(id))).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'suppliers.db'));
    return NativeDatabase(file);
  });
}
