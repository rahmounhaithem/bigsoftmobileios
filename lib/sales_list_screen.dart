import 'package:flutter/material.dart';
import 'dart:async'; // For Timer
import 'sales_entry_screen.dart';
import 'database/sales_database.dart';
import 'utils/invoice_printer.dart';
import 'services/cache_service.dart';
import 'services/deleted_records_service.dart';
import 'services/settings_service.dart';
import 'database/database.dart' as db; // Import main DB for Stock updates

class SalesListScreen extends StatefulWidget {
  final bool isArabic;
  const SalesListScreen({super.key, this.isArabic = false});

  @override
  State<SalesListScreen> createState() => _SalesListScreenState();
}

class _SalesListScreenState extends State<SalesListScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Data State
  List<Sale> _sales = [];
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
    _loadSales(firstLoad: true);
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
           _loadSales(firstLoad: true);
        }
     });
  }

  Future<void> _loadSales({bool firstLoad = false}) async {
    setState(() => _isLoading = true);
    
    final query = _searchController.text;

    if (firstLoad) {
      _currentPage = 1;
      _sales.clear();
      
      final cacheKey = cacheService.getSalesCountKey(query, _startDate, _endDate);
      if (cacheService.has(cacheKey)) {
        _totalCount = cacheService.get(cacheKey);
      } else {
        // Get count with filters
        _totalCount = await salesDatabase.getSalesCount(
          searchQuery: query,
          startDate: _startDate,
          endDate: _endDate,
        );
        cacheService.set(cacheKey, _totalCount);
      }
    }
    
    final offset = (_currentPage - 1) * _pageSize;
    final pagedSales = await salesDatabase.getSalesPaged(
       _pageSize,
       offset,
       searchQuery: query,
       startDate: _startDate,
       endDate: _endDate,
    );
    
    setState(() {
      _sales = pagedSales;
      _isLoading = false;
    });
  }

  Future<void> _selectDate(BuildContext context, bool isStart) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: isStart ? _startDate : _endDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
      locale: widget.isArabic ? const Locale("ar", "DZ") : const Locale("fr", "FR"),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _startDate = picked;
        } else {
          _endDate = picked;
        }
      });
      _loadSales(firstLoad: true);
    }
  }

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }
  
  // Header French/Arabic Date
  String _getHeaderDate(DateTime date) {
      // Manual formatting for "dd/mm/yyyy HH:MM" style
      return "${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}";
  }

  Future<void> _editSale(Sale sale) async {
    // Show Loading
    showDialog(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    
    final items = await salesDatabase.getItemsForSale(sale.id);
    
    if (!mounted) return;
    Navigator.pop(context); // Pop Loading
    
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => SalesEntryScreen(existingSale: sale, existingItems: items, isArabic: widget.isArabic)),
    );
    
    cacheService.clear();
    _loadSales(firstLoad: true);
  }

  Future<void> _deleteSale(int id, {String? invoicePrefix}) async {
    // 1. Confirmation Dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: AlertDialog(
          title: Text(widget.isArabic ? "تأكيد" : "Confirmation"),
          content: Text(widget.isArabic ? "هل تريد حقاً حذف هذه البيعة ؟" : "Voulez-vous vraiment supprimer cette vente ?"),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false), 
              child: Text(widget.isArabic ? "إلغاء" : "Annuler")
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true), 
              child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red))
            ),
          ],
        ),
      ),
    );

    if (confirm != true) return;

    // 2. Stock Reversal (Add back sold items)
    try {
      final items = await salesDatabase.getItemsForSale(id);
      for (var item in items) {
        // Reverse sale: Add quantity back to stock
        await db.database.updateStockQuantity(item.productId, item.quantity);
      }
    } catch (e) {
      debugPrint("Stock update error during delete: $e");
      // Continue to delete or show error? Usually force delete if corrupted, but warn.
    }

    // 3. Track deletion for server sync
    final prefix = invoicePrefix ?? await SettingsService.getInvoicePrefix();
    await DeletedRecordsService.trackDeletion(
      tableName: 'sales',
      invoicePrefix: prefix,
      localId: id,
    );
    
    // 4. Delete Record
    await salesDatabase.deleteSale(id);
    
    cacheService.clear(); 
    _loadSales(firstLoad: true);
  }

  Future<void> _printSale(Sale sale) async {
    try {
      final items = await salesDatabase.getItemsForSale(sale.id);
      await InvoicePrinter.printInvoice(sale, items);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.isArabic ? "خطأ في الطباعة: $e" : "Erreur d'impression: $e"), backgroundColor: Colors.red)
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFE0E0E0),
        appBar: AppBar(
          backgroundColor: const Color(0xFF6A7B9C),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.isArabic ? "قائمة المبيعات" : "Liste des Ventes",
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
                  MaterialPageRoute(builder: (context) => SalesEntryScreen(isArabic: widget.isArabic)),
                );
                cacheService.clear();
                _loadSales(firstLoad: true); // Refresh on return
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
                                icon: Icon(widget.isArabic ? Icons.chevron_right : Icons.chevron_left, size: 20),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 30),
                                onPressed: _currentPage > 1 ? () {
                                  setState(() => _currentPage--);
                                  _loadSales();
                                } : null,
                              ),
                              Container(width: 1, color: Colors.grey, height: 30),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                child: Text(
                                  "${widget.isArabic ? 'صفحة' : 'Page'} $_currentPage / ${(_totalCount / _pageSize).ceil() == 0 ? 1 : (_totalCount / _pageSize).ceil()}", 
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                              ),
                              Container(width: 1, color: Colors.grey, height: 30),
                              IconButton(
                                icon: Icon(widget.isArabic ? Icons.chevron_left : Icons.chevron_right, size: 20),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 30),
                                onPressed: _currentPage < (_totalCount / _pageSize).ceil() ? () {
                                  setState(() => _currentPage++);
                                  _loadSales();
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
                      textAlign: widget.isArabic ? TextAlign.right : TextAlign.left,
                      decoration: InputDecoration(
                        hintText: widget.isArabic ? "بحث" : "Recherche",
                        hintStyle: const TextStyle(color: Colors.grey),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        isDense: true,
                        suffixIcon: const Icon(Icons.search, color: Colors.grey),
                        // For RTL, suffixIcon appears on the LEFT, prefixIcon on the RIGHT. 
                        // If we want search icon on the "end" of the standard reading direction:
                        // LTR: Right side (Suffix) -> Correct
                        // RTL: Left side (Suffix) -> Correct
                      ),
                    ),
                  ),
                ],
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
                      itemCount: _sales.length,
                      itemBuilder: (context, index) {
                        final sale = _sales[index];
                        // Determine border color based on payment logic if needed, user didn't specify.
                        // Defaulting to clean white cards.
                        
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
                                 // Left Action Bar (Trash/Print)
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
                                         onPressed: () => _deleteSale(sale.id),
                                       ),
                                       IconButton(
                                         icon: const Icon(Icons.print, color: Colors.black87, size: 24),
                                         onPressed: () => _printSale(sale),
                                       ),
                                     ],
                                   ),
                                 ),
                                 
                                  // Main Content
                                  Expanded(
                                    child: Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        onTap: () => _editSale(sale),
                                        child: Padding(
                                          padding: const EdgeInsets.all(8.0),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              // Header Path: BL Number and Date
                                              Row(
                                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                                children: [
                                                   Text(
                                                     "${widget.isArabic ? 'وصل رقم' : 'BL n°'} ${sale.invoicePrefix ?? ''}${sale.originalId ?? sale.id}", 
                                                     style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)
                                                   ),
                                                   Text(
                                                     _getHeaderDate(sale.date),
                                                     style: const TextStyle(fontSize: 12, color: Colors.black87)
                                                   ),
                                                ],
                                              ),
                                              const Divider(thickness: 1, height: 16, color: Colors.black54), // Dashed line simulation
                                              
                                              // Client and Totals
                                              Row(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    flex: 4,
                                                    child: Text(
                                                      sale.clientName,
                                                      style: const TextStyle(fontSize: 16, color: Colors.black87),
                                                    ),
                                                  ),
                                                  Expanded(
                                                    flex: 6,
                                                    child: Column(
                                                      children: [
                                                         _buildRow(widget.isArabic ? "الإجمالي :" : "Total :", sale.totalAmount, Colors.blue[900]!),
                                                         const SizedBox(height: 4),
                                                         _buildRow(widget.isArabic ? "المدفوع :" : "Versement...", sale.paidAmount, Colors.teal[400]!),
                                                         const SizedBox(height: 4),
                                                         _buildRow(widget.isArabic ? "الباقي :" : "Reste :", sale.remainingAmount, Colors.red[700]!),
                                                      ],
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
