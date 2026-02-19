import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

part 'clients_database.g.dart';

late ClientsDatabase clientsDatabase;

class Clients extends Table {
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

@DriftDatabase(tables: [Clients])
class ClientsDatabase extends _$ClientsDatabase {
  ClientsDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 4; // Bump for SyncId

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await customStatement('CREATE INDEX IF NOT EXISTS idx_clients_name_id ON clients (name, id);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_clients_phone ON clients (phone);');
      await customStatement('CREATE INDEX IF NOT EXISTS idx_clients_nif ON clients (nif);');
    },
    onUpgrade: (Migrator m, int from, int to) async {
      if (from < 2) {
        await m.addColumn(clients, clients.synchro);
        await m.addColumn(clients, clients.isDeleted);
      }
      if (from < 3) {
        // Version 3: Add sync columns
        try { await m.addColumn(clients, clients.invoicePrefix); } catch (_) {}
        try { await m.addColumn(clients, clients.updatedAt); } catch (_) {}
      }
      if (from < 4) {
        // Version 4: Add syncId for unique client identification
        try { await m.addColumn(clients, clients.syncId); } catch (_) {}
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  // Get all clients (for sync)
  Future<List<Client>> getAllClients() => select(clients).get();

  Future<bool> updateClient(Client client) {
    return update(clients).replace(client);
  }

  Future<int> createClient(ClientsCompanion client) {
    return into(clients).insert(client);
  }
  
  Future<Client?> getClientById(int id) {
    return (select(clients)..where((t) => t.id.equals(id))).getSingleOrNull();
  }

  // Full fetch
  Future<List<Client>> getClientsCursor(int pageSize, {String? lastClientName, int? lastClientId, String searchQuery = ''}) {
    return (select(clients)
      ..where((t) {
        final query = searchQuery.toLowerCase();
        final searchFilter = (t.name.lower().contains(query) | 
                             t.phone.contains(query) |
                             t.nif.contains(query)) &
                             t.isDeleted.equals(false);
         
        if (lastClientName != null && lastClientId != null) {
           return searchFilter & (t.name.isBiggerThanValue(lastClientName) | 
                                 (t.name.equals(lastClientName) & t.id.isBiggerThanValue(lastClientId)));
        }
        return searchFilter;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.name), (t) => OrderingTerm(expression: t.id)])
      ..limit(pageSize)
    ).get();
  }

  // Optimized fetch for List View (Name, Phone, Debt only)
  Future<List<TypedResult>> getClientsSummaryCursor(int pageSize, {String? lastClientName, int? lastClientId, String searchQuery = ''}) {
    final queryStr = searchQuery.toLowerCase();
    
    final query = selectOnly(clients)
      ..addColumns([clients.id, clients.name, clients.phone, clients.debt]);

    // Build Where Clause
    Expression<bool> predicate = clients.isDeleted.equals(false);
    if (searchQuery.isNotEmpty) {
      predicate = predicate & (clients.name.lower().contains(queryStr) | 
                  clients.phone.contains(queryStr) |
                  clients.nif.contains(queryStr));
    }
    
    // Pagination
    if (lastClientName != null && lastClientId != null) {
      final pagination = clients.name.isBiggerThanValue(lastClientName) | 
                         (clients.name.equals(lastClientName) & clients.id.isBiggerThanValue(lastClientId));
      predicate = predicate & pagination;
    }

    query.where(predicate);
    
    query.orderBy([
      OrderingTerm(expression: clients.name),
      OrderingTerm(expression: clients.id)
    ]);
    
    query.limit(pageSize);

    return query.get();
  }

  Future<int> getClientsCount({String searchQuery = ''}) async {
    final countExp = clients.id.count();
    final query = selectOnly(clients)..addColumns([countExp]);
    
    Expression<bool> predicate = clients.isDeleted.equals(false);
    if (searchQuery.isNotEmpty) {
      predicate = predicate & (clients.name.lower().contains(searchQuery.toLowerCase()) | 
                  clients.phone.contains(searchQuery) |
                  clients.nif.contains(searchQuery));
    }
    query.where(predicate);

    final result = await query.map((row) => row.read(countExp)).getSingle();
    return result ?? 0;
  }

  // Delete client (for sync)
  Future<int> deleteClient(int id) {
    return (delete(clients)..where((t) => t.id.equals(id))).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'customers.db'));
    return NativeDatabase(file);
  });
}
