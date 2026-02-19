import 'package:flutter/material.dart';
import 'dart:async';
import 'purchase_entry_screen.dart';
import 'database/purchases_database.dart';
import 'utils/purchase_printer.dart';
import 'services/cache_service.dart';
import 'services/deleted_records_service.dart';
import 'services/settings_service.dart';
import 'database/database.dart' as db; // Import main DB for Stock updates

class PurchaseListScreen extends StatefulWidget {
  final bool isArabic;
  const PurchaseListScreen({super.key, this.isArabic = false});

  @override
  State<PurchaseListScreen> createState() => _PurchaseListScreenState();
}

class _PurchaseListScreenState extends State<PurchaseListScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Data State
  List<Purchase> _purchases = [];
  bool _isLoading = true;
  int _totalCount = 0;
  
  // Pagination
  int _pageSize = 20;
  int _currentPage = 1;
  
  // Search
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadPurchases(firstLoad: true);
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
           _loadPurchases(firstLoad: true);
        }
     });
  }

  Future<void> _loadPurchases({bool firstLoad = false}) async {
    setState(() => _isLoading = true);
    
    final query = _searchController.text;

    if (firstLoad) {
      _currentPage = 1;
      _purchases.clear();
      
      final cacheKey = 'purchases_count_${query}_${_startDate.toIso8601String()}_${_endDate.toIso8601String()}';
      if (cacheService.has(cacheKey)) {
        _totalCount = cacheService.get(cacheKey);
      } else {
        _totalCount = await purchasesDatabase.getPurchasesCount(
          searchQuery: query,
          startDate: _startDate,
          endDate: _endDate,
        );
        cacheService.set(cacheKey, _totalCount);
      }
    }
    
    final offset = (_currentPage - 1) * _pageSize;
    final pagedPurchases = await purchasesDatabase.getPurchasesPaged(
       _pageSize,
       offset,
       searchQuery: query,
       startDate: _startDate,
       endDate: _endDate,
    );
    
    setState(() {
      _purchases = pagedPurchases;
      _isLoading = false;
    });
  }

  Future<void> _selectDate(BuildContext context, bool isStart) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
      _loadPurchases(firstLoad: true);
    }
  }

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }
  
  // Header French Date
  String _getHeaderDate(DateTime date) {
      return "${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  Future<void> _editPurchase(Purchase purchase) async {
    // Show Loading
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    
    final items = await purchasesDatabase.getItemsForPurchase(purchase.id);
    
    if (!mounted) return;
    Navigator.pop(context); // Pop Loading
    
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => PurchaseEntryScreen(existingPurchase: purchase, existingItems: items, isArabic: widget.isArabic)),
    );
    
    cacheService.clear();
    _loadPurchases(firstLoad: true);
  }

  Future<void> _deletePurchase(int id, {String? invoicePrefix}) async {
    // 1. Confirmation Dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.isArabic ? "تأكيد" : "Confirmation"),
        content: Text(widget.isArabic ? "هل أنت متأكد من حذف هذا الشراء؟" : "Voulez-vous vraiment supprimer cet achat ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(widget.isArabic ? "إلغاء" : "Annuler")),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;

    // 2. Stock Reversal (Remove purchased items from stock)
    try {
      final items = await purchasesDatabase.getItemsForPurchase(id);
      for (var item in items) {
        // Reverse purchase: Deduct quantity from stock (passing negative value)
        await db.database.updateStockQuantity(item.productId, -item.quantity);
      }
    } catch (e) {
       debugPrint("Stock update error during delete: $e");
    }

    // 3. Track deletion for server sync
    final prefix = invoicePrefix ?? await SettingsService.getInvoicePrefix();
    await DeletedRecordsService.trackDeletion(
      tableName: 'purchases',
      invoicePrefix: prefix,
      localId: id,
    );
    
    // 4. Delete Record
    await purchasesDatabase.deletePurchase(id);
    
    cacheService.clear();
    _loadPurchases(firstLoad: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE0E0E0),
      appBar: AppBar(
        backgroundColor: const Color(0xFF6A7B9C),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isArabic ? "قائمة المشتريات" : "Liste des Achats",
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        actions: [
          IconButton(
            icon: Container(
               padding: const EdgeInsets.all(4),
               decoration: BoxDecoration(
                 color: Colors.green,
                 borderRadius: BorderRadius.circular(4),
               ),
              child: const Icon(Icons.add, color: Colors.white, size: 20)
            ),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => PurchaseEntryScreen(isArabic: widget.isArabic)),
              );
              cacheService.clear();
              _loadPurchases(firstLoad: true);
            },
          ),
          const SizedBox(width: 8),
        ],
        elevation: 0,
      ),
      body: Column(
        children: [
          // Header Section
          Container(
            padding: const EdgeInsets.all(8.0),
            color: const Color(0xFFEEEEEE),
            child: Directionality(
              textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
              child: Column(
              children: [
                // Date Range and Pagination Row
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(widget.isArabic ? "من : " : "Du : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                      _buildDateSelector(context, _startDate, true),
                      const SizedBox(width: 10),
                      Text(widget.isArabic ? "إلى : " : "au : ", style: const TextStyle(fontWeight: FontWeight.bold)),
                      _buildDateSelector(context, _endDate, false),
                      const SizedBox(width: 20),
                      // Pagination Buttons
                      Container(
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(color: Colors.grey),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.chevron_left, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: _currentPage > 1 ? () {
                                setState(() => _currentPage--);
                                _loadPurchases();
                              } : null,
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8.0),
                              child: Text(
                                "Page $_currentPage / ${(_totalCount / _pageSize).ceil() == 0 ? 1 : (_totalCount / _pageSize).ceil()}", 
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                            IconButton(
                              icon: const Icon(Icons.chevron_right, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: _currentPage < (_totalCount / _pageSize).ceil() ? () {
                                setState(() => _currentPage++);
                                _loadPurchases();
                              } : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                // Search Bar
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                    decoration: InputDecoration(
                      hintText: widget.isArabic ? "بحث..." : "Recherche",
                      hintStyle: const TextStyle(color: Colors.grey),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      isDense: true,
                      suffixIcon: const Icon(Icons.search, color: Colors.grey),
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
          
          // List Section
          Expanded(
            child: Container(
              color: const Color(0xFFF5F5F5),
              child: _isLoading ? 
                  const Center(child: CircularProgressIndicator()) : 
                  ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: _purchases.length,
                    itemBuilder: (context, index) {
                      final purchase = _purchases[index];
                      
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                             BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 2, offset: const Offset(0, 1))
                          ]
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            children: [
                               Container(
                                 width: 50,
                                 decoration: BoxDecoration(
                                   border: Border(right: BorderSide(color: Colors.grey.shade300))
                                 ),
                                 child: Column(
                                   mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                   children: [
                                     Text(
                                       "${(_currentPage - 1) * _pageSize + index + 1}",
                                       style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                                     ),
                                     IconButton(
                                       icon: const Icon(Icons.delete, color: Colors.red, size: 24),
                                       onPressed: () => _deletePurchase(purchase.id),
                                     ),
                                     IconButton(
                                       icon: const Icon(Icons.print, color: Colors.black87, size: 24),
                                       onPressed: () async {
                                         final items = await purchasesDatabase.getItemsForPurchase(purchase.id);
                                         await PurchasePrinter.printPurchase(purchase, items);
                                       },
                                     ),
                                   ],
                                 ),
                               ),
                               
                                // Main Content
                                Expanded(
                                  child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _editPurchase(purchase),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8.0),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            // Header
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                 Text(
                                                   "${widget.isArabic ? "شراء رقم" : "Achat n°"} ${purchase.invoicePrefix ?? ''}${purchase.originalId ?? purchase.id}", 
                                                   style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)
                                                 ),
                                                 Text(
                                                   _getHeaderDate(purchase.date),
                                                   style: const TextStyle(fontSize: 12, color: Colors.black87)
                                                 ),
                                              ],
                                            ),
                                            const Divider(thickness: 1, height: 16, color: Colors.black54),
                                            
                                            // Supplier and Totals
                                            Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  flex: 4,
                                                  child: Text(
                                                    purchase.supplierName,
                                                    style: const TextStyle(fontSize: 16, color: Colors.black87),
                                                  ),
                                                ),
                                                Expanded(
                                                  flex: 6,
                                                  child: Directionality(
                                                    textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
                                                    child: Column(
                                                    children: [
                                                       _buildRow(widget.isArabic ? "المجموع :" : "Total :", purchase.totalAmount, Colors.blue[900]!),
                                                       const SizedBox(height: 4),
                                                       _buildRow(widget.isArabic ? "المدفوع :" : "Versement...", purchase.paidAmount, Colors.teal[400]!),
                                                       const SizedBox(height: 4),
                                                       _buildRow(widget.isArabic ? "الباقي :" : "Reste :", purchase.remainingAmount, Colors.red[700]!),
                                                    ],
                                                  ),
                                                  ),
                                                )
                                              ],
                                            )
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                            ],
                          ),
                        ),
                      );
                    },
                  ),
            ),
          ),
          
          // Footer Section (Removed as requested)
        ],
      ),
    );
  }
  
  Widget _buildRow(String label, double val, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
         Text(label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
         Text(
           val.toStringAsFixed(2), 
           style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, fontFamily: 'Courier', color: color)
         ),
      ],
    );
  }

  Widget _buildDateSelector(BuildContext context, DateTime date, bool isStart) {
    return InkWell(
      onTap: () => _selectDate(context, isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: Colors.white,
        child: Text(
          "${date.day.toString().padLeft(2,'0')}/${date.month.toString().padLeft(2,'0')}/${date.year}",
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildFooterRow(String label, String value, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: color,
            fontFamily: "Courier",
          ),
        ),
      ],
    );
  }
}
