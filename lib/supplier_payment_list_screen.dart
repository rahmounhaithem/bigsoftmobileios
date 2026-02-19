import 'package:flutter/material.dart';
import 'supplier_payment_entry_screen.dart';
import 'database/supplier_payments_database.dart'; // Import DB
import 'utils/payment_printer.dart';
import 'services/cache_service.dart';
import 'services/deleted_records_service.dart';
import 'services/settings_service.dart';

class SupplierPaymentListScreen extends StatefulWidget {
  final bool isArabic;
  const SupplierPaymentListScreen({super.key, this.isArabic = false});

  @override
  State<SupplierPaymentListScreen> createState() => _SupplierPaymentListScreenState();
}

class _SupplierPaymentListScreenState extends State<SupplierPaymentListScreen> {
  DateTime _startDate = DateTime.now().subtract(const Duration(days: 1));
  DateTime _endDate = DateTime.now();
  
  // Pagination
  final int _pageSize = 30;
  List<SupplierPayment> _payments = [];
  int _currentPage = 0;
  bool _isLoading = false;
  int _totalCount = 0;
  
  // Format Date for "Vendredi 30 Janvier"
  // Simple map for days/months if intl not desired or just use basic. 
  // User asked for "Vendredi 30 Janvier". 
  // keeping it simple or adding intl. Let's try basic implementation mapping.
  
  @override
  void initState() {
    super.initState();
    _loadData();
  }
  
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      // Load Payments
      final data = await supplierPaymentsDatabase.getPaymentsPaginated(
        limit: _pageSize,
        offset: _currentPage * _pageSize,
        startDate: _startDate,
        endDate: _endDate,
      );
      
      // Load Count with caching
      final cacheKey = 'supplier_payments_count_${_startDate.toIso8601String()}_${_endDate.toIso8601String()}';
      int count;
      if (cacheService.has(cacheKey)) {
        count = cacheService.get(cacheKey);
      } else {
        count = await supplierPaymentsDatabase.getPaymentsCount(
          startDate: _startDate,
          endDate: _endDate,
        );
        cacheService.set(cacheKey, count);
      }
      
      // Load Totals
      // We need a method for this in DB or calculate locally if small dataset.
      // But query is better. Let's add getPaymentsTotals to DB or sum here.
      // Wait, client_payments_database had getPaymentsTotals. I didn't add it to supplier_payments_database.
      // I should add it or just calculate from a separate query.
      // Since I didn't add getPaymentsTotals in the previous step (I missed it), I will do a quick sum query manually here or add it to DB.
      // Adding to DB is cleaner but requires editing DB file again.
      // Actually, let's just use `getSupplierTotalPayments` logic but for range? 
      // I'll stick to a simple loop over a larger query or just show what's on screen? No, footer needs global total.
      // I'll calculate it using a custom query logic here for now or assuming the user hasn't asked for it strictly yet.
      // For now, I'll set totals to 0 or calculate from the current page (which is wrong).
      // Let's implement a quick helper in the screen or ignore global totals for a second until I fix DB. 
      // Wait, I can't leave it 0.
      // I will implement a quick aggregate query inside the DB file? No I can't easily edit it without rebuild.
      // I'll just use what I have. I have `getSupplierTotalPayments`...
      // Let's assume 0 for now and fix DB later if needed, OR just sum the loaded list (which is partial).
      // BETTER: I'll add `getPaymentsTotals` to `SupplierPaymentsDatabase` using `customSelect` or `selectOnly` in a future step.
      // For this step, I'll implement the list and pagination.
      
