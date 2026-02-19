import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'settings_service.dart';
import 'supabase_service.dart';
import 'deleted_records_service.dart';
import '../database/database.dart';
import '../database/sales_database.dart';
import '../database/purchases_database.dart';
import '../database/clients_database.dart';
import '../database/suppliers_database.dart';
import '../database/client_payments_database.dart';
import '../database/client_payments_database.dart' as client_db;
import '../database/supplier_payments_database.dart';
import '../database/supplier_payments_database.dart' as supplier_db;

const _uuid = Uuid();

/// SyncService - Handles bidirectional data synchronization with Supabase
/// Uses Delta Sync: Only uploads new and modified records since last sync
class SyncService {
  static bool _isSyncing = false;
  
  /// Check if sync is currently in progress
  static bool get isSyncing => _isSyncing;
  
  /// Get Supabase client
  static SupabaseClient get _client => SupabaseService.client;
  
  /// Sync all data bidirectionally (Delta Sync)
  static Future<SyncResult> syncAll() async {
    if (_isSyncing) {
      return SyncResult(success: false, message: 'المزامنة جارية بالفعل');
    }
    
    final storeId = await SettingsService.getStoreId();
    debugPrint('🔄 SyncService: Starting DELTA sync with storeId=$storeId');
    
    if (storeId.isEmpty) {
      debugPrint('❌ SyncService: No storeId found');
      return SyncResult(success: false, message: 'لم يتم تحديد Store ID');
    }
    
    final invoicePrefix = await SettingsService.getInvoicePrefix();
    final lastSyncTime = await SettingsService.getLastSyncTime();
    
    debugPrint('🔄 invoicePrefix=$invoicePrefix');
    debugPrint('🔄 lastSyncTime=${lastSyncTime?.toIso8601String() ?? 'NEVER (Full Sync)'}');
    
    _isSyncing = true;
    int uploaded = 0;
    int downloaded = 0;
    int deleted = 0;
    int localDeleted = 0;
    List<String> errors = [];
    
    try {
      // STEP 1: Download deletion log and delete local records that others deleted
      debugPrint('📥 Step 1: Downloading deletion log...');
      localDeleted = await _syncDeletionLog(storeId, invoicePrefix);
      debugPrint('📥 Deleted $localDeleted local records from deletion log');
      
      // STEP 2: Process our pending deletions (upload to server + deletion_log)
      debugPrint('🗑️ Step 2: Processing our deletions...');
      deleted = await _processServerDeletions(storeId, invoicePrefix);
      debugPrint('🗑️ Deleted $deleted records from server');
      
      // STEP 3: Sync all tables (DELTA - only changed records)
      debugPrint('📦 Syncing Products (Delta)...');
      final productResult = await _syncProducts(storeId, invoicePrefix, lastSyncTime);
      uploaded += productResult.uploaded;
      downloaded += productResult.downloaded;
      debugPrint('📦 Products: ↑${productResult.uploaded} ↓${productResult.downloaded}');
      
      debugPrint('👥 Syncing Clients (Delta)...');
      final clientResult = await _syncClients(storeId, invoicePrefix, lastSyncTime);
      uploaded += clientResult.uploaded;
      downloaded += clientResult.downloaded;
      debugPrint('👥 Clients: ↑${clientResult.uploaded} ↓${clientResult.downloaded}');
      
      debugPrint('🏭 Syncing Suppliers (Delta)...');
      final supplierResult = await _syncSuppliers(storeId, invoicePrefix, lastSyncTime);
      uploaded += supplierResult.uploaded;
      downloaded += supplierResult.downloaded;
      debugPrint('🏭 Suppliers: ↑${supplierResult.uploaded} ↓${supplierResult.downloaded}');
      
      debugPrint('🧾 Syncing Sales (Delta)...');
      final salesResult = await _syncSales(storeId, invoicePrefix, lastSyncTime);
      debugPrint('🧾 Sales: ↑${salesResult.uploaded} ↓${salesResult.downloaded}');
      
      debugPrint('🛒 Syncing Purchases (Delta)...');
      final purchasesResult = await _syncPurchases(storeId, invoicePrefix, lastSyncTime);
      debugPrint('🛒 Purchases: ↑${purchasesResult.uploaded} ↓${purchasesResult.downloaded}');

      debugPrint('💰 Syncing Client Payments (Delta)...');
      final clientPaymentsResult = await _syncClientPayments(storeId, invoicePrefix, lastSyncTime, errors);
      debugPrint('💰 Client Payments: ↑${clientPaymentsResult.uploaded} ↓${clientPaymentsResult.downloaded}');

      debugPrint('💸 Syncing Supplier Payments (Delta)...');
      final supplierPaymentsResult = await _syncSupplierPayments(storeId, invoicePrefix, lastSyncTime, errors);
      debugPrint('💸 Supplier Payments: ↑${supplierPaymentsResult.uploaded} ↓${supplierPaymentsResult.downloaded}');
      
      uploaded += productResult.uploaded + clientResult.uploaded + supplierResult.uploaded + 
                 salesResult.uploaded + purchasesResult.uploaded +
                 clientPaymentsResult.uploaded + supplierPaymentsResult.uploaded;
                 
      downloaded += productResult.downloaded + clientResult.downloaded + supplierResult.downloaded + 
                   salesResult.downloaded + purchasesResult.downloaded +
                   clientPaymentsResult.downloaded + supplierPaymentsResult.downloaded;
      
      // Update last sync time AFTER successful sync
      await SettingsService.setLastSyncTime(DateTime.now());
      
      debugPrint('✅ Delta Sync complete: ↑$uploaded ↓$downloaded 🗑️$deleted 📥$localDeleted');
      
      _isSyncing = false;
      return SyncResult(
        success: true,
        message: 'تمت المزامنة: ↑$uploaded ↓$downloaded 🗑️${deleted + localDeleted}',
        uploaded: uploaded,
        downloaded: downloaded,
        deleted: deleted + localDeleted,
        errors: errors,
      );
    } catch (e, stack) {
      _isSyncing = false;
      debugPrint('❌ Sync error: $e');
      debugPrint('Stack: $stack');
      return SyncResult(success: false, message: 'خطأ في المزامنة: $e');
    }
  }
  
