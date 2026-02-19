import 'dart:io';
// Rebuild trigger
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../services/deleted_records_service.dart';
import '../services/settings_service.dart';

part 'database.g.dart';

late AppDatabase database;

// New ProductFamilies Table
class ProductFamilies extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
}

class Products extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get barCode => text().nullable().named('bar_code')();
  TextColumn get category => text().nullable()();
  RealColumn get purchasePrice => real().withDefault(const Constant(0.0)).named('purchase_price')();
  RealColumn get salePrice => real().withDefault(const Constant(0.0)).named('sale_price')();
  RealColumn get stock => real().withDefault(const Constant(0.0))();
  TextColumn get unit => text().nullable()();
  TextColumn get imagePath => text().nullable().named('image_path')();  // Full image path
  TextColumn get thumbnailPath => text().nullable().named('thumbnail_path')();  // Thumbnail path
  
  // Sync Fields
  TextColumn get syncId => text().nullable().named('sync_id')();  // Unique ID for sync
  TextColumn get invoicePrefix => text().nullable()();
  DateTimeColumn get updatedAt => dateTime().nullable()();

  // New Fields
  TextColumn get reference => text().nullable()();
  DateTimeColumn get expiryDate => dateTime().nullable().named('expiry_date')();

  // Family Link
  IntColumn get familyId => integer().nullable().references(ProductFamilies, #id)();
}


@DriftDatabase(tables: [Products, ProductFamilies])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 7;
  
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) {
      return m.createAll();
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
         // Defensive migration to ensure columns exist
         try { await m.addColumn(products, products.barCode); } catch (_) {}
         try { await m.addColumn(products, products.category); } catch (_) {}
         try { await m.addColumn(products, products.purchasePrice); } catch (_) {}
         try { await m.addColumn(products, products.salePrice); } catch (_) {}
         try { await m.addColumn(products, products.stock); } catch (_) {}
         try { await m.addColumn(products, products.unit); } catch (_) {}
      }
      if (from < 3) {
         // Add image columns
         try { await m.addColumn(products, products.imagePath); } catch (_) {}
         try { await m.addColumn(products, products.thumbnailPath); } catch (_) {}
      }
      if (from < 4) {
         // Version 4: Add sync columns
         try { await m.addColumn(products, products.invoicePrefix); } catch (_) {}
         try { await m.addColumn(products, products.updatedAt); } catch (_) {}
      }
      if (from < 5) {
         // Version 5: Add syncId for unique product identification
         try { await m.addColumn(products, products.syncId); } catch (_) {}
      }
      if (from < 6) {
         // Version 6: Add reference and expiryDate
         try { await m.addColumn(products, products.reference); } catch (_) {}
         try { await m.addColumn(products, products.expiryDate); } catch (_) {}
      }
      if (from < 7) {
         // Version 7: Product Families
         try { await m.createTable(productFamilies); } catch (_) {}
         try { await m.addColumn(products, products.familyId); } catch (_) {}
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // Product Family Methods
  Future<List<ProductFamily>> getAllFamilies() => select(productFamilies).get();
  
  Future<int> createFamily(String name) {
    return into(productFamilies).insert(ProductFamiliesCompanion(name: Value(name)));
  }

  Future<bool> updateFamily(ProductFamily family) {
    return update(productFamilies).replace(family);
  }

  Future<int> deleteFamily(int id) {
    return (delete(productFamilies)..where((t) => t.id.equals(id))).go();
  }

  // Get products by family ID (for Vente Rapide grid)
  Future<List<Product>> getProductsByFamilyId(int familyId) {
    return (select(products)
      ..where((t) => t.familyId.equals(familyId))
      ..orderBy([(t) => OrderingTerm(expression: t.name)])
    ).get();
  }

  // Get all products (for sync)
  Future<List<Product>> getAllProducts() => select(products).get();

  Future<bool> updateProduct(Product product) {
    return update(products).replace(product.copyWith(updatedAt: Value(DateTime.now())));
  }

  Future<List<Product>> getProductsCursor(int pageSize, {String? lastProductName, int? lastProductId, String searchQuery = ''}) {
    return (select(products)
      ..where((t) {
        final query = searchQuery.toLowerCase();
        // Search Filter
        final searchFilter = t.name.lower().contains(query) | 
                             t.barCode.contains(query);
         
        // Cursor Pagination Logic
        if (lastProductName != null && lastProductId != null) {
           return searchFilter & (t.name.isBiggerThanValue(lastProductName) | 
                                 (t.name.equals(lastProductName) & t.id.isBiggerThanValue(lastProductId)));
        }
        return searchFilter;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.name), (t) => OrderingTerm(expression: t.id)])
      ..limit(pageSize)
    ).get();
  }

  Future<int> getProductsCount({String searchQuery = ''}) async {
    final countExp = products.id.count();
    final query = selectOnly(products)..addColumns([countExp]);
    
    if (searchQuery.isNotEmpty) {
      query.where(products.name.lower().contains(searchQuery.toLowerCase()) | 
                  products.barCode.contains(searchQuery));
    }

    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }
  
  Future<Product?> getProductById(int id) {
    return (select(products)..where((t) => t.id.equals(id))).getSingleOrNull();
  }
  
  Future<void> updateStockQuantity(int productId, double delta) async {
    // Delta can be positive (add to stock) or negative (remove from stock)
    await customStatement(
      'UPDATE products SET stock = stock + ? WHERE id = ?',
      [delta, productId],
    );
    // Update timestamp for sync
    await (update(products)..where((t) => t.id.equals(productId)))
        .write(ProductsCompanion(updatedAt: Value(DateTime.now())));
  }
  
  Future<int> deleteProduct(int id) async {
    // Get product first to know its prefix
    final product = await (select(products)..where((t) => t.id.equals(id))).getSingleOrNull();
    if (product == null) return 0;

    final count = await (delete(products)..where((t) => t.id.equals(id))).go();
    
    if (count > 0) {
      // Track deletion for sync
      final prefix = product.invoicePrefix ?? await SettingsService.getInvoicePrefix();
      await DeletedRecordsService.trackDeletion(
        tableName: 'products',
        localId: id,
        invoicePrefix: prefix,
      );
    }
    
    return count;
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'db.sqlite'));
    return NativeDatabase(file);
  });
}