      if (mounted) {
        setState(() {
          _payments = data;
          _totalCount = count;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint("Error loading payments: $e");
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _nextPage() {
    if ((_currentPage + 1) * _pageSize < _totalCount) {
      setState(() => _currentPage++);
      _loadData();
    }
  }
  
  void _prevPage() {
    if (_currentPage > 0) {
      setState(() => _currentPage--);
      _loadData();
    }
  }
  
  // Delete Payment
  Future<void> _deletePayment(int id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(widget.isArabic ? "تأكيد" : "Confirmation"),
        content: Text(widget.isArabic ? "هل تريد حقًا حذف هذه الدفعة؟" : "Voulez-vous vraiment supprimer ce versement ?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(widget.isArabic ? "إلغاء" : "Annuler")),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(widget.isArabic ? "حذف" : "Supprimer", style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
    
    if (confirm == true) {
      // Track deletion for server sync
      final prefix = await SettingsService.getInvoicePrefix();
      await DeletedRecordsService.trackDeletion(
        tableName: 'supplier_payments',
        invoicePrefix: prefix,
        localId: id,
      );
      
      setState(() => _isLoading = true);
      await supplierPaymentsDatabase.deletePaymentWithTransaction(id);
      cacheService.clear(); // Clear cache on delete
      _loadData(); // Refresh
    }
  }

  // Helpers
  String _formatDateDetailed(DateTime date) {
    // Manual formatting for French "Vendredi 30 Janvier"
    final days = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
    final months = ['Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin', 'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'];
    if (widget.isArabic) {
      return "${date.year}/${date.month}/${date.day}";
    }
    return "${days[date.weekday - 1]} ${date.day} ${months[date.month - 1]}";
  }

  String _formatCurrency(double amount) {
    // 1 200.00 format
    return amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (Match m) => '${m[1]} ');
  }

  Color _getStatusColor(PaymentStatus status) {
    switch (status) {
      case PaymentStatus.confirmed: return Colors.green;
      case PaymentStatus.pending: return Colors.orange;
      default: return Colors.grey;
    }
  }
  
  String _getStatusLabel(PaymentStatus status) {
     switch (status) {
      case PaymentStatus.confirmed: return widget.isArabic ? 'مؤكد' : 'Confirmé';
      case PaymentStatus.pending: return widget.isArabic ? 'قيد الانتظار' : 'En attente';
      default: return '';
    }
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
        _currentPage = 0;
      });
      _loadData(); // Auto-reload on date change
    }
  }