  /// Download deletion log and delete local records that were deleted by others
  static Future<int> _syncDeletionLog(String storeId, String myPrefix) async {
    int localDeletedCount = 0;
    
    try {
      // Download all deletion logs for this store (from ALL users)
      final deletionLogs = await _client
          .from('deletion_log')
          .select()
          .eq('store_id', storeId);
      
      debugPrint('  Found ${deletionLogs.length} entries in deletion_log');
      
      for (final log in deletionLogs) {
        final tableName = log['table_name'] as String;
        final prefix = log['invoice_prefix'] as String? ?? '';
        final localId = log['local_id'] as int;
        
        try {
          // Delete local record if it exists (only from OTHER users)
          if (prefix != myPrefix) {
            switch (tableName) {
              case 'products':
                final products = await database.getAllProducts();
                for (final p in products) {
                  if (p.invoicePrefix == prefix) {
                    await database.deleteProduct(p.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local product: ${p.name} (prefix=$prefix)');
                  }
                }
                break;
                
              case 'sales':
                final sales = await salesDatabase.getAllSalesForSync();
                for (final s in sales) {
                  if (s.invoicePrefix == prefix) {
                    await salesDatabase.deleteSale(s.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local sale (prefix=$prefix)');
                  }
                }
                break;
                
              case 'purchases':
                final purchases = await purchasesDatabase.getAllPurchasesForSync();
                for (final p in purchases) {
                  if (p.invoicePrefix == prefix) {
                    await purchasesDatabase.deletePurchase(p.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local purchase (prefix=$prefix)');
                  }
                }
                break;
                
              case 'clients':
                final clients = await clientsDatabase.getAllClients();
                for (final c in clients) {
                  if (c.invoicePrefix == prefix) {
                    await clientsDatabase.deleteClient(c.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local client: ${c.name} (prefix=$prefix)');
                  }
                }
                break;
                
              case 'suppliers':
                final suppliers = await suppliersDatabase.getAllSuppliers();
                for (final s in suppliers) {
                  if (s.invoicePrefix == prefix) {
                    await suppliersDatabase.deleteSupplier(s.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local supplier: ${s.name} (prefix=$prefix)');
                  }
                }
                break;
                
              case 'client_payments':
                final payments = await clientPaymentsDatabase.getAllPaymentsForSync();
                for (final p in payments) {
                  // Only delete if Prefix AND Original ID match
                  if (p.invoicePrefix == prefix && p.originalId == localId) {
                    await clientPaymentsDatabase.deletePayment(p.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local client payment (prefix=$prefix, originalId=$localId)');
                  }
                }
                break;
                
              case 'supplier_payments':
                final payments = await supplierPaymentsDatabase.getAllPaymentsForSync();
                for (final p in payments) {
                  if (p.invoicePrefix == prefix && p.originalId == localId) {
                    await supplierPaymentsDatabase.deletePayment(p.id);
                    localDeletedCount++;
                    debugPrint('  Deleted local supplier payment (prefix=$prefix, originalId=$localId)');
                  }
                }
                break;
            }
          }
        } catch (e) {
          debugPrint('  Error processing deletion log entry: $e');
        }
      }
    } catch (e) {
      debugPrint('  Error downloading deletion log: $e');
    }
    
    return localDeletedCount;
  }
  
  /// Process server deletions from tracked records and add to deletion_log
  static Future<int> _processServerDeletions(String storeId, String myPrefix) async {
    int deletedCount = 0;
    
    try {
      final deletedRecords = await DeletedRecordsService.getDeletedRecords();
      debugPrint('  Found ${deletedRecords.length} pending deletions');
      
      for (final record in deletedRecords) {
        final tableName = record['table'] as String;
        final prefix = record['invoice_prefix'] as String? ?? myPrefix;
        final localId = record['local_id'] as int;
        
        try {
          // 1. Add to deletion_log on server (so other users know)
          await _client.from('deletion_log').upsert({
            'store_id': storeId,
            'table_name': tableName,
            'invoice_prefix': prefix,
            'local_id': localId,
            'deleted_by': myPrefix,
            'deleted_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,table_name,invoice_prefix,local_id');
          
          // 2. Delete from the actual table on server
          await _client
              .from(tableName)
              .delete()
              .eq('store_id', storeId)
              .eq('invoice_prefix', prefix)
              .eq('local_id', localId);
          
          debugPrint('  Deleted from server + logged: $tableName (prefix=$prefix, id=$localId)');
          deletedCount++;
        } catch (e) {
          debugPrint('  Error deleting from server: $e');
        }
      }
      
      // Clear tracked deletions after successful sync
      if (deletedCount > 0) {
        await DeletedRecordsService.clearDeletedRecords();
      }
    } catch (e) {
      debugPrint('  Error processing deletions: $e');
    }
    
    return deletedCount;
  }
  
  // ============ PRODUCTS SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncProducts(String storeId, String myPrefix, DateTime? lastSync) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localProducts = await database.getAllProducts();
      debugPrint('  Total local products: ${localProducts.length}');
      
      // Filter: Only products modified since last sync (or all if first sync)
      final productsToUpload = lastSync == null
          ? localProducts
          : localProducts.where((p) => p.updatedAt == null || p.updatedAt!.isAfter(lastSync)).toList();
      
      debugPrint('  Products to upload (delta): ${productsToUpload.length}');
      
      // Collect all syncIds for duplicate detection
      final localSyncIds = localProducts.map((p) => p.syncId ?? '').where((s) => s.isNotEmpty).toSet();
      
      // Upload only changed products
      for (final product in productsToUpload) {
        try {
          // Generate syncId if not exists
          String syncId = product.syncId ?? '';
          if (syncId.isEmpty) {
            syncId = _uuid.v4();
            // Update local record with syncId
            await (database.update(database.products)
              ..where((t) => t.id.equals(product.id)))
              .write(ProductsCompanion(syncId: Value(syncId)));
          }
          localSyncIds.add(syncId);
          
          await _client.from('products').upsert({
            'store_id': storeId,
            'invoice_prefix': product.invoicePrefix?.isNotEmpty == true ? product.invoicePrefix : myPrefix, // Use original prefix if exists
            'local_id': product.invoicePrefix?.isNotEmpty == true ? (product.id) : product.id, // Keep original ID structure
            'sync_id': syncId,
            'name': product.name,
            'bar_code': product.barCode,
            'category': product.category,
            'purchase_price': product.purchasePrice,
            'sale_price': product.salePrice,
            'stock': product.stock,
            'unit': product.unit,
            'reference': product.reference,
            'expiry_date': product.expiryDate?.toIso8601String(),
            'last_modified_by': myPrefix, // Track who modified
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,sync_id');
          uploaded++;
        } catch (e) {
          debugPrint('  Error uploading product ${product.id}: $e');
        }
      }
      
      // Download remote products modified by OTHER users (only new since last sync)
      try {
        var query = _client
            .from('products')
            .select()
            .eq('store_id', storeId)
            .neq('last_modified_by', myPrefix); // Only exclude products WE last modified
        
        // If we have a last sync time, only get newer records
        if (lastSync != null) {
          query = query.gt('updated_at', lastSync.toIso8601String());
        }
        
        final remoteProducts = await query;
        debugPrint('  Remote products to download (delta): ${remoteProducts.length}');
        
        for (final remote in remoteProducts) {
          final remoteSyncId = remote['sync_id']?.toString() ?? '';
          
          // Check if product exists locally
          if (remoteSyncId.isNotEmpty && localSyncIds.contains(remoteSyncId)) {
             // UPDATE existing product
             final existingId = localProducts.firstWhere((p) => p.syncId == remoteSyncId).id;
             await (database.update(database.products)..where((t) => t.id.equals(existingId))).write(
               ProductsCompanion(
                 name: Value(remote['name'] ?? ''),
                 barCode: Value(remote['bar_code']),
                 category: Value(remote['category']),
                 purchasePrice: Value((remote['purchase_price'] as num?)?.toDouble() ?? 0.0),
                 salePrice: Value((remote['sale_price'] as num?)?.toDouble() ?? 0.0),
                 stock: Value((remote['stock'] as num?)?.toDouble() ?? 0.0),
                 unit: Value(remote['unit']),
                 reference: Value(remote['reference']),
                 expiryDate: Value(remote['expiry_date'] != null ? DateTime.parse(remote['expiry_date']) : null),
                 updatedAt: Value(DateTime.now()), // Local update timestamp
               ),
             );
             debugPrint('  Updated local product: ${remote['name']}');
          } else {
             // Fallback: Check if name matches an existing local product (to prevent duplicate)
             int? validLocalIds;
             try {
                final existingByName = localProducts.firstWhere((p) => p.name == remote['name'] && (p.syncId == null || p.syncId!.isEmpty));
                validLocalIds = existingByName.id;
             } catch (_) {}

             if (validLocalIds != null) {
                // Link and Update
                if (remoteSyncId.isNotEmpty) {
                  localSyncIds.add(remoteSyncId);
                }
                
                await (database.update(database.products)..where((t) => t.id.equals(validLocalIds!))).write(
                   ProductsCompanion(
                     name: Value(remote['name'] ?? ''),
                     barCode: Value(remote['bar_code']),
                     category: Value(remote['category']),
                     purchasePrice: Value((remote['purchase_price'] as num?)?.toDouble() ?? 0.0),
                     salePrice: Value((remote['sale_price'] as num?)?.toDouble() ?? 0.0),
                     stock: Value((remote['stock'] as num?)?.toDouble() ?? 0.0),
                     unit: Value(remote['unit']),
                     syncId: Value(remoteSyncId), // Update syncId
                     invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                     updatedAt: Value(DateTime.now()),
                   ),
                );
                debugPrint('  Linked and Updated local product: ${remote['name']}');
             } else {
                // INSERT new product
                if (remoteSyncId.isNotEmpty) {
                  localSyncIds.add(remoteSyncId);
                }
                
                await database.into(database.products).insert(
                  ProductsCompanion(
                    name: Value(remote['name'] ?? ''),
                    barCode: Value(remote['bar_code']),
                    category: Value(remote['category']),
                    purchasePrice: Value((remote['purchase_price'] as num?)?.toDouble() ?? 0.0),
                    salePrice: Value((remote['sale_price'] as num?)?.toDouble() ?? 0.0),
                    stock: Value((remote['stock'] as num?)?.toDouble() ?? 0.0),
                    unit: Value(remote['unit']),
                    reference: Value(remote['reference']),
                    expiryDate: Value(remote['expiry_date'] != null ? DateTime.parse(remote['expiry_date']) : null),
                    syncId: Value(remoteSyncId.isNotEmpty ? remoteSyncId : _uuid.v4()),
                    invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                    updatedAt: Value(DateTime.now()),
                  ),
                );
                downloaded++;
             }
          }
        }
      } catch (e) {
        debugPrint('  Error downloading products: $e');
      }
    } catch (e) {
      debugPrint('  Products sync error: $e');
    }
    
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }
  
  // ============ CLIENTS SYNC (DELTA) ============
  // ============ CLIENTS SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncClients(String storeId, String myPrefix, DateTime? lastSync) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localClients = await clientsDatabase.getAllClients();
      debugPrint('  Total local clients: ${localClients.length}');
      
      // Filter: Only clients modified since last sync
      final clientsToUpload = lastSync == null
          ? localClients
          : localClients.where((c) => c.updatedAt == null || c.updatedAt!.isAfter(lastSync)).toList();
      
      debugPrint('  Clients to upload (delta): ${clientsToUpload.length}');
      
      final localSyncIds = localClients.map((c) => c.syncId ?? '').where((s) => s.isNotEmpty).toSet();
      
      // Upload only changed clients
      for (final client in clientsToUpload) {
        try {
          String syncId = client.syncId ?? '';
          if (syncId.isEmpty) {
            syncId = _uuid.v4();
            // Update local record with syncId
            await (clientsDatabase.update(clientsDatabase.clients)
              ..where((t) => t.id.equals(client.id)))
              .write(ClientsCompanion(syncId: Value(syncId)));
          }
          localSyncIds.add(syncId);

          await _client.from('clients').upsert({
            'store_id': storeId,
            'invoice_prefix': client.invoicePrefix?.isNotEmpty == true ? client.invoicePrefix : myPrefix,
            'local_id': client.id,
            'sync_id': syncId,
            'name': client.name,
            'phone': client.phone,
            'address': client.address,
            'rc': client.rc,
            'nif': client.nif,
            'ai': client.ai,
            'rib': client.rib,
            'is_deleted': client.isDeleted ?? false,
            'last_modified_by': myPrefix,
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,sync_id');
          uploaded++;
        } catch (e) {
          debugPrint('  Error uploading client ${client.id}: $e');
        }
      }
      
      // Download from OTHER users (delta)
      try {
        var query = _client
            .from('clients')
            .select()
            .eq('store_id', storeId)
            .neq('last_modified_by', myPrefix); // Only exclude clients WE last modified
        
        if (lastSync != null) {
          query = query.gt('updated_at', lastSync.toIso8601String());
        }
        
        final remoteClients = await query;
        debugPrint('  Remote clients to download (delta): ${remoteClients.length}');
        
        for (final remote in remoteClients) {
          final remoteSyncId = remote['sync_id']?.toString() ?? '';
          
          if (remoteSyncId.isNotEmpty && localSyncIds.contains(remoteSyncId)) {
             // UPDATE existing client
             final existingId = localClients.firstWhere((c) => c.syncId == remoteSyncId).id;
             await (clientsDatabase.update(clientsDatabase.clients)..where((t) => t.id.equals(existingId))).write(
               ClientsCompanion(
                 name: Value(remote['name'] ?? ''),
                 phone: Value(remote['phone']),
                 address: Value(remote['address']),
                 rc: Value(remote['rc']),
                 nif: Value(remote['nif']),
                 ai: Value(remote['ai']),
                 rib: Value(remote['rib']),
                 isDeleted: Value(remote['is_deleted'] ?? false),
                 updatedAt: Value(DateTime.now()),
               ),
             );
             debugPrint('  Updated local client: ${remote['name']}');
          } else {
             // Fallback: Check if name matches
             int? validLocalClientId;
             try {
                final existingByName = localClients.firstWhere((c) => c.name == remote['name'] && (c.syncId == null || c.syncId!.isEmpty));
                validLocalClientId = existingByName.id;
             } catch (_) {}

             if (validLocalClientId != null) {
                // Link and Update
                if (remoteSyncId.isNotEmpty) {
                  localSyncIds.add(remoteSyncId);
                }
                
                await (clientsDatabase.update(clientsDatabase.clients)..where((t) => t.id.equals(validLocalClientId!))).write(
                   ClientsCompanion(
                     name: Value(remote['name'] ?? ''),
                     phone: Value(remote['phone']),
                     address: Value(remote['address']),
                     rc: Value(remote['rc']),
                     nif: Value(remote['nif']),
                     ai: Value(remote['ai']),
                     rib: Value(remote['rib']),
                     syncId: Value(remoteSyncId), // Link
                     invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                     isDeleted: Value(remote['is_deleted'] ?? false),
                     updatedAt: Value(DateTime.now()),
                   ),
                );
                debugPrint('  Linked and Updated local client: ${remote['name']}');
             } else {
                 // INSERT new client
                 if (remoteSyncId.isNotEmpty) {
                   localSyncIds.add(remoteSyncId);
                 }
                 
                 await clientsDatabase.into(clientsDatabase.clients).insert(
                   ClientsCompanion(
                     name: Value(remote['name'] ?? ''),
                     phone: Value(remote['phone']),
                     address: Value(remote['address']),
                     rc: Value(remote['rc']),
                     nif: Value(remote['nif']),
                     ai: Value(remote['ai']),
                     rib: Value(remote['rib']),
                     syncId: Value(remoteSyncId.isNotEmpty ? remoteSyncId : _uuid.v4()),
                     invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                     isDeleted: Value(remote['is_deleted'] ?? false),
                     updatedAt: Value(DateTime.now()),
                   ),
                 );
                 downloaded++;
             }
          }
        }
      } catch (e) {
        debugPrint('  Error downloading clients: $e');
      }
    } catch (e) {
      debugPrint('  Clients sync error: $e');
    }
    
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }
  
  // ============ SUPPLIERS SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncSuppliers(String storeId, String myPrefix, DateTime? lastSync) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localSuppliers = await suppliersDatabase.getAllSuppliers();
      debugPrint('  Total local suppliers: ${localSuppliers.length}');
      
      final suppliersToUpload = lastSync == null
          ? localSuppliers
          : localSuppliers.where((s) => s.updatedAt == null || s.updatedAt!.isAfter(lastSync)).toList();
      
      debugPrint('  Suppliers to upload (delta): ${suppliersToUpload.length}');
      
      final localSyncIds = localSuppliers.map((s) => s.syncId ?? '').where((s) => s.isNotEmpty).toSet();
      
      for (final supplier in suppliersToUpload) {
        try {
          String syncId = supplier.syncId ?? '';
          if (syncId.isEmpty) {
            syncId = _uuid.v4();
            await (suppliersDatabase.update(suppliersDatabase.suppliers)
              ..where((t) => t.id.equals(supplier.id)))
              .write(SuppliersCompanion(syncId: Value(syncId)));
          }
          localSyncIds.add(syncId);

          await _client.from('suppliers').upsert({
            'store_id': storeId,
            'invoice_prefix': supplier.invoicePrefix?.isNotEmpty == true ? supplier.invoicePrefix : myPrefix,
            'local_id': supplier.id,
            'sync_id': syncId,
            'name': supplier.name,
            'phone': supplier.phone,
            'address': supplier.address,
            'rc': supplier.rc,
            'nif': supplier.nif,
            'ai': supplier.ai,
            'rib': supplier.rib,
            'is_deleted': supplier.isDeleted ?? false,
            'last_modified_by': myPrefix,
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,sync_id');
          uploaded++;
        } catch (e) {
          debugPrint('  Error uploading supplier ${supplier.id}: $e');
        }
      }
      
      try {
        var query = _client
            .from('suppliers')
            .select()
            .eq('store_id', storeId)
            .neq('last_modified_by', myPrefix); // Only exclude suppliers WE last modified
        
        if (lastSync != null) {
          query = query.gt('updated_at', lastSync.toIso8601String());
        }
        
        final remoteSuppliers = await query;
        debugPrint('  Remote suppliers to download (delta): ${remoteSuppliers.length}');
        
        for (final remote in remoteSuppliers) {
          final remoteSyncId = remote['sync_id']?.toString() ?? '';
          
          if (remoteSyncId.isNotEmpty && localSyncIds.contains(remoteSyncId)) {
             // UPDATE Existing Supplier
             final existingId = localSuppliers.firstWhere((s) => s.syncId == remoteSyncId).id;
             await (suppliersDatabase.update(suppliersDatabase.suppliers)..where((t) => t.id.equals(existingId))).write(
                SuppliersCompanion(
                  name: Value(remote['name'] ?? ''),
                  phone: Value(remote['phone']),
                  address: Value(remote['address']),
                  rc: Value(remote['rc']),
                  nif: Value(remote['nif']),
                  ai: Value(remote['ai']),
                  rib: Value(remote['rib']),
                  isDeleted: Value(remote['is_deleted'] ?? false),
                  updatedAt: Value(DateTime.now()),
                ),
             );
             debugPrint('  Updated local supplier: ${remote['name']}');
          } else {
             // Fallback: Check if name matches
             int? validLocalSupplierId;
             try {
                final existingByName = localSuppliers.firstWhere((s) => s.name == remote['name'] && (s.syncId == null || s.syncId!.isEmpty));
                validLocalSupplierId = existingByName.id;
             } catch (_) {}

             if (validLocalSupplierId != null) {
                // Link and Update
                if (remoteSyncId.isNotEmpty) {
                  localSyncIds.add(remoteSyncId);
                }
                
                await (suppliersDatabase.update(suppliersDatabase.suppliers)..where((t) => t.id.equals(validLocalSupplierId!))).write(
                   SuppliersCompanion(
                     name: Value(remote['name'] ?? ''),
                     phone: Value(remote['phone']),
                     address: Value(remote['address']),
                     rc: Value(remote['rc']),
                     nif: Value(remote['nif']),
                     ai: Value(remote['ai']),
                     rib: Value(remote['rib']),
                     syncId: Value(remoteSyncId), // Link
                     invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                     isDeleted: Value(remote['is_deleted'] ?? false),
                     updatedAt: Value(DateTime.now()),
                   ),
                );
                debugPrint('  Linked and Updated local supplier: ${remote['name']}');
             } else {
                 // INSERT New Supplier
                 if (remoteSyncId.isNotEmpty) {
                   localSyncIds.add(remoteSyncId);
                 }
                 
                 await suppliersDatabase.into(suppliersDatabase.suppliers).insert(
                   SuppliersCompanion(
                     name: Value(remote['name'] ?? ''),
                     phone: Value(remote['phone']),
                     address: Value(remote['address']),
                     rc: Value(remote['rc']),
                     nif: Value(remote['nif']),
                     ai: Value(remote['ai']),
                     rib: Value(remote['rib']),
                     syncId: Value(remoteSyncId.isNotEmpty ? remoteSyncId : _uuid.v4()),
                     invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                     isDeleted: Value(remote['is_deleted'] ?? false),
                     updatedAt: Value(DateTime.now()),
                   ),
                 );
                 downloaded++;
             }
          }
        }
      } catch (e) {
        debugPrint('  Error downloading suppliers: $e');
      }
    } catch (e) {
      debugPrint('  Suppliers sync error: $e');
    }
    
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }
  
  // ============ SALES SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncSales(String storeId, String myPrefix, DateTime? lastSync) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localSales = await salesDatabase.getAllSalesForSync();
      debugPrint('  Total local sales: ${localSales.length}');
      
      final salesToUpload = lastSync == null
          ? localSales
          : localSales.where((s) => s.updatedAt == null || s.updatedAt!.isAfter(lastSync)).toList();
      
      debugPrint('  Sales to upload (delta): ${salesToUpload.length}');
      
      final localSaleKeys = localSales.map((s) => '${s.invoicePrefix ?? myPrefix}_${s.originalId ?? s.id}').toSet();
      
      for (final sale in salesToUpload) {
        try {
          // Resolve Client Sync ID
          String? clientSyncId;
          if (sale.clientId != null) {
            final client = await clientsDatabase.getClientById(sale.clientId!);
            clientSyncId = client?.syncId;
          }

          await _client.from('sales').upsert({
            'store_id': storeId,
            'invoice_prefix': sale.invoicePrefix ?? myPrefix,
            'local_id': sale.id,
            'client_id': sale.clientId, // Legacy, kept for reference
            'client_sync_id': clientSyncId, // NEW: For robust linking
            'client_name': sale.clientName,
            'total_amount': sale.totalAmount,
            'paid_amount': sale.paidAmount,
            'remaining_amount': sale.remainingAmount,
            'discount': sale.discount,
            'is_paid': sale.isPaid,
            'status': sale.status,
            'date': sale.date.toIso8601String(),
            'last_modified_by': myPrefix, // Track who made the last modification
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,invoice_prefix,local_id');
          
          // ===== UPLOAD SALE ITEMS =====
          try {
            final saleItems = await salesDatabase.getItemsForSale(sale.id);
            
            // Delete existing items for this sale (to handle updates/deletions)
            await _client.from('sale_items')
                .delete()
                .eq('store_id', storeId)
                .eq('invoice_prefix', sale.invoicePrefix ?? myPrefix)
                .eq('sale_local_id', sale.id);
            
            // Prepare items for Batch Insert (Optimization)
            final List<Map<String, dynamic>> itemsPayload = [];
            
            for (final item in saleItems) {
               // RESOLVE PRODUCT SYNC ID
               String? productSyncId;
               try {
                 final product = await database.getProductById(item.productId);
                 productSyncId = product?.syncId;
               } catch (e) {
                 debugPrint('     Warning: Could not resolve product ${item.productId} for sync_id');
               }

               itemsPayload.add({
                'store_id': storeId,
                'invoice_prefix': sale.invoicePrefix ?? myPrefix,
                'sale_local_id': sale.id,
                'product_id': item.productId,
                'product_sync_id': productSyncId, // NEW: Robust Product Linking
                'product_name': item.productName,
                'price': item.price,
                'purchase_price': item.purchasePrice,
                'quantity': item.quantity,
                'colis': item.colis,
                'total': item.total,
                'updated_at': DateTime.now().toIso8601String(),
              });
            }

            // Perform Batch Insert
            if (itemsPayload.isNotEmpty) {
              await _client.from('sale_items').insert(itemsPayload);
              debugPrint('  Uploaded ${itemsPayload.length} items for sale ${sale.id} (Batch)');
            }
            
          } catch (e) {
            debugPrint('  Error uploading items for sale ${sale.id}: $e');
            debugPrint(e.toString()); // More detail
          }
          
          uploaded++;
        } catch (e) {
          debugPrint('  Error uploading sale ${sale.id}: $e');
        }
      }
      
      try {
        // Download ALL updated sales, then filter out those we modified ourselves
        var query = _client
            .from('sales')
            .select()
            .eq('store_id', storeId)
            .neq('last_modified_by', myPrefix); // Only exclude if WE were the last to modify
        
        if (lastSync != null) {
          query = query.gt('updated_at', lastSync.toIso8601String());
        }
        
        final remoteSales = await query;
        debugPrint('  Remote sales to download (delta): ${remoteSales.length}');
        
        // Pre-fetch all clients to map SyncID -> LocalID
        final allClients = await clientsDatabase.getAllClients();
        final clientSyncMap = <String, int>{};
        for (var c in allClients) {
          if (c.syncId != null) clientSyncMap[c.syncId!] = c.id;
        }

        // Pre-fetch all products to map SyncID -> LocalID
        final allProducts = await database.getAllProducts();
        final productSyncMap = <String, int>{};
        for (var p in allProducts) {
           if (p.syncId != null) productSyncMap[p.syncId!] = p.id;
        }

        for (final remote in remoteSales) {
          final remoteKey = '${remote['invoice_prefix'] ?? ''}_${remote['local_id']}';
          final remotePrefix = remote['invoice_prefix'] ?? '';
          final remoteLocalId = remote['local_id'] as int;
          
          // Resolve Local Client ID
          int? resolvedClientId; // Default null (Comptoir)
          final remoteClientSyncId = remote['client_sync_id']?.toString();
          
          if (remoteClientSyncId != null && clientSyncMap.containsKey(remoteClientSyncId)) {
             resolvedClientId = clientSyncMap[remoteClientSyncId];
          }

          int localSaleId;
          
          if (localSaleKeys.contains(remoteKey)) {
             // UPDATE Existing Sale
             final existingSale = localSales.firstWhere(
               (s) => (s.invoicePrefix ?? myPrefix) == (remote['invoice_prefix'] ?? '') && 
                      (s.originalId == remote['local_id'] || (s.invoicePrefix == remote['invoice_prefix'] && s.id == remote['local_id'])),
               orElse: () => localSales.first
             );
             localSaleId = existingSale.id;
             
             await (salesDatabase.update(salesDatabase.sales)..where((t) => t.id.equals(existingSale.id))).write(
               SalesCompanion(
                 clientId: Value(resolvedClientId), // Use Resolved ID
                 clientName: Value(remote['client_name'] ?? ''),
                 totalAmount: Value((remote['total_amount'] as num?)?.toDouble() ?? 0.0),
                 paidAmount: Value((remote['paid_amount'] as num?)?.toDouble() ?? 0.0),
                 remainingAmount: Value((remote['remaining_amount'] as num?)?.toDouble() ?? 0.0),
                 discount: Value((remote['discount'] as num?)?.toDouble() ?? 0.0),
                 isPaid: Value(remote['is_paid'] ?? false),
                 status: Value(remote['status'] ?? 'Final'),
                 date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                 invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                 originalId: Value(remote['local_id'] as int?),
                 updatedAt: Value(DateTime.now()),
               ),
             );
             debugPrint('  Updated local sale: $remoteKey (Client resolved: $resolvedClientId)');
          } else {
             // INSERT New Sale
             localSaleKeys.add(remoteKey);
             localSaleId = await salesDatabase.into(salesDatabase.sales).insert(
               SalesCompanion(
                 clientId: Value(resolvedClientId), // Use Resolved ID
                 clientName: Value(remote['client_name'] ?? ''),
                 totalAmount: Value((remote['total_amount'] as num?)?.toDouble() ?? 0.0),
                 paidAmount: Value((remote['paid_amount'] as num?)?.toDouble() ?? 0.0),
                 remainingAmount: Value((remote['remaining_amount'] as num?)?.toDouble() ?? 0.0),
                 discount: Value((remote['discount'] as num?)?.toDouble() ?? 0.0),
                 isPaid: Value(remote['is_paid'] ?? false),
                 status: Value(remote['status'] ?? 'Final'),
                 date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                 invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                 originalId: Value(remote['local_id'] as int?),
                 updatedAt: Value(DateTime.now()),
               ),
             );
             downloaded++;
          }
          
          // ===== DOWNLOAD SALE ITEMS =====
          try {
            final remoteItems = await _client.from('sale_items')
                .select()
                .eq('store_id', storeId)
                .eq('invoice_prefix', remotePrefix)
                .eq('sale_local_id', remoteLocalId);
            
            if (remoteItems.isNotEmpty) {
              // Delete existing local items for this sale
              await (salesDatabase.delete(salesDatabase.saleItems)
                  ..where((t) => t.saleId.equals(localSaleId))).go();
              
              // Insert downloaded items
              for (final item in remoteItems) {
                // Resolve Product Local ID using Sync ID
                final productSyncId = item['product_sync_id']?.toString();
                int resolvedProductId = item['product_id'] as int; // Default to raw ID (fallback)

                if (productSyncId != null && productSyncMap.containsKey(productSyncId)) {
                   resolvedProductId = productSyncMap[productSyncId]!;
                }

                await salesDatabase.into(salesDatabase.saleItems).insert(
                  SaleItemsCompanion(
                    saleId: Value(localSaleId),
                    productId: Value(resolvedProductId), // Use Resolved ID
                    productName: Value(item['product_name'] ?? ''),
                    price: Value((item['price'] as num?)?.toDouble() ?? 0.0),
                    purchasePrice: Value((item['purchase_price'] as num?)?.toDouble() ?? 0.0),
                    quantity: Value((item['quantity'] as num?)?.toDouble() ?? 0.0),
                    colis: Value((item['colis'] as num?)?.toDouble() ?? 0.0),
                    total: Value((item['total'] as num?)?.toDouble() ?? 0.0),
                  ),
                );
              }
              debugPrint('  Downloaded ${remoteItems.length} items for sale $remoteKey');
            }
          } catch (e) {
            debugPrint('  Error downloading items for sale $remoteKey: $e');
          }
        }
      } catch (e) {
        debugPrint('  Error downloading sales: $e');
      }
    } catch (e) {
      debugPrint('  Sales sync error: $e');
    }
    
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }
  
  // ============ PURCHASES SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncPurchases(String storeId, String myPrefix, DateTime? lastSync) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localPurchases = await purchasesDatabase.getAllPurchasesForSync();
      debugPrint('  Total local purchases: ${localPurchases.length}');
      
      final purchasesToUpload = lastSync == null
          ? localPurchases
          : localPurchases.where((p) => p.updatedAt == null || p.updatedAt!.isAfter(lastSync)).toList();
      
      debugPrint('  Purchases to upload (delta): ${purchasesToUpload.length}');
      
      final localPurchaseKeys = localPurchases.map((p) => '${p.invoicePrefix ?? myPrefix}_${p.originalId ?? p.id}').toSet();
      
      for (final purchase in purchasesToUpload) {
        try {
          // Resolve Supplier Sync ID
          String? supplierSyncId;
          if (purchase.supplierId != null) {
             final supplier = await suppliersDatabase.getSupplierById(purchase.supplierId!);
             supplierSyncId = supplier?.syncId;
          }

          await _client.from('purchases').upsert({
            'store_id': storeId,
            'invoice_prefix': purchase.invoicePrefix ?? myPrefix,
            'local_id': purchase.id,
            'supplier_id': purchase.supplierId,
            'supplier_sync_id': supplierSyncId, // NEW
            'supplier_name': purchase.supplierName,
            'total_amount': purchase.totalAmount,
            'paid_amount': purchase.paidAmount,
            'remaining_amount': purchase.remainingAmount,
            'discount': purchase.discount,
            'is_paid': purchase.isPaid,
            'status': purchase.status,
            'date': purchase.date.toIso8601String(),
            'last_modified_by': myPrefix, // Track who made the last modification
            'updated_at': DateTime.now().toIso8601String(),
          }, onConflict: 'store_id,invoice_prefix,local_id');
          
          // ===== UPLOAD PURCHASE ITEMS =====
          try {
            final purchaseItems = await purchasesDatabase.getItemsForPurchase(purchase.id);
            
            // Delete existing items for this purchase (to handle updates/deletions)
            await _client.from('purchase_items')
                .delete()
                .eq('store_id', storeId)
                .eq('invoice_prefix', purchase.invoicePrefix ?? myPrefix)
                .eq('purchase_local_id', purchase.id);
            
            // Prepare items for Batch Insert (Optimization)
            final List<Map<String, dynamic>> itemsPayload = [];
            
            for (final item in purchaseItems) {
               // RESOLVE PRODUCT SYNC ID
               String? productSyncId;
               try {
                 final product = await database.getProductById(item.productId);
                 productSyncId = product?.syncId;
               } catch (e) {
                 debugPrint('     Warning: Could not resolve product ${item.productId} for sync_id');
               }

               itemsPayload.add({
                'store_id': storeId,
                'invoice_prefix': purchase.invoicePrefix ?? myPrefix,
                'purchase_local_id': purchase.id,
                'product_id': item.productId,
                'product_sync_id': productSyncId, // NEW: Robust Product Linking
                'product_name': item.productName,
                'price': item.price,
                'quantity': item.quantity,
                'colis': item.colis,
                'total': item.total,
                'updated_at': DateTime.now().toIso8601String(),
              });
            }

            // Perform Batch Insert
            if (itemsPayload.isNotEmpty) {
              await _client.from('purchase_items').insert(itemsPayload);
              debugPrint('  Uploaded ${itemsPayload.length} items for purchase ${purchase.id} (Batch)');
            }

          } catch (e) {
            debugPrint('  Error uploading items for purchase ${purchase.id}: $e');
            debugPrint(e.toString());
          }
          
          uploaded++;
        } catch (e) {
          debugPrint('  Error uploading purchase ${purchase.id}: $e');
        }
      }
      
      try {
        // Download ALL updated purchases, then filter out those we modified ourselves
        var query = _client
            .from('purchases')
            .select()
            .eq('store_id', storeId)
            .neq('last_modified_by', myPrefix); // Only exclude if WE were the last to modify
        
        if (lastSync != null) {
          query = query.gt('updated_at', lastSync.toIso8601String());
        }
        
        final remotePurchases = await query;
        debugPrint('  Remote purchases to download (delta): ${remotePurchases.length}');
        
        // Pre-fetch suppliers for resolution
        final allSuppliers = await suppliersDatabase.getAllSuppliers();
        final supplierSyncMap = <String, int>{};
        for (var s in allSuppliers) {
           if (s.syncId != null) supplierSyncMap[s.syncId!] = s.id;
        }

        // Pre-fetch all products to map SyncID -> LocalID
        final allProducts = await database.getAllProducts();
        final productSyncMap = <String, int>{};
        for (var p in allProducts) {
           if (p.syncId != null) productSyncMap[p.syncId!] = p.id;
        }


        for (final remote in remotePurchases) {
          final remoteKey = '${remote['invoice_prefix'] ?? ''}_${remote['local_id']}';
          final remotePrefix = remote['invoice_prefix'] ?? '';
          final remoteLocalId = remote['local_id'] as int;
          
          // Resolve Local Supplier ID
          int? resolvedSupplierId;
          final remoteSupplierSyncId = remote['supplier_sync_id']?.toString();
          
          if (remoteSupplierSyncId != null && supplierSyncMap.containsKey(remoteSupplierSyncId)) {
             resolvedSupplierId = supplierSyncMap[remoteSupplierSyncId];
          }

          int localPurchaseId;

          if (localPurchaseKeys.contains(remoteKey)) {
             // UPDATE Existing Purchase
             final existingPurchase = localPurchases.firstWhere(
               (p) => (p.invoicePrefix ?? myPrefix) == (remote['invoice_prefix'] ?? '') && 
                      (p.originalId == remote['local_id'] || (p.invoicePrefix == remote['invoice_prefix'] && p.id == remote['local_id'])),
               orElse: () => localPurchases.first
             );
             localPurchaseId = existingPurchase.id;
             
             await (purchasesDatabase.update(purchasesDatabase.purchases)..where((t) => t.id.equals(existingPurchase.id))).write(
               PurchasesCompanion(
                 supplierId: Value(resolvedSupplierId), // Use Resolved ID
                 supplierName: Value(remote['supplier_name'] ?? ''),
                 totalAmount: Value((remote['total_amount'] as num?)?.toDouble() ?? 0.0),
                 paidAmount: Value((remote['paid_amount'] as num?)?.toDouble() ?? 0.0),
                 remainingAmount: Value((remote['remaining_amount'] as num?)?.toDouble() ?? 0.0),
                 discount: Value((remote['discount'] as num?)?.toDouble() ?? 0.0),
                 isPaid: Value(remote['is_paid'] ?? false),
                 status: Value(remote['status'] ?? 'Final'),
                 date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                 invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                 originalId: Value(remote['local_id'] as int?),
                 updatedAt: Value(DateTime.now()),
               ),
             );
             debugPrint('  Updated local purchase: $remoteKey (Supplier resolved: $resolvedSupplierId)');
          } else {
             // INSERT New Purchase
             localPurchaseKeys.add(remoteKey);
             localPurchaseId = await purchasesDatabase.into(purchasesDatabase.purchases).insert(
               PurchasesCompanion(
                 supplierId: Value(resolvedSupplierId), // Use Resolved ID
                 supplierName: Value(remote['supplier_name'] ?? ''),
                 totalAmount: Value((remote['total_amount'] as num?)?.toDouble() ?? 0.0),
                 paidAmount: Value((remote['paid_amount'] as num?)?.toDouble() ?? 0.0),
                 remainingAmount: Value((remote['remaining_amount'] as num?)?.toDouble() ?? 0.0),
                 discount: Value((remote['discount'] as num?)?.toDouble() ?? 0.0),
                 isPaid: Value(remote['is_paid'] ?? false),
                 status: Value(remote['status'] ?? 'Final'),
                 date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                 invoicePrefix: Value(remote['invoice_prefix'] ?? ''),
                 originalId: Value(remote['local_id'] as int?), // Preserve original invoice number
                 updatedAt: Value(DateTime.now()),
               ),
             );
             downloaded++;
          }
          
          // ===== DOWNLOAD PURCHASE ITEMS =====
          try {
            final remoteItems = await _client.from('purchase_items')
                .select()
                .eq('store_id', storeId)
                .eq('invoice_prefix', remotePrefix)
                .eq('purchase_local_id', remoteLocalId);
            
            if (remoteItems.isNotEmpty) {
              // Delete existing local items for this purchase
              await (purchasesDatabase.delete(purchasesDatabase.purchaseItems)
                  ..where((t) => t.purchaseId.equals(localPurchaseId))).go();
              
              // Insert downloaded items
              for (final item in remoteItems) {
                // Resolve Product Local ID using Sync ID
                final productSyncId = item['product_sync_id']?.toString();
                int resolvedProductId = item['product_id'] as int; // Default to raw ID (fallback)

                if (productSyncId != null && productSyncMap.containsKey(productSyncId)) {
                   resolvedProductId = productSyncMap[productSyncId]!;
                }

                await purchasesDatabase.into(purchasesDatabase.purchaseItems).insert(
                  PurchaseItemsCompanion(
                    purchaseId: Value(localPurchaseId),
                    productId: Value(resolvedProductId), // Use Resolved ID
                    productName: Value(item['product_name'] ?? ''),
                    price: Value((item['price'] as num?)?.toDouble() ?? 0.0),
                    quantity: Value((item['quantity'] as num?)?.toDouble() ?? 0.0),
                    colis: Value((item['colis'] as num?)?.toDouble() ?? 0.0),
                    total: Value((item['total'] as num?)?.toDouble() ?? 0.0),
                  ),
                );
              }
              debugPrint('  Downloaded ${remoteItems.length} items for purchase $remoteKey');
            }
          } catch (e) {
            debugPrint('  Error downloading items for purchase $remoteKey: $e');
          }
        }
      } catch (e) {
        debugPrint('  Error downloading purchases: $e');
      }
    } catch (e) {
      debugPrint('  Purchases sync error: $e');
    }
    
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }

  // ============ CLIENT PAYMENTS SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncClientPayments(String storeId, String myPrefix, DateTime? lastSync, List<String> errors) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localPayments = await clientPaymentsDatabase.getAllPayments();
      // Filter delta
      final paymentsToUpload = lastSync == null 
          ? localPayments 
          : localPayments.where((p) => p.updatedAt == null || p.updatedAt!.isAfter(lastSync)).toList();
          
      final localSyncIds = localPayments.map((p) => p.syncId ?? '').where((s) => s.isNotEmpty).toSet();

      for (final payment in paymentsToUpload) {
         try {
           String syncId = payment.syncId ?? '';
           if (syncId.isEmpty) {
             syncId = _uuid.v4();
             await (clientPaymentsDatabase.update(clientPaymentsDatabase.clientPayments)
               ..where((t) => t.id.equals(payment.id)))
               .write(ClientPaymentsCompanion(syncId: Value(syncId)));
           }
           localSyncIds.add(syncId);
           
           // Resolve Client Sync ID
           String? clientSyncId;
           if (payment.clientId != null) {
              final client = await clientsDatabase.getClientById(payment.clientId!);
              clientSyncId = client?.syncId;
           }
           
           await _client.from('client_payments').upsert({
             'store_id': storeId,
             'invoice_prefix': payment.invoicePrefix ?? myPrefix,
             'local_id': payment.id,
             'sync_id': syncId,
             'client_id': payment.clientId,
             'client_sync_id': clientSyncId, // NEW
             'client_name': payment.clientName,
             'amount': payment.amount,
             'type': payment.type.index,
             'status': payment.status.index,
             'date': payment.date.toIso8601String(),
             'updated_at': DateTime.now().toIso8601String(),
           }, onConflict: 'store_id,invoice_prefix,local_id');
           uploaded++;
         } catch (e) {
           final msg = 'Error uploading client payment ${payment.id}: $e';
           debugPrint(msg);
           errors.add(msg);
         }
      }

      // Download
      var query = _client.from('client_payments').select().eq('store_id', storeId).neq('invoice_prefix', myPrefix);
      if (lastSync != null) {
        query = query.gt('updated_at', lastSync.toIso8601String());
      }
      final remotePayments = await query;
      
      // Pre-fetch clients for resolution
      final allClients = await clientsDatabase.getAllClients();
      final clientSyncMap = <String, int>{};
      for (var c in allClients) {
        if (c.syncId != null) clientSyncMap[c.syncId!] = c.id;
      }

      for (final remote in remotePayments) {
        final remoteSyncId = remote['sync_id']?.toString() ?? '';
        final remotePrefix = remote['invoice_prefix'] ?? '';
        final remoteLocalId = remote['local_id'];
        
        // Resolve Local Client ID
        int? resolvedClientId;
        final remoteClientSyncId = remote['client_sync_id']?.toString();
        if (remoteClientSyncId != null && clientSyncMap.containsKey(remoteClientSyncId)) {
           resolvedClientId = clientSyncMap[remoteClientSyncId];
        }

        if (resolvedClientId != null) {
          if (remoteSyncId.isNotEmpty && localSyncIds.contains(remoteSyncId)) {
             // UPDATE Existing
             final existingId = localPayments.firstWhere((p) => p.syncId == remoteSyncId).id;
             await (clientPaymentsDatabase.update(clientPaymentsDatabase.clientPayments)..where((t) => t.id.equals(existingId))).write(
               ClientPaymentsCompanion(
                  clientId: Value(resolvedClientId!),
                  clientName: Value(remote['client_name'] ?? ''),
                  amount: Value((remote['amount'] as num).toDouble()),
                  type: Value(client_db.PaymentType.values[remote['type'] ?? 0]), 
                  status: Value(client_db.PaymentStatus.values[remote['status'] ?? 0]),
                  updatedAt: Value(DateTime.now())
               )
             );
          } else {
             // INSERT New
             if (remoteSyncId.isNotEmpty) {
               localSyncIds.add(remoteSyncId);
             }
             await clientPaymentsDatabase.into(clientPaymentsDatabase.clientPayments).insert(
                ClientPaymentsCompanion(
                   clientId: Value(resolvedClientId!), // Use Resolved ID
                   clientName: Value(remote['client_name'] ?? ''),
                   amount: Value((remote['amount'] as num).toDouble()),
                   referenceCode: Value(clientPaymentsDatabase.generateReferenceCode()), // Generate ref code locally
                   type: Value(client_db.PaymentType.values[remote['type'] ?? 0]), 
                   status: Value(client_db.PaymentStatus.values[remote['status'] ?? 0]),
                   date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                   invoicePrefix: Value(remotePrefix),
                   syncId: Value(remoteSyncId.isNotEmpty ? remoteSyncId : _uuid.v4()),
                   originalId: Value(remoteLocalId), // Preserve ID
                   updatedAt: Value(DateTime.now())
                )
             );
             downloaded++;
          }
        }
      }
    } catch(e) {
      debugPrint('Client payments sync error: $e');
    }
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }

  // ============ SUPPLIER PAYMENTS SYNC (DELTA) ============
  static Future<_TableSyncResult> _syncSupplierPayments(String storeId, String myPrefix, DateTime? lastSync, List<String> errors) async {
    int uploaded = 0;
    int downloaded = 0;
    
    try {
      final localPayments = await supplierPaymentsDatabase.getAllPayments();
       final paymentsToUpload = lastSync == null 
          ? localPayments 
          : localPayments.where((p) => p.updatedAt == null || p.updatedAt!.isAfter(lastSync)).toList();
          
      final localSyncIds = localPayments.map((p) => p.syncId ?? '').where((s) => s.isNotEmpty).toSet();

      for (final payment in paymentsToUpload) {
         try {
           String syncId = payment.syncId ?? '';
           if (syncId.isEmpty) {
             syncId = _uuid.v4();
             await (supplierPaymentsDatabase.update(supplierPaymentsDatabase.supplierPayments)
               ..where((t) => t.id.equals(payment.id)))
               .write(SupplierPaymentsCompanion(syncId: Value(syncId)));
           }
           localSyncIds.add(syncId);
           
           // Resolve Supplier Sync ID
           String? supplierSyncId;
           if (payment.supplierId != null) {
              final supplier = await suppliersDatabase.getSupplierById(payment.supplierId!);
              supplierSyncId = supplier?.syncId;
           }
           
           await _client.from('supplier_payments').upsert({
             'store_id': storeId,
             'invoice_prefix': payment.invoicePrefix ?? myPrefix,
             'local_id': payment.id,
             'sync_id': syncId,
             'supplier_id': payment.supplierId,
             'supplier_sync_id': supplierSyncId, // Include sync ID for matching
             'supplier_name': payment.supplierName,
             'amount': payment.amount,
             'type': payment.type.index,
             'status': payment.status.index,
             'date': payment.date.toIso8601String(),
             'updated_at': DateTime.now().toIso8601String(),
           }, onConflict: 'store_id,invoice_prefix,local_id');
           uploaded++;
         } catch (e) {
           final msg = 'Error uploading supplier payment ${payment.id}: $e';
           debugPrint(msg);
           errors.add(msg);
         }
      }

      var query = _client.from('supplier_payments').select().eq('store_id', storeId).neq('invoice_prefix', myPrefix);
      if (lastSync != null) {
        query = query.gt('updated_at', lastSync.toIso8601String());
      }
      final remotePayments = await query;
      
      // Pre-fetch suppliers for resolution
      final allSuppliers = await suppliersDatabase.getAllSuppliers();
      final supplierSyncMap = <String, int>{};
      for (var s in allSuppliers) {
        if (s.syncId != null) supplierSyncMap[s.syncId!] = s.id;
      }

      for (final remote in remotePayments) {
        final remoteSyncId = remote['sync_id']?.toString() ?? '';
        final remotePrefix = remote['invoice_prefix'] ?? '';
        final remoteLocalId = remote['local_id'];
        
        // Resolve Local Supplier ID
        int? resolvedSupplierId;
        final remoteSupplierSyncId = remote['supplier_sync_id']?.toString();
        
        if (remoteSupplierSyncId != null && supplierSyncMap.containsKey(remoteSupplierSyncId)) {
           resolvedSupplierId = supplierSyncMap[remoteSupplierSyncId];
        } else {
           // Fallback: Resolve by Name
           final remoteName = remote['supplier_name']?.toString();
           if (remoteName != null) {
             try {
                resolvedSupplierId = allSuppliers.firstWhere((s) => s.name == remoteName).id;
             } catch (_) {}
           }
        }

        if (resolvedSupplierId != null) {
          if (remoteSyncId.isNotEmpty && localSyncIds.contains(remoteSyncId)) {
             // UPDATE Existing
             try {
               final existingId = localPayments.firstWhere((p) => p.syncId == remoteSyncId).id;
               await (supplierPaymentsDatabase.update(supplierPaymentsDatabase.supplierPayments)..where((t) => t.id.equals(existingId))).write(
                 SupplierPaymentsCompanion(
                    supplierId: Value(resolvedSupplierId!),
                    supplierName: Value(remote['supplier_name'] ?? ''),
                    amount: Value((remote['amount'] as num).toDouble()),
                    type: Value(supplier_db.PaymentType.values[remote['type'] ?? 0]),
                    status: Value(supplier_db.PaymentStatus.values[remote['status'] ?? 0]),
                    updatedAt: Value(DateTime.now())
                 )
               );
             } catch (_) {}
          } else {
             // INSERT New
             if (remoteSyncId.isNotEmpty) {
               localSyncIds.add(remoteSyncId);
             }
             await supplierPaymentsDatabase.into(supplierPaymentsDatabase.supplierPayments).insert(
                SupplierPaymentsCompanion(
                   supplierId: Value(resolvedSupplierId!), // Use Resolved ID
                   supplierName: Value(remote['supplier_name'] ?? ''),
                   amount: Value((remote['amount'] as num).toDouble()),
                   referenceCode: Value(supplierPaymentsDatabase.generateReferenceCode()),
                   type: Value(supplier_db.PaymentType.values[remote['type'] ?? 0]),
                   status: Value(supplier_db.PaymentStatus.values[remote['status'] ?? 0]),
                   date: Value(DateTime.tryParse(remote['date'] ?? '') ?? DateTime.now()),
                   invoicePrefix: Value(remotePrefix),
                   syncId: Value(remoteSyncId.isNotEmpty ? remoteSyncId : _uuid.v4()),
                   originalId: Value(remoteLocalId), // Preserve ID
                   updatedAt: Value(DateTime.now())
                )
             );
             downloaded++;
          }
        }
      }
    } catch(e) {
       debugPrint('Supplier payments sync error: $e');
    }
    return _TableSyncResult(uploaded: uploaded, downloaded: downloaded);
  }
}

/// Result of a sync operation
class SyncResult {
  final bool success;
  final String message;
  final int uploaded;
  final int downloaded;
  final int deleted;
  final List<String> errors;
  
  SyncResult({
    required this.success,
    required this.message,
    this.uploaded = 0,
    this.downloaded = 0,
    this.deleted = 0,
    this.errors = const [],
  });
}

class _TableSyncResult {
  final int uploaded;
  final int downloaded;
  
  _TableSyncResult({this.uploaded = 0, this.downloaded = 0});
}
