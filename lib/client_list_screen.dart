import 'dart:async';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'client_screen.dart';
import 'database/clients_database.dart';
import 'database/clients_database.dart';
import 'database/client_payments_database.dart'; // Import Client Payments DB
import 'database/sales_database.dart' as sales_db; // Import Sales DB
import 'database/sales_database.dart' as drift; // For ClientStats type access
import 'utils/sale_session_cache.dart';

class ClientListScreen extends StatefulWidget {
  final bool isSelectionMode;
  final bool selectionMode;  // New parameter for payment entry
  final bool isArabic;
  
  const ClientListScreen({super.key, this.isSelectionMode = false, this.selectionMode = false, this.isArabic = false});

  @override
  State<ClientListScreen> createState() => _ClientListScreenState();
}

class _ClientListScreenState extends State<ClientListScreen> {
  // Pagination State
  final int _pageSize = 20;
  List<drift.TypedResult> _clients = [];
  
  // Cursor history for back navigation
  final List<Map<String, dynamic>> _paginationHistory = [];
  String? _currentLastClientName;
  int? _currentLastClientId;
  
  bool _isLoading = false;
  int _totalClients = 0;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  
  // Page Counter for UI display
  int _currentPage = 1;
  int get _totalPages => _pageSize > 0 ? (_totalClients / _pageSize).ceil() : 0;