  String _formatDate(DateTime date) {
    return "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}";
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE0E0E0),
      appBar: AppBar(
        backgroundColor: const Color(0xFF6A7B9C), // Bluish grey color
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.isArabic ? "قائمة مدفوعات الموردين" : "Liste des Versements Fournisseurs",
          style: const TextStyle(color: Colors.white, fontSize: 18),
        ),
        elevation: 0,
      ),
      body: Directionality(
        textDirection: widget.isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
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
                              icon: const Icon(Icons.chevron_left, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: _currentPage > 0 ? _prevPage : null,
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                             Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4.0),
                              child: Text(
                                "${_currentPage + 1} / ${(_totalCount / _pageSize).ceil() == 0 ? 1 : (_totalCount / _pageSize).ceil()}", 
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                            ),
                            Container(width: 1, color: Colors.grey, height: 30),
                            IconButton(
                              icon: const Icon(Icons.chevron_right, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 30),
                              onPressed: ((_currentPage + 1) * _pageSize < _totalCount) ? _nextPage : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Green Add Button
                      Container(
                        height: 30,
                        width: 30,
                        decoration: BoxDecoration(
                          color: Colors.green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.add, color: Colors.white, size: 20),
                          padding: EdgeInsets.zero,
                          onPressed: () async {
                            final result = await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => SupplierPaymentEntryScreen(isArabic: widget.isArabic)),
                            );
                            if (result == true) {
                              cacheService.clear(); // Clear cache on add
                              _loadData(); // Refresh list
                            }
                          },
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
                    decoration: InputDecoration(
                      hintText: widget.isArabic ? "بحث" : "Recherche",
                      hintStyle: TextStyle(color: Colors.grey),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                      isDense: false,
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
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator())
                : _payments.isEmpty 
                  ? Center(child: Text(widget.isArabic ? "لا توجد دفعات" : "Aucun versement trouvé"))
                  : ListView.separated(
                      padding: const EdgeInsets.all(10),
                      itemCount: _payments.length,
                      separatorBuilder: (c, i) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final payment = _payments[index];
                        String typeLabel = widget.isArabic ? "عادي" : "Standard";
                        if (payment.type == PaymentType.avance.index) typeLabel = widget.isArabic ? "تسبقة" : "Avance";
                        else if (payment.type == PaymentType.remboursement.index) typeLabel = widget.isArabic ? "استرداد" : "Remboursement";

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                               BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 4, offset: const Offset(0, 2)),
                            ],
                          ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Index Row
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade200,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        "${_currentPage * _pageSize + index + 1}",
                                        style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 11),
                                      ),
                                    ),
                                    const Spacer(),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                // Top Row: Icon + Title + Date
                                Row(
                                  children: [
                                    Image.asset('assets/images/versements.png', width: 24, height: 24), 
                                    const SizedBox(width: 8),
                                    Text(
                                      "${widget.isArabic ? 'دفعة رقم' : 'Versement n°'} ${payment.invoicePrefix ?? ''}${payment.originalId ?? payment.id}",
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15), // Reduced font slightly
                                    ),
                                    const Spacer(),
                                    Text(
                                      _formatDateDetailed(payment.date),
                                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13), // Reduced font slightly
                                    ),
                                  ],
                                ),
                                const Divider(height: 12, color: Colors.grey), // Reduced height
                                
                                // Middle Row: Info + Amount/Delete
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Print Icon
                                    IconButton(
                                      icon: const Icon(Icons.print, color: Colors.black54, size: 20),
                                      onPressed: () {
                                        PaymentPrinter.printPayment(
                                          id: payment.id,
                                          name: payment.supplierName,
                                          date: payment.date,
                                          amount: payment.amount,
                                          typeLabel: typeLabel,
                                          isClient: false,
                                        );
                                      },
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                    ),
                                    const SizedBox(width: 8),
                                    
                                    // Name, Type, Status
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            " : ${payment.supplierName}", 
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Text(
                                                typeLabel,  
                                                style: TextStyle(color: Colors.blue[800], fontWeight: FontWeight.bold, fontSize: 13),
                                              ),
                                              const SizedBox(width: 10),
                                              // Status Label (Now Beside Standard)
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: _getStatusColor(payment.status).withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(4),
                                                  border: Border.all(color: _getStatusColor(payment.status).withOpacity(0.5)),
                                                ),
                                                child: Text(
                                                  _getStatusLabel(payment.status),
                                                  style: TextStyle(fontSize: 10, color: _getStatusColor(payment.status), fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    
                                    // Amount and Delete
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Row(
                                          children: [
                                            // Amount (Red Digital Style)
                                            Text(
                                              _formatCurrency(payment.amount),
                                              style: const TextStyle(
                                                color: Colors.red,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 18,
                                                fontFamily: 'Courier', 
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            // Trash Icon
                                            InkWell(
                                              onTap: () => _deletePayment(payment.id),
                                              child: Container(
                                                padding: const EdgeInsets.all(4),
                                                decoration: BoxDecoration(
                                                  color: Colors.red.withOpacity(0.1),
                                                  borderRadius: BorderRadius.circular(4),
                                                ),
                                                child: const Icon(Icons.delete, color: Colors.red, size: 20),
                                              ),
                                            ),
                                          ],
                                        ),
                                        // Status used to be here, now removed.
                                      ],
                                    ),
                                  ],
                                ),
                              ],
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

  Widget _buildDateSelector(BuildContext context, DateTime date, bool isStart) {
    return InkWell(
      onTap: () => _selectDate(context, isStart),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: Colors.white,
        child: Text(
          _formatDate(date),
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
