import 'dart:async';
import 'package:flutter/material.dart';
import 'package:drift/drift.dart' as drift;
import 'supplier_screen.dart';
import 'database/suppliers_database.dart';
import 'database/purchases_database.dart' as purchases_db;
import 'database/supplier_payments_database.dart'; // Import Supplier Payments DB

class SupplierListScreen extends StatefulWidget {
  final bool isSelectionMode;
  final bool isArabic;
  const SupplierListScreen({super.key, this.isSelectionMode = false, this.isArabic = false});

  @override
  State<SupplierListScreen> createState() => _SupplierListScreenState();
}

class _SupplierListScreenState extends State<SupplierListScreen> {
  // Pagination State
  final int _pageSize = 20;
  List<drift.TypedResult> _suppliers = [];
  
  // Cursor history for back navigation
  final List<Map<String, dynamic>> _paginationHistory = [];
  String? _currentLastSupplierName;
  int? _currentLastSupplierId;
  
  bool _isLoading = false;
  int _totalSuppliers = 0;
  String _searchQuery = "";
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  
  // Page Counter for UI display
  int _currentPage = 1;
  int get _totalPages => _pageSize > 0 ? (_totalSuppliers / _pageSize).ceil() : 0;

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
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
    _currentLastSupplierName = null;
    _currentLastSupplierId = null;
    _paginationHistory.clear();
    _currentPage = 1;
    _loadSuppliers();
  }
  
  Future<void> _loadCount() async {
    try {
      final count = await suppliersDatabase.getSuppliersCount(searchQuery: _searchQuery);
      if (mounted) {
        setState(() => _totalSuppliers = count);
      }
    } catch (e) {
      debugPrint("Error loading count: $e");
    }
  }

  // Stats Cache
  Map<int, purchases_db.SupplierStats> _supplierStats = {};
  Map<int, double> _supplierPaymentsCache = {}; // Cache for payments

  Future<void> _loadSuppliers() async {
    setState(() => _isLoading = true);
    try {
      // Get Data (Lightweight)
      final results = await suppliersDatabase.getSuppliersSummaryCursor(
        _pageSize,
        lastSupplierName: _currentLastSupplierName,
        lastSupplierId: _currentLastSupplierId,
        searchQuery: _searchQuery,
      );

      // Collect IDs for Batch Stats
      final List<int> ids = results
          .map((row) => row.read(suppliersDatabase.suppliers.id))
          .whereType<int>()
          .toList();

      // Fetch Stats Dynamically
      Map<int, purchases_db.SupplierStats> stats = {};
      Map<int, double> payments = {};

      if (ids.isNotEmpty) {
        try {
           stats = await purchases_db.purchasesDatabase.getBatchSupplierStats(ids);
           payments = await supplierPaymentsDatabase.getBatchSupplierPayments(ids);
        } catch (e) {
           debugPrint("Error fetching stats: $e");
        }
      }

      if (mounted) {
        setState(() {
          _suppliers = results;
          _supplierStats = stats;
          _supplierPaymentsCache = payments;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading suppliers: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _nextPage() {
    if (_suppliers.length < _pageSize) return; // No more data
    
    // Save current cursor to history
    final lastItem = _suppliers.last;
    final name = lastItem.read(suppliersDatabase.suppliers.name);
    final id = lastItem.read(suppliersDatabase.suppliers.id);
    
    if (name != null && id != null) {
      _paginationHistory.add({
        'lastSupplierName': _currentLastSupplierName,
        'lastSupplierId': _currentLastSupplierId,
      });
      
      setState(() {
        _currentLastSupplierName = name;
        _currentLastSupplierId = id;
        _currentPage++;
      });
      _loadSuppliers();
    }
  }

  void _prevPage() {
    if (_paginationHistory.isEmpty) return;
    
    final lastState = _paginationHistory.removeLast();
    setState(() {
      _currentLastSupplierName = lastState['lastSupplierName'];
      _currentLastSupplierId = lastState['lastSupplierId'];
      _currentPage--;
    });
    _loadSuppliers();
  }

  Future<void> _navigateToAddOrEdit({int? supplierId}) async {
    // Navigate and refresh on return
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SupplierScreen(supplierId: supplierId, isArabic: widget.isArabic)),
    );
    // Refresh list from START
    _resetPagination();
    _loadCount();
  }

  void _handleTap(int? id, String name, String? phone, double debt) {
    if (widget.isSelectionMode) {
      Navigator.pop(context, {
        'id': id,
        'name': name,
        'phone': phone,
        'debt': debt,
      });
    } else {
      if (id != null) {
        _navigateToAddOrEdit(supplierId: id);
      }
    }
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
                        widget.isArabic ? "قائمة الموردين" : "Liste des fournisseurs",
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
                : _suppliers.isEmpty 
                  ? Center(child: Text(widget.isArabic ? "لا يوجد موردين" : "Aucun fournisseur trouvé"))
                  : Directionality(
                      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                      child: ListView.builder(
                      itemCount: _suppliers.length,
                      padding: const EdgeInsets.all(10),
                      itemBuilder: (context, index) {
                         final row = _suppliers[index];
                         final name = row.read(suppliersDatabase.suppliers.name) ?? (widget.isArabic ? "مجهول" : "Inconnu");
                         final phone = row.read(suppliersDatabase.suppliers.phone) ?? "-";
                         final id = row.read(suppliersDatabase.suppliers.id);
                         
                          // Dynamic Stats
                          final stats = id != null ? _supplierStats[id] : null;
                          final debtFromPurchases = stats?.totalDebt ?? 0.0;
                          final paidSeparately = id != null ? (_supplierPaymentsCache[id] ?? 0.0) : 0.0;
                          
                          // Net Debt = Purchase Debt - Independent Payments
                          final debt = debtFromPurchases - paidSeparately;

                         return Card(
                           margin: const EdgeInsets.only(bottom: 10),
                           shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                           elevation: 1,
                           child: ListTile(
                             onTap: () {
                               _handleTap(id, name, phone, debt);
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
                      Text(widget.isArabic ? "عدد الموردين" : "Total Fournisseurs", style: const TextStyle(fontSize: 10, color: Colors.grey)),
                      Text("$_totalSuppliers", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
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
                        onPressed: (_suppliers.length < _pageSize) ? null : _nextPage,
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