  @override
  void initState() {
    super.initState();
    _loadClients();
    _loadCount();
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() {
          _searchQuery = query;
          _resetPagination();
        });
        _loadCount(); // Fetch count only on search change
      }
    });
  }

  void _resetPagination() {
    _currentLastClientName = null;
    _currentLastClientId = null;
    _paginationHistory.clear();
    _currentPage = 1;
    
    // Clear Cache on Reset (Search or Edit)
    if (widget.isSelectionMode || widget.selectionMode) {
      SaleSessionCache.clients = null;
      SaleSessionCache.clientsCount = null;
      SaleSessionCache.clientsLoaded = false;
    }

    _loadClients();
  }
  
  Future<void> _loadCount() async {
    // Smart Use of Cached Count
    if ((widget.isSelectionMode || widget.selectionMode) && _searchQuery.isEmpty && SaleSessionCache.clientsCount != null) {
       if (mounted) setState(() => _totalClients = SaleSessionCache.clientsCount!);
       return;
    }

    try {
      final count = await clientsDatabase.getClientsCount(searchQuery: _searchQuery);
      if (mounted) {
        setState(() => _totalClients = count);
        // Cache it
        if (widget.isSelectionMode && _searchQuery.isEmpty) {
           SaleSessionCache.clientsCount = count;
        }
      }
    } catch (e) {
      debugPrint("Error loading count: $e");
    }
  }

  Future<void> _loadClients() async {
    setState(() => _isLoading = true);
    
    try {
      // 1. Get Clients (Lightweight)
      final results = await clientsDatabase.getClientsSummaryCursor(
        _pageSize,
        lastClientName: _currentLastClientName,
        lastClientId: _currentLastClientId,
        searchQuery: _searchQuery,
      );
      
      // 2. Extract IDs for Batch Stats Fetch
      final clientIds = results.map((r) => r.read(clientsDatabase.clients.id)).whereType<int>().toList();
      
      // 3. Fetch Stats from Sales DB (Batch)
      Map<int, drift.ClientStats> statsMap = {};
      Map<int, double> paymentsMap = {}; // Cache for independent payments

      if (clientIds.isNotEmpty) {
         try {
             // A. Get Sales Stats (Debt from Invoices)
             statsMap = await sales_db.salesDatabase.getBatchClientStats(clientIds);
             
             // B. Get Payments from ClientPayments DB (Independent Payments)
             paymentsMap = await clientPaymentsDatabase.getBatchClientPayments(clientIds);
             
         } catch (e) {
            debugPrint("Error fetching stats/payments: $e");
         }
      }

      // 4. Update State
      if (mounted) {
        setState(() {
          _clients = results;
          _clientStatsCache = statsMap;
          _clientPaymentsCache = paymentsMap; // Update Payments Cache
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading clients: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // State variable for stats
  Map<int, drift.ClientStats> _clientStatsCache = {};
  Map<int, double> _clientPaymentsCache = {}; // Cache for ClientPayments


  void _nextPage() {
    if (_clients.length < _pageSize) return; // No more data
    
    // Save current cursor to history
    final lastItem = _clients.last;
    final name = lastItem.read(clientsDatabase.clients.name);
    final id = lastItem.read(clientsDatabase.clients.id);
    
    if (name != null && id != null) {
      _paginationHistory.add({
        'lastClientName': _currentLastClientName,
        'lastClientId': _currentLastClientId,
      });
      
      setState(() {
        _currentLastClientName = name;
        _currentLastClientId = id;
        _currentPage++;
      });
      _loadClients();
    }
  }

  void _prevPage() {
    if (_paginationHistory.isEmpty) return;
    
    final lastState = _paginationHistory.removeLast();
    setState(() {
      _currentLastClientName = lastState['lastClientName'];
      _currentLastClientId = lastState['lastClientId'];
      _currentPage--;
    });
    _loadClients();
  }

  Future<void> _navigateToAddOrEdit({int? clientId}) async {
    // Navigate and refresh on return
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => ClientScreen(clientId: clientId, isArabic: widget.isArabic)),
    );
    // Refresh list from START
    _resetPagination();
    _loadCount();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Column(
          children: [
            // Header Area
            Container(
              padding: const EdgeInsets.all(16.0),
              color: Colors.white,
              child: Directionality(
                textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   // Header Row
                  Row(
                    children: [
                      IconButton(
                        icon: Icon(widget.isArabic ? Icons.arrow_forward : Icons.arrow_back, color: Colors.grey),
                        onPressed: () => Navigator.pop(context),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        widget.isArabic ? "قائمة العملاء" : "Liste des clients",
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Search Bar and Add Button
                  Row(
                    children: [
                      // Search Field
                      Expanded(
                        child: Container(
                          height: 45,
                          decoration: BoxDecoration(
                            color: Colors.grey[200],
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                            decoration: InputDecoration(
                              hintText: widget.isArabic ? "بحث..." : "Rechercher...",
                              prefixIcon: const Icon(Icons.search, color: Colors.grey),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Add Button (Green +)
                      Container(
                        width: 45,
                        height: 45,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.add, color: Colors.white),
                          onPressed: _navigateToAddOrEdit,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              ),
            ),
            
            // List Content
            Expanded(
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator())
                : _clients.isEmpty 
                  ? Center(child: Text(widget.isArabic ? "لا يوجد عملاء" : "Aucun client trouvé"))
                  : Directionality(
                      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                      child: ListView.builder(
                      itemCount: _clients.length,
                      padding: const EdgeInsets.all(10),
                      itemBuilder: (context, index) {
                         final row = _clients[index];
                         final name = row.read(clientsDatabase.clients.name) ?? (widget.isArabic ? "مجهول" : "Inconnu");
                         final phone = row.read(clientsDatabase.clients.phone) ?? "-";
                         
                         final id = row.read(clientsDatabase.clients.id);
                         
                         // Fetch Dynamic Debt
                         // 1. Debt from Sales (Sum of Remaining Amount on Invoices)
                         final stats = id != null ? _clientStatsCache[id] : null;
                         final debtFromSales = stats?.totalDebt ?? 0.0;
                         
                         // 2. Total Paid via Client Payments (Separate DB)
                         final totalPaidSeparately = id != null ? (_clientPaymentsCache[id] ?? 0.0) : 0.0;
                         
                         // 3. True Remaining Debt (Net)
                         // If user pays 300 via ClientPayments, it reduces the global debt.
                         final debt = debtFromSales - totalPaidSeparately;
                         
                         // final id = row.read(clientsDatabase.clients.id); // Removed duplicate

                         return Card(
                           margin: const EdgeInsets.only(bottom: 10),
                           shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                           elevation: 1,
                           child: ListTile(
                             onTap: () async {
                               // Selection Mode for Payment Entry - return Client object
                               if (widget.selectionMode && id != null) {
                                 final client = await clientsDatabase.getClientById(id);
                                 if (client != null && mounted) {
                                   Navigator.pop(context, client);
                                 }
                                 return;
                               }
                               
                               if (widget.isSelectionMode) {
                                 final clientData = {
                                    'id': id,
                                    'name': name,
                                 };
                                 Navigator.pop(context, clientData);
                                 return;
                               }
                               
                               if (id != null) {
                                 _navigateToAddOrEdit(clientId: id);
                               }
                             },
                             leading: CircleAvatar(
                               backgroundColor: Colors.indigo.shade50,
                               child: Text(name.isNotEmpty ? name[0].toUpperCase() : "?", 
                                 style: const TextStyle(color: Colors.indigo, fontWeight: FontWeight.bold)
                               ),
                             ),
                             title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                             subtitle: Text(phone),
                             trailing: Text(
                               "${debt.toStringAsFixed(2)} DA",
                               style: TextStyle(
                                 color: debt > 0 ? Colors.red : Colors.green,
                                 fontWeight: FontWeight.bold
                               ),
                             ),
                           ),
                         );
                      },
                    ),
                  ),
            ),

            // Footer (Stats and Pagination)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.black12)),
              ),
              child: Row(
                children: [
                  // Statistics
                  Directionality(
                    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                    child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.isArabic ? "عدد العملاء" : "Total Clients", style: const TextStyle(fontSize: 10, color: Colors.grey)),
                      Text("$_totalClients", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  ),
                  const Spacer(),
                  // Pagination
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left),
                        color: Colors.grey,
                        onPressed: _paginationHistory.isEmpty ? null : _prevPage,
                      ),
                      Text(
                         "$_currentPage / ${_totalPages == 0 ? 1 : _totalPages}", 
                         style: const TextStyle(fontWeight: FontWeight.bold)
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right),
                        color: Colors.grey,
                        onPressed: (_clients.length < _pageSize) ? null : _nextPage,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
